
#[macro_use]
extern crate anyhow;

pub mod api;
pub mod auth;
pub mod config;
pub mod error;
mod desktop_handoff;
#[cfg(feature = "web-ui")]
pub mod web;
#[cfg(feature = "web-ui")]
pub mod profiles;
#[cfg(feature = "swagger-ui")]
mod swagger;

mod notifications;
mod request_body;

pub use crate::config::Config;
use crate::notifications::NotificationManager;
pub use axum::http;

use crate::auth::AuthToken;
use crate::error::{ErrorResponse, unprocessable};

use std::collections::HashMap;
use std::net::SocketAddr;
use std::pin::Pin;
use std::sync::Arc;

use anyhow::Context;
use axum::routing::get;
use chrono::{DateTime, Utc};
use log::{error, warn, info};
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;
use axum::http::{header, Method, HeaderValue};
use tower_http::cors::CorsLayer;
use utoipa::{Modify, OpenApi};
use utoipa::openapi::security::{HttpAuthScheme, HttpBuilder, SecurityScheme};
use utoipa_axum::router::OpenApiRouter;

use bark::Wallet;
use bark::onchain::OnchainWalletTrait;
use bark_json::web::CreateWalletRequest;

type BoxFuture<T> =
	Pin<Box<dyn Future<Output = T> + Send + 'static>>;

/// The second argument is present only after the server verifies a new seed.
pub type OnWalletCreate = dyn Fn(CreateWalletRequest, Option<String>)
	-> BoxFuture<anyhow::Result<Wallet>> + Send + Sync;

pub type OnWalletDelete = dyn Fn()
	-> BoxFuture<anyhow::Result<()>> + Send + Sync;

/// A hook that returns the wallet's BIP-39 mnemonic phrase.
pub type OnGetMnemonic = dyn Fn()
	-> BoxFuture<anyhow::Result<String>> + Send + Sync;

type PrepareSeed = fn(bark_json::web::SeedGeneration) -> anyhow::Result<String>;

const CRATE_VERSION : &'static str = env!("CARGO_PKG_VERSION");

// NB please keep below 1000 chars for crates.io publish
const API_DESCRIPTION: &str = "\
A simple REST API for barkd, a wallet daemon for integrating bitcoin payments into your app over HTTP. Supports self-custodial Lightning, Ark, and on-chain out of the box.

barkd is a long-running daemon best suited for always-on or high-connectivity environments like nodes, servers, desktops, and point-of-sale terminals.

All endpoints return JSON. Amounts are denominated in satoshis.";

#[derive(OpenApi)]
#[openapi(
	paths(
		ping,
	),
	nest(
		(path = "/api/v1/boards", api = api::v1::boards::BoardsApiDoc),
		(path = "/api/v1/withdrawals", api = api::v1::withdrawals::WithdrawalsApiDoc),
		(path = "/api/v1/exits", api = api::v1::exits::ExitsApiDoc),
		(path = "/api/v1/fees", api = api::v1::fees::FeesApiDoc),
		(path = "/api/v1/history", api = api::v1::history::HistoryApiDoc),
		(path = "/api/v1/lightning", api = api::v1::lightning::LightningApiDoc),
		(path = "/api/v1/message", api = api::v1::message::MessageApiDoc),
		(path = "/api/v1/onchain", api = api::v1::onchain::OnchainApiDoc),
		(path = "/api/v1/wallet", api = api::v1::wallet::WalletApiDoc),
		(path = "/api/v1/bitcoin", api = api::v1::bitcoin::BitcoinApiDoc),
		(path = "/api/v1/notifications", api = api::v1::notifications::NotificationsApiDoc),
	),
	info(
		title = "barkd REST API",
		version = CRATE_VERSION,
		description = API_DESCRIPTION,
	),
	security(
		("bearer" = []),
	),
	modifiers(&BearerSecurity),
)]
pub struct ApiDoc;

struct BearerSecurity;

