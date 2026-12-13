//! Per-wallet chain settings, mounted only on the authenticated desktop daemon.
use std::{fs, path::{Path, PathBuf}, sync::Arc, time::Duration};
use axum::{Json, Router, extract::State, http::StatusCode, routing::get};
use bitcoin::hashes::{Hash, sha256};
use serde::Deserialize;
use serde_json::{Value, json};
use bark::{Config, fs_perms::write_atomic_owner_only};
use crate::ServerState;

const NEXT: &str = "next-node.toml";
const CURRENT: &str = "config.toml";
const KEYS: &[&str] = &["electrum_address", "electrum_use_host_tor", "electrum_certificate_sha256",
	"bitcoind_address", "bitcoind_user", "bitcoind_pass", "bitcoind_cookiefile", "bitcoind_zmq_address", "esplora_address"];
static EDIT: tokio::sync::Mutex<()> = tokio::sync::Mutex::const_new(());
type Error = (StatusCode, Json<Value>);
fn error(message: &str) -> Error {
	(StatusCode::UNPROCESSABLE_ENTITY, Json(json!({"message":message})))
}

pub(crate) fn router() -> Router<Arc<ServerState>> {
	Router::new().route("/", get(status).post(change))
		.layer(axum::extract::DefaultBodyLimit::max(8192))
}

fn marker(current: &[u8]) -> String {
	format!("# base {}\n", sha256::Hash::hash(current))
}

pub fn pending(dir: &Path) -> anyhow::Result<Option<PathBuf>> {
	let path = dir.join(NEXT);
	if !path.try_exists()? { return Ok(None); }
	if !path.symlink_metadata()?.is_file() || !fs::read_to_string(&path)?.starts_with(&marker(&fs::read(dir.join(CURRENT))?)) {
		discard(dir)?;
		return Ok(None);
	}
	Ok(Some(path))
}

pub fn discard(dir: &Path) -> anyhow::Result<()> {
	match fs::remove_file(dir.join(NEXT)) {
		Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(()),
		result => Ok(result?),
	}
}

pub fn commit(dir: &Path) -> anyhow::Result<()> {
	let path = pending(dir)?.ok_or_else(|| anyhow::anyhow!("Saved node settings changed"))?;
	let proposed = fs::read_to_string(path)?;
	let (_, contents) = proposed.split_once('\n').ok_or_else(|| anyhow::anyhow!("Invalid node settings"))?;
	write_atomic_owner_only(&dir.join(CURRENT), contents.as_bytes())?;
	discard(dir)
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
	action: String,
	#[serde(default)] kind: String,
	#[serde(default)] endpoint: String,
	#[serde(default)] tor: bool,
	#[serde(default)] fingerprint: String,
	#[serde(default)] username: String,
	#[serde(default)] password: String,
}

fn parse(endpoint: &str) -> Option<reqwest::Url> {
	if endpoint.len() > 512 || endpoint.contains(['@', '\\', '%']) || endpoint.chars().any(|c| c.is_whitespace() || c.is_control()) { return None; }
	let url = reqwest::Url::parse(endpoint).ok()?;
	if url.host_str().is_none() || !url.username().is_empty() || url.password().is_some()
		|| url.port_or_known_default().unwrap_or(0) == 0 || url.fragment().is_some()
		|| url.query().is_some() || !matches!(url.path(), "" | "/") { return None; }
	Some(url)
}

fn local(host: &str) -> bool {
	let host = host.trim_end_matches('.');
	host == "localhost" || host.ends_with(".local") || match host.trim_matches(['[',']']).parse::<std::net::IpAddr>() {
		Ok(std::net::IpAddr::V4(ip)) => ip.is_loopback() || ip.is_private(),
		Ok(std::net::IpAddr::V6(ip)) => ip.is_loopback() || ip.is_unique_local(),
		Err(_) => false,
	}
}

