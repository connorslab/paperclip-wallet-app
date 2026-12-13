//! One public XBT/USD quote for all browser sessions. This is display data only.
use std::sync::Arc;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use axum::{Json, extract::State, http::StatusCode};
use serde::{Deserialize, Serialize};
use tokio::sync::Mutex;

use crate::ServerState;

#[derive(Clone, Copy, Deserialize, Serialize)]
pub(super) struct Quote {
	price: f64,
	updated: u64, // XBT.live source timestamp, milliseconds since epoch
}

impl Quote {
	fn valid(&self, now: u64) -> bool {
		self.price.is_finite() && self.price > 0.0 &&
			self.updated <= now.saturating_add(300_000) &&
			now.saturating_sub(self.updated) < 86_400_000
	}
}

fn now_ms() -> u64 {
	SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis() as u64
}

struct Cache {
	quote: Option<Quote>,
	next: Option<Instant>,
}

impl Cache {
	async fn get(&mut self, fetch: impl Future<Output = Option<Quote>>) -> Option<Quote> {
		if self.next.is_none_or(|time| time <= Instant::now()) {
			// Also throttle if the initiating browser disconnects mid-request.
			self.next = Some(Instant::now() + Duration::from_secs(30));
			if let Some(new) = fetch.await.filter(|q| q.valid(now_ms())) {
				if self.quote.is_none_or(|old| new.updated >= old.updated) {
					self.quote = Some(new);
					self.next = Some(Instant::now() + Duration::from_secs(300));
				}
			}
		}
		self.quote.filter(|q| q.valid(now_ms()))
	}
}

async fn fetch() -> Option<Quote> {
	let client = reqwest::Client::builder()
		.https_only(true)
		.redirect(reqwest::redirect::Policy::none())
		.retry(reqwest::retry::never())
		.timeout(Duration::from_secs(6))
		.build().ok()?;
	let mut response = client.get("https://xbt.live/api/widget").send().await.ok()?;
	if response.status() != reqwest::StatusCode::OK { return None; }
	let mut bytes = Vec::new();
	while let Some(chunk) = response.chunk().await.ok()? {
		if bytes.len() + chunk.len() > 64 * 1024 { return None; }
		bytes.extend_from_slice(&chunk);
	}
	serde_json::from_slice(&bytes).ok()
}

pub(super) async fn usd(State(state): State<Arc<ServerState>>) -> Result<Json<Quote>, StatusCode> {
	let wallet = state.require_wallet().map_err(|_| StatusCode::NOT_FOUND)?;
	if wallet.network().await.ok() != Some(bitcoin::Network::Bitcoin) {
		return Err(StatusCode::NOT_FOUND);
	}
	// Only quote readers share the lock. No wallet operation waits for this request.
	static CACHE: Mutex<Cache> = Mutex::const_new(Cache { quote: None, next: None });
	CACHE.lock().await.get(fetch()).await.map(Json).ok_or(StatusCode::SERVICE_UNAVAILABLE)
}

#[cfg(test)]
mod tests {
	use super::*;

	#[tokio::test]
	async fn reuse_and_expire() {
		let quote = Quote { price: 79.25, updated: now_ms() };
		let mut cache = Cache { quote: None, next: None };
		assert!(cache.get(async { None }).await.is_none());
		assert!(cache.get(async { panic!("retry too soon") }).await.is_none());
		cache.next = None;
		assert_eq!(cache.get(async { Some(quote) }).await.unwrap().price, 79.25);
		assert!(cache.get(async { panic!("cache miss") }).await.is_some());
		cache.next = None;
		assert!(cache.get(async { None }).await.is_some());
		cache.quote.as_mut().unwrap().updated -= 86_400_000;
		assert!(cache.get(async { panic!("retry too soon") }).await.is_none());
	}

	#[tokio::test]
	#[ignore = "Requires the public XBT.live widget"]
	async fn live_widget() {
		assert!(fetch().await.is_some_and(|q| q.valid(now_ms())));
	}

	#[test]
	fn reject_unusable_quotes() {
		let now = now_ms();
		for price in [0.0, -1.0, f64::INFINITY, f64::NAN] {
			assert!(!Quote { price, updated: now }.valid(now));
		}
		assert!(!Quote { price: 1.0, updated: now + 300_001 }.valid(now));
		assert!(!Quote { price: 1.0, updated: now - 86_400_000 }.valid(now));
	}
}