impl Modify for BearerSecurity {
	fn modify(&self, openapi: &mut utoipa::openapi::OpenApi) {
		let components = openapi.components.get_or_insert_with(Default::default);
		components.add_security_scheme(
			"bearer",
			SecurityScheme::Http(
				HttpBuilder::new()
					.scheme(HttpAuthScheme::Bearer)
					.bearer_format("AuthToken")
					.description(Some("Base64url-encoded auth token"))
					.build(),
			),
		);
	}
}

fn cors_layer(config: &Config) -> CorsLayer {
	if config.allowed_origins.is_empty() {
		return CorsLayer::new(); // deny all cross-origin
	}

	// Origins are validated at config construction time.
	let origins: Vec<HeaderValue> = config.allowed_origins.iter()
		.map(|o| o.parse().expect("pre-validated"))
		.collect();

	CorsLayer::new()
		.allow_origin(origins)
		.allow_methods([Method::GET, Method::POST, Method::DELETE])
		.allow_headers([header::CONTENT_TYPE, header::AUTHORIZATION])
}

async fn shutdown_signal(shutdown: CancellationToken) {
	shutdown.cancelled().await;
}

/// A server that serves a REST API for the bark [Wallet]
pub struct RestServer {
	local_addr: SocketAddr,
	shutdown: CancellationToken,
	jh: JoinHandle<()>,
	state: Arc<ServerState>,
}

#[derive(Clone)]
pub struct ServerWallet {
	wallet: Wallet,
	notification_mngr: NotificationManager,
}

impl ServerWallet {
	pub fn new(wallet: Wallet, shutdown: CancellationToken) -> Self {
		Self {
			wallet: wallet.clone(),
			notification_mngr: NotificationManager::start(wallet, shutdown),
		}
	}

	/// Stop the wallet's background tasks, waking any request waiting on them.
	pub fn stop(&self) {
		self.notification_mngr.stop();
		self.wallet.stop_daemon();
	}

	/// Stop the wallet's background tasks and wait until they have finished.
	pub async fn stop_wait(&self) -> anyhow::Result<()> {
		let notification_res = self.notification_mngr.stop_wait().await;
		let wallet_res = self.wallet.stop_daemon_wait().await;

		notification_res?;
		wallet_res
	}
}

impl std::ops::Deref for ServerWallet {
	type Target = Wallet;

	fn deref(&self) -> &Self::Target {
		&self.wallet
	}
}

/// Shared state held by the REST server.
///
/// Construct via [`ServerState::builder`].
///
/// The handlers share the state as an [Arc], so the fields themselves don't
/// need to be individually shareable.
pub struct ServerState {
	shared: Arc<SharedState>,
	segwit: bool,
}

impl std::ops::Deref for ServerState {
	type Target = SharedState;
	fn deref(&self) -> &Self::Target { &self.shared }
}

/// Both account routes share lifecycle locks, authentication, review and journal state.
pub struct SharedState {
	#[cfg(feature = "web-ui")]
	pub profiles: Option<Arc<profiles::Profiles>>,
	#[cfg(feature = "web-ui")]
	pub(crate) jam_pairings: tokio::sync::Mutex<()>,
	pub(crate) withdrawal_review: tokio::sync::Mutex<Option<api::v1::withdrawals::PreparedWithdrawal>>,
	pub(crate) board_review: tokio::sync::Mutex<Option<api::v1::boards::PreparedBoard>>,
	pub(crate) send_review: tokio::sync::Mutex<Option<api::v1::onchain::PreparedSend>>,
	pub(crate) replacement: tokio::sync::Mutex<Option<(Arc<tokio::sync::RwLock<dyn OnchainWalletTrait>>, bark::onchain::replacement::PreparedReplacement)>>,
	#[cfg(feature = "web-ui")]
	pub(crate) hardware: tokio::sync::Mutex<api::v1::hardware::Accounts>,
	#[cfg(feature = "web-ui")]
	pub(crate) remote_node: tokio::sync::Mutex<api::v1::remote_node::Sessions>,
	#[cfg(feature = "web-ui")]
	pub(crate) submissions: tokio::sync::Mutex<()>,
	#[cfg(feature = "web-ui")]
	pub(crate) bridge: tokio::sync::Mutex<api::v1::bridge::Sessions>,
	wallet: parking_lot::RwLock<Option<ServerWallet>>,
	shutdown: CancellationToken,
	auth_token: Option<AuthToken>,