fn propose(raw: &str, input: &Request) -> Result<String, Error> {
	let mut table = toml::from_str::<toml::Table>(raw).map_err(|_| error("Cannot read saved wallet settings."))?;
	for key in KEYS {
		if std::env::var_os(format!("BARK_{}", key.to_ascii_uppercase())).is_some() {
			return Err(error("This node is managed outside the wallet."));
		}
		table.remove(*key);
	}
	let url = parse(&input.endpoint).ok_or_else(|| error("Check the server address and port. Enter credentials separately."))?;
	let host = url.host_str().unwrap_or_default().to_ascii_lowercase();
	let onion = host.trim_end_matches('.').ends_with(".onion");
	match input.kind.as_str() {
		"electrum" => {
			if !matches!(url.scheme(), "ssl" | "tcp") || !input.username.is_empty() || !input.password.is_empty() {
				return Err(error("Use ssl:// or tcp:// with an Electrum or Fulcrum port."));
			}
			if url.scheme() == "tcp" && !onion && !local(&host) {
				return Err(error("Use TLS for a remote Electrum server."));
			}
			if !input.fingerprint.is_empty() {
				if url.scheme() != "ssl" || input.fingerprint.len() != 64 || !input.fingerprint.bytes().all(|b| b.is_ascii_hexdigit()) {
					return Err(error("Use a 64-digit SHA-256 fingerprint with TLS."));
				}
				table.insert("electrum_certificate_sha256".into(), input.fingerprint.clone().into());
			}
			table.insert("electrum_address".into(), url.to_string().into());
			table.insert("electrum_use_host_tor".into(), (input.tor || onion).into());
		},
		"rpc" => {
			if !matches!(url.scheme(), "https" | "http") || onion || input.tor || !input.fingerprint.is_empty() {
				return Err(error("Use an HTTP or HTTPS Knots RPC endpoint. Tor is available for Electrum."));
			}
			if url.scheme() == "http" && !local(&host) { return Err(error("Use HTTPS for remote RPC.")); }
			if input.username.trim().is_empty() || input.username.contains(':') || input.password.is_empty()
				|| input.username.chars().chain(input.password.chars()).any(char::is_control) {
				return Err(error("Enter the RPC username and password."));
			}
			table.insert("bitcoind_address".into(), input.endpoint.clone().into());
			table.insert("bitcoind_user".into(), input.username.clone().into());
			table.insert("bitcoind_pass".into(), input.password.clone().into());
		},
		_ => return Err(error("Choose Electrum or RPC.")),
	}
	toml::to_string(&table).map_err(|_| error("Cannot prepare node settings."))
}

fn describe(config: &Config) -> Value {
	let (kind, address) = if let Some(url) = &config.electrum_address { ("electrum", Some(url)) }
		else if config.esplora_address.is_some() { ("esplora", None) }
		else { ("rpc", config.bitcoind_address.as_ref()) };
	let endpoint = address.and_then(|s| parse(s)).map(|u| u.to_string());
	json!({"kind":kind, "endpoint":endpoint, "tor":config.electrum_use_host_tor,
		"fingerprint":config.electrum_certificate_sha256})
}

async fn status(State(state): State<Arc<ServerState>>) -> Result<Json<Value>, Error> {
	let _guard = EDIT.lock().await;
	let dir = &state.web.as_ref().ok_or_else(|| error("Unavailable"))?.datadir;
	let wallet = state.require_wallet().map_err(|_| error("Select a wallet first."))?;
	let network = wallet.network().await.map_err(|_| error("Wallet network unavailable."))?;
	let next = pending(dir).map_err(|_| error("Cannot read pending settings."))?
		.and_then(|p| Config::load(network, p).ok()).map(|c| describe(&c));
	Ok(Json(json!({"active":describe(wallet.config()), "pending":next, "network":network})))
}

