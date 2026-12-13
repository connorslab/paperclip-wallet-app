pub mod exits;
pub mod fees;
pub mod history;
pub mod lightning;
pub mod message;
pub mod notifications;
pub mod onchain;
pub mod boards;
pub mod withdrawals;
pub mod wallet;
pub mod bitcoin;
#[cfg(feature = "web-ui")]
pub mod joinblaket;
#[cfg(feature = "web-ui")]
pub mod hardware;
#[cfg(feature = "web-ui")]
pub mod remote_node;
#[cfg(feature = "web-ui")]
pub mod submissions;
#[cfg(feature = "web-ui")]
pub mod bridge;

use std::sync::Arc;

use axum::Router;

use crate::ServerState;
use crate::auth::authed_router;

/// Host receipts and credentials must be committed before dispatch. Windows
/// flushes the private file handle on both sides of its native atomic rename.
/// On Unix the directory entry also needs an fsync after replacement.
#[cfg(feature = "web-ui")]
fn write_host_record(path: &std::path::Path, bytes: &[u8]) -> anyhow::Result<()> {
	bark::fs_perms::write_atomic_owner_only(path, bytes)?;
	#[cfg(unix)]
	std::fs::File::open(path.parent().ok_or_else(|| anyhow::anyhow!("Missing record directory"))?)?.sync_all()?;
	Ok(())
}

pub fn router(state: &Arc<ServerState>) -> Router<Arc<ServerState>> {
	let router = Router::new()
		.nest("/lightning", authed_router(state, lightning::router()))
		.nest("/onchain", authed_router(state, onchain::router()))
		.nest("/boards", authed_router(state, boards::router()))
		.nest("/withdrawals", authed_router(state, withdrawals::router()))
		.nest("/exits", authed_router(state, exits::router()))
		.nest("/fees", authed_router(state, fees::router()))
		.nest("/history", authed_router(state, history::router()))
		.nest("/message", authed_router(state, message::router()))
		.nest("/wallet", authed_router(state, wallet::router()))
		.nest("/bitcoin", authed_router(state, bitcoin::router()))
		.nest("/notifications", notifications::router());
	#[cfg(feature = "web-ui")]
	let router = if state.web.as_ref().is_some_and(|web| web.desktop) {
		router.nest("/desktop-node", authed_router(state, crate::web::desktop_node::router()))
	} else { router };
	#[cfg(feature = "web-ui")]
	let router = router.nest("/joinblaket", authed_router(state, joinblaket::router()));
	#[cfg(feature = "web-ui")]
	let router = router.nest("/paired-jars", joinblaket::paired_router());
	#[cfg(feature = "web-ui")]
	let router = router.nest("/hardware", authed_router(state, hardware::router()));
	#[cfg(feature = "web-ui")]
	let router = router.nest("/remote-node", authed_router(state, remote_node::router()));
	#[cfg(feature = "web-ui")]
	let router = router.nest("/submissions", authed_router(state, submissions::router()));
	#[cfg(feature = "web-ui")]
	let router = router.nest("/bridge", authed_router(state, bridge::router()));
	// Account selection is part of the request path, never mutable global
	// state. A stale review cannot be committed against another account.
	#[cfg(feature = "web-ui")]
	let router = if state.web.is_some() {
		let focus = Arc::new(ServerState { shared: state.shared.clone(), segwit: true });
		let scoped = Router::new()
			.nest("/onchain", authed_router(&focus, onchain::router()))
			.nest("/boards", authed_router(&focus, boards::router()))
			.nest("/withdrawals", authed_router(&focus, withdrawals::router()))
			.nest("/hardware", authed_router(&focus, hardware::router()))
			.nest("/submissions", authed_router(&focus, submissions::router()))
			.nest("/wallet", authed_router(&focus, wallet::router()))
			.with_state(focus);
		router.nest("/segwit", scoped)
	} else { router };
	router
}