	/// A hook to be called when a wallet is created, returning a
	/// [Wallet] to be added to the server state
	on_wallet_create: Option<Box<OnWalletCreate>>,
	prepare_seed: Option<PrepareSeed>,
	/// A hook to be called when a wallet is deleted,
	///in addition to removing the wallet from the server state
	on_wallet_delete: Option<Box<OnWalletDelete>>,
	/// A hook to be called to retrieve the wallet's mnemonic phrase.
	/// When `None`, the mnemonic endpoint responds with 404.
	on_get_mnemonic: Option<Box<OnGetMnemonic>>,

	/// Serializes wallet creation and deletion.
	///
	/// A delete takes the wallet out of [Self::wallet] before it stops the
	/// background tasks and wipes the files. Without this lock a concurrent
	/// create would see the empty state and build a wallet whose files the
	/// wipe then removes.
	wallet_lifecycle: tokio::sync::Mutex<()>,
	/// Per-profile, one-use commitment. Never store a pending phrase.
	seed_check: parking_lot::Mutex<Option<(std::time::Instant, bitcoin::hashes::sha256::Hash)>>,

	/// A map of websocket tickets to their creation time
	///
	/// Note: this map is only stored in memory and not persisted
	/// to the database, any server restart will clear the map.
	websocket_tickets: tokio::sync::RwLock<HashMap<String, DateTime<Utc>>>,

	#[cfg(feature = "web-ui")]
	pub(crate) web: Option<web::WebConfig>,
}

/// Builder for [`ServerState`].
///
/// ```ignore
/// let state = ServerState::builder()
///     .wallet(server_wallet)
///     .auth_token(token)
///     .on_wallet_create(create_hook)
///     .build();
/// ```
pub struct ServerStateBuilder {
	#[cfg(feature = "web-ui")]
	profiles: Option<Arc<profiles::Profiles>>,
	wallet: Option<Wallet>,
	auth_token: Option<AuthToken>,
	on_wallet_create: Option<Box<OnWalletCreate>>,
	prepare_seed: Option<PrepareSeed>,
	on_wallet_delete: Option<Box<OnWalletDelete>>,
	on_get_mnemonic: Option<Box<OnGetMnemonic>>,
	#[cfg(feature = "web-ui")]
	web: Option<web::WebConfig>,
}

impl ServerStateBuilder {
	pub fn new() -> Self {
		Self {
			#[cfg(feature = "web-ui")]
			profiles: None,
			wallet: None,
			auth_token: None,
			on_wallet_create: None,
			prepare_seed: None,
			on_wallet_delete: None,
			on_get_mnemonic: None,
			#[cfg(feature = "web-ui")]
			web: None,
		}
	}

	pub fn wallet(mut self, wallet: impl Into<Option<Wallet>>) -> Self {
		self.wallet = wallet.into();
		self
	}

	pub fn auth_token(mut self, token: impl Into<Option<AuthToken>>) -> Self {
		self.auth_token = token.into();
		self
	}

	pub fn prepare_seed(mut self, generate: PrepareSeed) -> Self {
		self.prepare_seed = Some(generate);
		self
	}

	pub fn on_wallet_create(mut self, hook: impl Into<Option<Box<OnWalletCreate>>>) -> Self {
		self.on_wallet_create = hook.into();
		self
	}

	pub fn on_wallet_delete(mut self, hook: impl Into<Option<Box<OnWalletDelete>>>) -> Self {
		self.on_wallet_delete = hook.into();
		self
	}

	pub fn on_get_mnemonic(mut self, hook: impl Into<Option<Box<OnGetMnemonic>>>) -> Self {
		self.on_get_mnemonic = hook.into();
		self
	}

	#[cfg(feature = "web-ui")]
	pub fn web(mut self, web: impl Into<Option<web::WebConfig>>) -> Self {
		self.web = web.into();
		self
	}