async fn change(State(state): State<Arc<ServerState>>, Json(input): Json<Request>) -> Result<Json<Value>, Error> {
	let _guard = EDIT.try_lock().map_err(|_| error("Another connection check is in progress."))?;
	let dir = &state.web.as_ref().ok_or_else(|| error("Unavailable"))?.datadir;
	let wallet = state.require_wallet().map_err(|_| error("Select a wallet first."))?;
	if input.action == "discard" {
		discard(dir).map_err(|_| error("Could not cancel the change."))?;
		return Ok(Json(json!({"discarded":true})));
	}
	if !matches!(input.action.as_str(), "test" | "save") { return Err(error("Invalid action.")); }
	let network = wallet.network().await.map_err(|_| error("Wallet network unavailable."))?;
	let raw = fs::read_to_string(dir.join(CURRENT)).map_err(|_| error("Wallet settings unavailable."))?;
	let proposed = propose(&raw, &input)?;
	let config = Config::from_toml(network, &proposed).map_err(|_| error("Check the connection settings."))?;
	let height = tokio::time::timeout(Duration::from_secs(40), config.probe_chain(network)).await
		.map_err(|_| error("Connection timed out. Check the address, port and Tor connection."))?
		.map_err(|_| error(if input.kind == "rpc" {
			"Check the XBT network, RPC address, credentials and transaction index."
		} else { "Check the XBT network, Electrum port, TLS fingerprint and Tor settings." }))?;
	if input.action == "save" {
		if fs::read(dir.join(CURRENT)).ok().as_deref() != Some(raw.as_bytes()) || state.require_wallet().is_err() {
			return Err(error("Wallet settings changed. Reopen Settings and try again."));
		}
		write_atomic_owner_only(&dir.join(NEXT), (marker(raw.as_bytes()) + &proposed).as_bytes())
			.map_err(|_| error("Could not save. Your current connection is unchanged."))?;
	}
	Ok(Json(json!({"height":height,"saved":input.action == "save"})))
}

#[cfg(test)]
mod tests {
	use super::*;
	const ORIGINAL: &str = "server_address = 'https://ark.invalid'\nvtxo_key_gap_limit = 42\nbitcoind_address = 'http://localhost:8332'\nbitcoind_cookiefile = 'private'\nbitcoind_zmq_address = 'tcp://localhost:1'\n";

	#[test]
	fn switch_both_ways_and_protect_credentials() {
		let mut input: Request = serde_json::from_value(json!({"kind":"electrum","endpoint":"tcp://example.onion:50001","action":"test"})).unwrap();
		let electrum = propose(ORIGINAL, &input).unwrap();
		assert!(!electrum.contains("bitcoind"));
		let config = Config::from_toml(bitcoin::Network::Regtest, &electrum).unwrap();
		assert!(config.electrum_use_host_tor);
		assert_eq!(config.vtxo_key_gap_limit, 42);
		assert_eq!(config.server_address, "https://ark.invalid");
		input.kind = "rpc".into();
		input.endpoint = "http://127.0.0.1:8332".into();
		input.username = "fixture".into();
		input.password = "sensitive\"\\#".into();
		let rpc = propose(&electrum, &input).unwrap();
		assert!(!rpc.contains("electrum"));
		let config = Config::from_toml(bitcoin::Network::Regtest, &rpc).unwrap();
		assert_eq!(config.bitcoind_pass.as_ref().unwrap().leak_ref(), &input.password);
		assert_eq!(describe(&config), json!({"kind":"rpc","endpoint":"http://127.0.0.1:8332/","tor":false,"fingerprint":null}));
		for url in ["http://user:secret@localhost:8332", "http://public.example:8332", "https://node.onion", "https://node/?secret"] {
			input.endpoint = url.into();
			assert!(propose(&electrum, &input).is_err());
		}
	}

	#[test]
	fn staged_change_is_atomic_cancellable_and_rejects_stale_configuration() {
		let dir = tempfile::tempdir().unwrap();
		let path = dir.path();
		let current = path.join(CURRENT);
		let stage = || write_atomic_owner_only(&path.join(NEXT), (marker(ORIGINAL.as_bytes()) + "new").as_bytes()).unwrap();
		fs::write(&current, ORIGINAL).unwrap();
		stage();
		assert!(pending(path).unwrap().is_some());
		discard(path).unwrap();
		assert_eq!(fs::read_to_string(&current).unwrap(), ORIGINAL);
		stage();
		commit(path).unwrap();
		assert_eq!(fs::read_to_string(&current).unwrap(), "new");
		stage();
		assert!(pending(path).unwrap().is_none());
		assert!(!path.join(NEXT).exists());
	}
}