	#[cfg(feature = "web-ui")]
	pub fn profiles(mut self, profiles: Arc<profiles::Profiles>) -> Self {
		self.profiles = Some(profiles);
		self
	}

	pub fn build(self, shutdown: CancellationToken) -> ServerState {
		let wallet_opt = match &self.wallet {
			Some(wallet) => Some(ServerWallet::new(wallet.clone(), shutdown.clone())),
			None => None,
		};
		ServerState { segwit: false, shared: Arc::new(SharedState {
			#[cfg(feature = "web-ui")]
			profiles: self.profiles,
			#[cfg(feature = "web-ui")]
			jam_pairings: tokio::sync::Mutex::new(()),
			replacement: tokio::sync::Mutex::new(None),
			board_review: tokio::sync::Mutex::new(None),
			withdrawal_review: tokio::sync::Mutex::new(None),
			send_review: tokio::sync::Mutex::new(None),
			#[cfg(feature = "web-ui")]
			hardware: tokio::sync::Mutex::new(Default::default()),
			#[cfg(feature = "web-ui")]
			remote_node: tokio::sync::Mutex::new(Default::default()),
			#[cfg(feature = "web-ui")]
			submissions: tokio::sync::Mutex::new(()),
			#[cfg(feature = "web-ui")]
			bridge: tokio::sync::Mutex::new(Default::default()),
			wallet: parking_lot::RwLock::new(wallet_opt),
			shutdown: shutdown,
			auth_token: self.auth_token,
			on_wallet_create: self.on_wallet_create,
			prepare_seed: self.prepare_seed,
			seed_check: parking_lot::Mutex::new(None),
			on_wallet_delete: self.on_wallet_delete,
			on_get_mnemonic: self.on_get_mnemonic,
			wallet_lifecycle: tokio::sync::Mutex::new(()),
			websocket_tickets: tokio::sync::RwLock::new(HashMap::new()),
			#[cfg(feature = "web-ui")]
			web: self.web,
		}) }
	}
}

impl Default for ServerStateBuilder {
	fn default() -> Self {
		Self::new()
	}
}

impl ServerState {
	pub fn builder() -> ServerStateBuilder {
		ServerStateBuilder::new()
	}

	pub fn stop_wallet(&self) {
		if let Some(wallet) = self.wallet.read().as_ref() { wallet.stop(); }
	}

	pub async fn stop_wallet_wait(&self) -> anyhow::Result<()> {
		let wallet = self.wallet.read().clone();
		if let Some(wallet) = wallet { wallet.stop_wait().await?; }
		Ok(())
	}

	pub fn require_wallet(&self) -> Result<Wallet, ErrorResponse> {
		let wallet_opt = self.wallet.read();
		let Some(wallet) = wallet_opt.as_ref() else {
			unprocessable!("No wallet set");
		};
		Ok(wallet.wallet.clone())
	}

	pub fn require_onchain(&self) -> Result<Arc<tokio::sync::RwLock<dyn OnchainWalletTrait>>, ErrorResponse> {
		let wallet = self.require_wallet()?;
		let onchain_opt = if self.segwit { wallet.segwit() } else { wallet.onchain() };
		let Some(onchain) = onchain_opt.as_ref() else {
			unprocessable!("No onchain wallet configured");
		};
		Ok(onchain.clone())
	}

	pub fn require_notifications(&self) -> Result<NotificationManager, ErrorResponse> {
		let wallet_opt = self.wallet.read();
		let Some(wallet) = wallet_opt.as_ref() else {
			unprocessable!("No wallet set");
		};
		Ok(wallet.notification_mngr.clone())
	}

	pub fn auth_token(&self) -> Option<&AuthToken> {
		self.auth_token.as_ref()
	}
}

impl RestServer {
	/// Start a new [RestServer] with the given config and [ServerState].
	///
	/// Build the state via [`ServerState::builder`]. The state is shared with
	/// the request handlers through the [Arc], so the caller can keep a handle
	/// on it.
	pub async fn start(
		config: &Config,
		state: Arc<ServerState>,
		shutdown: CancellationToken,
	) -> anyhow::Result<Self> {
		Self::start_inner(config, state, shutdown, false).await
	}

	/// Start an authenticated loopback UI with single-use desktop browser handoff.
	pub async fn start_desktop(
		config: &Config,
		state: Arc<ServerState>,
		shutdown: CancellationToken,
	) -> anyhow::Result<Self> {
		Self::start_inner(config, state, shutdown, true).await
	}

	async fn start_inner(
		config: &Config,
		state: Arc<ServerState>,
		shutdown: CancellationToken,
		desktop: bool,
	) -> anyhow::Result<Self> {
		if desktop && (!config.host.is_loopback() || state.auth_token().is_none()) {
			bail!("Desktop handoff requires authenticated loopback binding");
		}
		let (router, _api) = OpenApiRouter::with_openapi(ApiDoc::openapi())
			.split_for_parts();

		let listener = tokio::net::TcpListener::bind(config.socket_addr()).await
			.context("Failed to bind to address")?;
		let socket_addr = listener.local_addr().context("Failed to read listener address")?;

		if state.auth_token().is_none() {
			warn!("No auth token configured — all authentication is disabled");
		}

		let router = router
			.route("/ping", get(ping))
			.nest("/api/v1", api::v1::router(&state));

		#[cfg(feature = "web-ui")]
		let router = router.merge(profiles::router(&state));

		#[cfg(feature = "swagger-ui")]
		let router = {
			log::info!("Swagger UI is hosted on http://{}/swagger-ui", socket_addr);
			router.merge(swagger::router(_api.clone()))
		};

		#[cfg(feature = "web-ui")]
		let (router, web_ui_attached) = web::attach_web_routes(router, &state);

		#[cfg(not(feature = "web-ui"))]
		let (router, web_ui_attached) = (router.fallback(error::route_not_found), false);

		let router = if desktop {
			if !web_ui_attached { bail!("Desktop handoff requires the embedded wallet UI"); }
			router.merge(desktop_handoff::router(&state, socket_addr.to_string()))
		} else { router };

		log::info!("Server starting on http://{}", socket_addr);

		if web_ui_attached {
			log::info!("Paperclip wallet UI: http://{}/ (authentication required)", socket_addr);
		}

		// then finish running the server
		let router = router
			.layer(cors_layer(config))
			.layer(axum::middleware::from_fn(error::log_errors))
			.layer(axum::middleware::from_fn_with_state(shutdown.clone(), request_body::interrupt_on_shutdown))
			.with_state(state.clone());

		let shutdown2 = shutdown.clone();
		let jh = tokio::spawn(async move {
			if let Err(e) = axum::serve(listener, router.into_make_service())
				.with_graceful_shutdown(shutdown_signal(shutdown2)).await
			{
				error!("Error running server: {:#}", e);
			} else {
				info!("Server stopped running");
			}
		});

		Ok(RestServer { local_addr: socket_addr, shutdown, jh, state })
	}

	/// The bound listener address, including the OS-assigned port when configured with zero.
	pub fn local_addr(&self) -> SocketAddr {
		self.local_addr
	}

	/// Stop the REST server
	pub fn stop(&self) {
		self.shutdown.cancel();
		self.state.stop_wallet();
		#[cfg(feature = "web-ui")]
		if let Some(profiles) = &self.state.profiles { profiles.stop(); }
	}

	/// Stop the REST server and wait for it to shut down
	pub async fn stop_wait(self) -> anyhow::Result<()> {
		self.stop();
		self.jh.await?;
		self.state.stop_wallet_wait().await?;
		#[cfg(feature = "web-ui")]
		if let Some(profiles) = &self.state.profiles { profiles.stop_wait().await?; }
		Ok(())
	}
}

#[utoipa::path(
	get,
	path = "/ping",
	summary = "Ping",
	security(()),
	extensions(
		("x-hidden" = json!(true))
	),
	responses(
		(status = 200, description = "Returns pong")
	)
)]
pub async fn ping() -> &'static str { "pong" }
