use std::path::PathBuf;
use std::sync::Arc;
use std::time::{Duration, Instant};

use anyhow::{bail, ensure, Context};
use base64::{engine::general_purpose::STANDARD, Engine};
use bitcoin::{Amount, Network};
use bitcoin::hashes::{sha256, Hash};
use serde_json::{json, Value};
use rusqlite::OptionalExtension;

use bark::{Config, LightningSendOptions, OpenWalletArgs, Wallet, WalletSeed};
use bark::lock_manager::{LockManager, memory::MemoryLockManager};
use bark::onchain::{OnchainWallet, OnchainWalletTrait};
use bark::payment_request::PaymentInitOutput;
use bark::persist::{BarkPersister, sqlite::SqliteClient};
use crate::payment_attempt::{self, Attempt};

struct HardwareRequest {
	psbt: bitcoin::Psbt,
	time: Instant,
	signed: Option<bitcoin::Transaction>,
}

struct HardwareBoardRequest {
	psbt: bitcoin::Psbt,
	signed: Option<bitcoin::Psbt>,
	key: bitcoin::secp256k1::Keypair,
	expiry: bitcoin_ext::BlockHeight,
	reserve: u64,
	amount: u64,
	time: Instant,
	funding: crate::hardware::PublicFundingWallet,
	backend: Arc<bark::chain::ChainSource>,
}

// These checks have no spending side effects. A rejection here is safe to
// report as not_sent; errors after signing/submission must remain uncertain.
fn validate_send_review(request: &Value, review: Option<(&str, u64, u64, Instant)>) -> anyhow::Result<()> {
	let (destination, amount, total, time) = review.context("Review a new quote before sending")?;
	ensure!(time.elapsed() < Duration::from_secs(60), "Quote expired; review again");
	ensure!(text(request, "destination")? == destination && request["amount_sat"].as_u64() == Some(amount)
		&& request["total_sat"].as_u64() == Some(total), "Payment changed; review a new quote");
	Ok(())
}

async fn prepare_payment(wallet: &mut OnchainWallet, address: bitcoin::Address, request: &Value, rate: bitcoin::FeeRate) -> anyhow::Result<(bitcoin::Psbt,u64)> {
	if request["send_max"] == true {
		ensure!(!wallet.inner.is_mine(address.script_pubkey()), "Send Max needs a destination outside this account");
		let psbt = wallet.prepare_drain_tx(address.clone(), rate).await?;
		ensure!(psbt.unsigned_tx.output.len() == 1 && psbt.unsigned_tx.output[0].script_pubkey == address.script_pubkey(), "Unexpected Send Max outputs");
		let amount = psbt.unsigned_tx.output[0].value.to_sat();
		ensure!(amount > 0, "Balance is too small after fees");
		Ok((psbt,amount))
	} else {
		let amount = request["amount_sat"].as_u64().context("amount required")?;
		ensure!(amount > 0, "amount must be positive");
		Ok((wallet.prepare_tx(&[(address, Amount::from_sat(amount))],rate).await?,amount))
	}
}

fn account_setting(dir: &std::path::Path, set: Option<&str>) -> anyhow::Result<String> {
	let c = rusqlite::Connection::open(dir.join("db.sqlite"))?;
	c.execute("CREATE TABLE IF NOT EXISTS paperclip_account (id INTEGER PRIMARY KEY CHECK(id=1), kind TEXT NOT NULL)", [])?;
	if let Some(kind) = set {
		ensure!(["taproot", "segwit"].contains(&kind), "invalid on-chain account");
		c.execute("INSERT OR REPLACE INTO paperclip_account VALUES(1,?1)", [kind])?;
	}
	let kind: String = c.query_row("SELECT kind FROM paperclip_account WHERE id=1", [], |r| r.get(0)).optional()?.unwrap_or_else(|| "taproot".into());
	ensure!(["taproot", "segwit"].contains(&kind.as_str()), "invalid saved on-chain account");
	Ok(kind)
}
async fn mobile_onchain(dir: &std::path::Path, network: Network, seed: [u8;64], db: Arc<SqliteClient>, kind: &str) -> anyhow::Result<OnchainWallet> {
	if kind == "segwit" {
		ensure!(!crate::coinjoin::legacy_account(&dir.join("db.sqlite"))?, "Upgrade your existing Coinjoin account from Settings → Coinjoin before using the main SegWit account. Existing coins remain accessible there.");
		let named = Arc::new(SqliteClient::open(dir.join("db.sqlite"))?.with_bdk_namespace("main-bip84"));
		OnchainWallet::load_segwit_account(network, seed, named, 0).await
	} else {
		ensure!(kind == "taproot", "invalid on-chain account");
		OnchainWallet::load_or_create(network, seed, db).await
	}
}

pub struct Session {
	kind: String,
	hardware_board: Option<HardwareBoardRequest>,
	hardware_request: Option<HardwareRequest>,
	offer_task: Option<tokio::task::JoinHandle<()>>,
	receive_task: Option<tokio::task::JoinHandle<()>>,
	runtime: tokio::runtime::Runtime,
	dir: PathBuf,
	db: Arc<SqliteClient>,
	onchain: Arc<tokio::sync::RwLock<OnchainWallet>>,
	wallet: Option<Wallet>,
	ark_wallet: Option<Wallet>,
	// Retained independently of the async wallet for its whole lifetime.
	_lock: Box<dyn LockManager>,
	fingerprint: String,
	// A BIP32 fingerprint is a display/lookup hint, not a unique key identity.
	// This binding is memory-only and is never returned through the mobile API.
	seed_commitment: sha256::Hash,
	network: Network,
	quote: Option<(String, u64, u64, Instant, Option<Vec<ark::VtxoId>>)>,
	replacement_quote: Option<bark::onchain::replacement::PreparedReplacement>,
	onchain_quote: Option<(String, u64, bitcoin::Psbt, Instant)>,
	board_quote: Option<(u64, u64, u64, bitcoin::Psbt, bitcoin::secp256k1::Keypair, bitcoin_ext::BlockHeight, Instant)>,
}

impl Drop for Session {
	fn drop(&mut self) {
		if let Some(task) = self.offer_task.take() { task.abort(); }
		if let Some(task) = self.receive_task.take() { task.abort(); }
	}
}

/// An amount suggestion is not a quote and never grants permission to send.
fn arkoor_review_issue(issue: &bark::ArkoorAmountError, fixed_amount: bool) -> Value {
	json!({"review_issue": {
		"message": if fixed_amount { "This request has a fixed amount that the available Ark inputs cannot fund after recovery costs. Add funds or ask the recipient for a different amount." } else { &issue.message },
		"suggested_amount_sat": (!fixed_amount).then_some(issue.suggested_amount).flatten().map(|v| v.to_sat()),
		"maximum_amount_sat": (!fixed_amount).then_some(issue.maximum_amount).flatten().map(|v| v.to_sat()),
	}})
}

#[cfg(test)]
mod tests {
	use super::*;

	/// Public, unfunded regtest data for native Swift/JNI interoperability tests.
	/// Set the output path only when deliberately regenerating the checked fixture.
	#[test]
	fn native_backup_interop_fixture() {
		let base = tempfile::tempdir().unwrap();
		let seed = [29;64];
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":base.path()}), seed).unwrap();
		dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"select_onchain_account", "account":"segwit"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		let mut attempt = Attempt::new("ark", "public synthetic invoice".into(), 1000, 1100);
		attempt.attempt_id = "ab".repeat(32);
		attempt.payment_hash = Some("cd".repeat(32));
		attempt.created_at = 1735689600;
		payment_attempt::begin(base.path(), &payment_attempt::owner(Network::Regtest, &seed), &attempt).unwrap();
		let snapshot = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
		let segwit = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"select_onchain_account", "account":"taproot"}), seed).unwrap();
		let taproot = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		assert_eq!(snapshot["recovery_version"], 2);
		let fixture = json!({"archive": {"version":2, "network":"xbt-regtest", "walletID":"public-native-interop", "createdAt":0,
			"seed":STANDARD.encode(seed), "recoveryState":snapshot["database"]},
			"nextSegwitAddress":segwit["address"], "nextTaprootAddress":taproot["address"],
			"attemptID":attempt.attempt_id, "paymentHash":attempt.payment_hash,
			"publicRecoveryKey":STANDARD.encode([8;32])});
		if let Some(path) = std::env::var_os("PAPERCLIP_BACKUP_FIXTURE") {
			std::fs::write(path, serde_json::to_vec(&fixture).unwrap()).unwrap();
		}
	}

	#[test]
	fn payment_attempt_survives_native_backup_without_restoring_approval() {
		for source in ["lightning", "ark", "offboard"] {
			let base = tempfile::tempdir().unwrap();
			let original = base.path().join("original");
			let restored = base.path().join("restored");
			let seed = [29;64];
			let binding = payment_attempt::owner(Network::Regtest, &seed);
			let mut state = None;
			dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":original}), seed).unwrap();
			assert!(dispatch(&mut state, json!({"op":"outgoing_payment"}), seed).unwrap()["attempt"].is_null());
			let mut attempt = Attempt::new("ark", "public restore fixture".into(), 1000, 1100);
			if source == "offboard" { attempt.offboard_action_id = Some("ab".repeat(16)); }
			else if source == "ark" { attempt.ark_action_id = Some("ab".repeat(16)); }
			else { attempt.payment_hash = Some("ab".repeat(32)); }
			payment_attempt::begin(&original, &binding, &attempt).unwrap();
			let archive = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
			dispatch(&mut state, json!({"op":"close"}), seed).unwrap();
			dispatch(&mut state, json!({"op":"restore", "network":"xbt-regtest", "directory":restored, "database":archive["database"]}), seed).unwrap();
			dispatch(&mut state, json!({"op":"open", "network":"xbt-regtest", "directory":restored}), seed).unwrap();
			let saved = dispatch(&mut state, json!({"op":"outgoing_payment"}), seed).unwrap();
			assert_eq!(saved["attempt"]["attempt_id"], attempt.attempt_id);
			assert_eq!(saved["attempt"]["payment_hash"].as_str(), attempt.payment_hash.as_deref());
			assert_eq!(saved["attempt"]["ark_action_id"].as_str(), attempt.ark_action_id.as_deref());
			assert_eq!(saved["attempt"]["offboard_action_id"].as_str(), attempt.offboard_action_id.as_deref());
			assert_eq!(saved["attempt"]["state"], "unknown");
			assert!(state.as_ref().unwrap().quote.is_none());
			for op in ["send", "send_onchain", "quote", "quote_onchain"] {
				let error = dispatch(&mut state, json!({"op":op}), seed).unwrap_err();
				assert!(error.to_string().contains("previous payment"));
			}
			// A mismatched recovery record must fail before installing a restored DB.
			let conn = rusqlite::Connection::open(restored.join("db.sqlite")).unwrap();
			conn.execute("UPDATE paperclip_payment_attempt SET owner='another wallet'", []).unwrap();
			let damaged = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
			assert!(dispatch(&mut state, json!({"op":"verify_backup", "network":"xbt-regtest", "directory":base.path(), "database":damaged["database"]}), seed).is_err());
		}
	}

	#[test]
	fn send_review_rejections_are_not_uncertain_submissions() {
		let base = tempfile::tempdir().unwrap();
		let seed = [21; 64];
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":base.path().join("wallet")}), seed).unwrap();
		let mut psbt = bitcoin::Psbt::from_unsigned_tx(bitcoin::Transaction {
			version: bitcoin::transaction::Version::TWO, lock_time: bitcoin::absolute::LockTime::ZERO,
			input: vec![bitcoin::TxIn::default()],
			output: vec![bitcoin::TxOut { value: Amount::from_sat(1000), script_pubkey: bitcoin::ScriptBuf::new() }],
		}).unwrap();
		psbt.inputs[0].witness_utxo = Some(bitcoin::TxOut { value: Amount::from_sat(1100), script_pubkey: bitcoin::ScriptBuf::new() });
		for op in ["send", "send_onchain"] {
			let request = json!({"op":op, "destination":"reviewed recipient", "amount_sat":1000, "total_sat":1100});
			assert!(dispatch(&mut state, request.clone(), seed).is_err(), "Missing approval may mean a previous reply was lost");
			assert!(dispatch(&mut state, request.clone(), [22;64]).is_err(), "Key mismatch is not a payment receipt");
			for field in ["expired", "destination", "amount_sat", "total_sat", "disconnected"] {
				let time = Instant::now() - Duration::from_secs(if field == "expired" { 60 } else { 0 });
				let session = state.as_mut().unwrap();
				if op == "send" { session.quote = Some(("reviewed recipient".into(), 1000, 1100, time, None)); }
				else { session.onchain_quote = Some(("reviewed recipient".into(), 1000, psbt.clone(), time)); }
				let mut changed = request.clone();
				match field {
					"destination" => changed[field] = json!("another recipient"),
					"amount_sat" | "total_sat" => changed[field] = json!(999),
					_ => {},
				}
				let rejected = dispatch(&mut state, changed, seed).unwrap();
				assert_eq!(rejected["state"], "not_sent", "{op}/{field}");
				assert!(rejected.get("txid").is_none());
				assert!(rejected.get("payment_hash").is_none());
				let session = state.as_ref().unwrap();
				assert!(if op == "send" { session.quote.is_none() } else { session.onchain_quote.is_none() });
				// Rejection consumes the approval, never creates a reusable send.
				assert!(dispatch(&mut state, request.clone(), seed).is_err());
				assert_eq!(dispatch(&mut state, json!({"op":"overview_onchain"}), seed).unwrap()["total_sat"], 0);
			}
		}
		assert!(validate_send_review(&json!({"destination":"recipient", "amount_sat":1, "total_sat":2}),
			Some(("recipient", 1, 2, Instant::now()))).is_ok());
	}

	// Deterministic, unfunded fixtures with the same four-byte Ark fingerprint.
	fn colliding_fixture_seeds() -> ([u8; 64], [u8; 64]) {
		let mut first = [0u8; 64]; first[..8].copy_from_slice(&68878u64.to_le_bytes());
		let mut second = [0u8; 64]; second[..8].copy_from_slice(&85331u64.to_le_bytes());
		assert_ne!(first, second);
		assert_eq!(WalletSeed::new_from_seed(Network::Regtest, &first).fingerprint(),
			WalletSeed::new_from_seed(Network::Regtest, &second).fingerprint());
		(first, second)
	}

	#[test]
	fn fingerprint_collision_does_not_authorize_another_seed() {
		let (seed, other) = colliding_fixture_seeds();
		let directory = tempfile::tempdir().unwrap();
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":directory.path().join("wallet")}), seed).unwrap();
		for op in ["address_onchain", "overview_onchain", "backup"] {
			assert!(dispatch(&mut state, json!({"op":op}), other).is_err(), "A short fingerprint cannot authorize a request");
		}
		assert!(dispatch(&mut state, json!({"op":"address_onchain"}), seed).is_ok());
	}

	#[test]
	fn fingerprint_collision_does_not_match_another_backup() {
		let (seed, other) = colliding_fixture_seeds();
		let directory = tempfile::tempdir().unwrap();
		let mut foreign = None;
		dispatch(&mut foreign, json!({"op":"create", "network":"xbt-regtest", "directory":directory.path().join("other")}), other).unwrap();
		let archive = dispatch(&mut foreign, json!({"op":"backup"}), other).unwrap();
		drop(foreign);
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":directory.path().join("wallet")}), seed).unwrap();
		let request = json!({"op":"verify_backup", "network":"xbt-regtest", "directory":directory.path(), "database":archive["database"]});
		// Loading the backup must still check its full on-chain descriptors,
		// even when the supplied seed has the same short fingerprint.
		assert!(dispatch(&mut state, request.clone(), seed).is_err());
		let result = dispatch(&mut state, request, other).unwrap();
		assert_eq!(result, json!({"verified":true, "matches_current":false, "app_recovery_owner":archive["app_recovery_owner"]}));
		assert!(dispatch(&mut state, json!({"op":"address_onchain"}), seed).is_ok());
	}

	#[test]
	fn arkoor_alternatives_are_not_sendable_quotes_or_fixed_invoice_overrides() {
		let issue = bark::ArkoorAmountError {
			message: "Change below the recovery minimum".into(),
			suggested_amount: Some(bitcoin::Amount::from_sat(9632)),
			maximum_amount: Some(bitcoin::Amount::from_sat(11490)),
		};
		let result = super::arkoor_review_issue(&issue, false);
		assert_eq!(result["review_issue"]["suggested_amount_sat"], 9632);
		assert_eq!(result["review_issue"]["maximum_amount_sat"], 11490);
		assert!(result.get("total_sat").is_none());
		assert!(result.get("fee_sat").is_none());
		let fixed = super::arkoor_review_issue(&issue, true);
		assert!(fixed["review_issue"]["suggested_amount_sat"].is_null());
		assert!(fixed["review_issue"]["maximum_amount_sat"].is_null());
	}


	#[test]
	fn send_max_signs_reopened_taproot_and_segwit_accounts() {
		let rt = tokio::runtime::Runtime::new().unwrap();
		rt.block_on(async {
			let path = std::env::temp_dir().join(format!("paperclip-max-{}.sqlite", bitcoin::secp256k1::rand::random::<u64>()));
			let db = SqliteClient::open(&path).unwrap();
			for account in [None, Some(0), Some(1)] {
				let namespace = format!("segwit-{account:?}");
				let mut w = if let Some(account) = account { OnchainWallet::load_segwit_account(Network::Regtest,[22;64],Arc::new(db.clone().with_bdk_namespace(&namespace)),account).await.unwrap() }
					else { OnchainWallet::load_or_create(Network::Regtest,[22;64],Arc::new(db.clone())).await.unwrap() };
				let dest = bitcoin::Address::p2wpkh(&bitcoin::CompressedPublicKey(bitcoin::secp256k1::SecretKey::from_slice(&[31;32]).unwrap().public_key(&bitcoin::secp256k1::Secp256k1::new())),Network::Regtest);
				assert!(prepare_payment(&mut w,dest.clone(),&json!({"send_max":true}),bitcoin::FeeRate::from_sat_per_vb(2).unwrap()).await.is_err());
				bdk_wallet::test_utils::insert_checkpoint(&mut w.inner,bdk_wallet::chain::BlockId{height:1000,hash:"00".repeat(32).parse().unwrap()});
				bdk_wallet::test_utils::receive_output_in_latest_block(&mut w.inner,Amount::from_sat(30000));
				let change = w.inner.reveal_next_address(bdk_wallet::KeychainKind::Internal).address;
				let anchor = bdk_wallet::chain::ConfirmationBlockTime {
					block_id: w.inner.latest_checkpoint().block_id(), confirmation_time: 0,
				};
				bdk_wallet::test_utils::receive_output_to_address(&mut w.inner, change, Amount::from_sat(40000), anchor);
				// Reopen the persisted wallet: BDK no longer reloads secret signers implicitly.
				w.persist().await.unwrap();
				drop(w);
				let mut w = if let Some(account) = account { OnchainWallet::load_segwit_account(Network::Regtest,[22;64],Arc::new(db.clone().with_bdk_namespace(&namespace)),account).await.unwrap() }
					else { OnchainWallet::load_or_create(Network::Regtest,[22;64],Arc::new(db.clone())).await.unwrap() };
				let (mut psbt,amount) = prepare_payment(&mut w,dest.clone(),&json!({"send_max":true}),bitcoin::FeeRate::from_sat_per_vb(2).unwrap()).await.unwrap();
				assert_eq!(psbt.unsigned_tx.input.len(),2); assert_eq!(psbt.unsigned_tx.output.len(),1);
				assert_eq!(psbt.unsigned_tx.output[0].script_pubkey,dest.script_pubkey());
				assert_eq!(amount+psbt.fee().unwrap().to_sat(),70000);
				psbt = OnchainWalletTrait::sign_psbt(&mut w, psbt).await.unwrap();
				// FeeRate is sat/kwu: round the fee once, not the vsize before multiplying.
				let signed_weight = psbt.clone().extract_tx().unwrap().weight();
				let required_fee = bitcoin::FeeRate::from_sat_per_vb(2).unwrap() * signed_weight;
				assert!(psbt.fee().unwrap() >= required_fee, "account={account:?} fee={} required={required_fee}", psbt.fee().unwrap());
				let (_,higher_fee_amount) = prepare_payment(&mut w,dest,&json!({"send_max":true}),bitcoin::FeeRate::from_sat_per_vb(10).unwrap()).await.unwrap();
				assert!(higher_fee_amount < amount);
			}
			std::fs::remove_file(path).unwrap();
		});
	}

	#[test]
	fn backup_check_rejects_damaged_or_foreign_secondary_accounts() {
		let base = tempfile::tempdir().unwrap();
		let seed = [63;64];
		let mut foreign = None;
		let foreign_dir = base.path().join("foreign");
		dispatch(&mut foreign, json!({"op":"create","directory":foreign_dir,"network":"xbt-regtest"}), [64;64]).unwrap();
		dispatch(&mut foreign, json!({"op":"select_onchain_account","account":"segwit"}), [64;64]).unwrap();
		dispatch(&mut foreign, json!({"op":"address_onchain"}), [64;64]).unwrap();
		let foreign_conn = rusqlite::Connection::open(foreign_dir.join("db.sqlite")).unwrap();
		let foreign_changes: String = foreign_conn.query_row("SELECT changes FROM named_bdk_account WHERE name='main-bip84'", [], |row| row.get(0)).unwrap();
		for failure in ["invalid-selection", "selected-segwit", "inactive-segwit"] {
			let dir = base.path().join(failure);
			let mut state = None;
			dispatch(&mut state, json!({"op":"create","directory":dir,"network":"xbt-regtest"}), seed).unwrap();
			dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
			dispatch(&mut state, json!({"op":"select_onchain_account","account":"segwit"}), seed).unwrap();
			dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
			let before = state.as_ref().unwrap().onchain.clone();
			let conn = rusqlite::Connection::open(dir.join("db.sqlite")).unwrap();
			if failure == "invalid-selection" {
				conn.execute("UPDATE paperclip_account SET kind='unsupported'", []).unwrap();
			} else {
				conn.execute("UPDATE named_bdk_account SET changes=?1 WHERE name='main-bip84'", [&foreign_changes]).unwrap();
				if failure == "inactive-segwit" { conn.execute("UPDATE paperclip_account SET kind='taproot'", []).unwrap(); }
			}
			let backup = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
			let rejected = dispatch(&mut state, json!({"op":"verify_backup","directory":base.path(),"network":"xbt-regtest","database":backup["database"]}), seed).expect_err("Damaged accounts must fail before replacing a profile");
			if failure != "invalid-selection" { assert_eq!(format!("{rejected:#}"), "Backup SegWit account does not match its key or needs recovery"); }
			assert!(Arc::ptr_eq(&state.as_ref().unwrap().onchain, &before), "Checking a rejected archive must leave the active account open");
			let restored = base.path().join(format!("restore-{failure}"));
			assert!(dispatch(&mut None, json!({"op":"restore","directory":restored,"network":"xbt-regtest","database":backup["database"]}), seed).is_err());
			assert!(!restored.exists());
		}
		assert!(!std::fs::read_dir(base.path()).unwrap().any(|entry| {
			let name = entry.unwrap().file_name(); let name = name.to_string_lossy();
			name.starts_with("backup-check-") || name.starts_with("restore-staging-")
		}));
	}

	#[test]
	fn mobile_address_accounts_keep_balances_and_survive_restore() {
		let dir = std::env::temp_dir().join(format!("paperclip-accounts-{}", bitcoin::secp256k1::rand::random::<u64>()));
		let mut state = None;
		let seed = [63;64];
		dispatch(&mut state, json!({"op":"create","directory":dir,"network":"xbt-regtest"}), seed).unwrap();
		let tap = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"select_onchain_account","account":"segwit"}), seed).unwrap();
		let segwit = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		assert_ne!(tap, segwit);
		{
			let session = state.as_mut().unwrap();
			session.runtime.block_on(async {
				let mut wallet = session.onchain.write().await;
				bdk_wallet::test_utils::insert_checkpoint(&mut wallet.inner, bdk_wallet::chain::BlockId { height: 1000, hash: "00".repeat(32).parse().unwrap() });
				bdk_wallet::test_utils::receive_output_in_latest_block(&mut wallet.inner, Amount::from_sat(12345));
				wallet.persist().await.unwrap();
			});
		}
		assert_eq!(dispatch(&mut state, json!({"op":"overview_onchain"}), seed).unwrap()["total_sat"], 12345);
		assert_eq!(dispatch(&mut state, json!({"op":"addresses_onchain","change":true}), seed).unwrap()["shared_change_branch"], false);
		dispatch(&mut state, json!({"op":"select_onchain_account","account":"taproot"}), seed).unwrap();
		assert_eq!(dispatch(&mut state, json!({"op":"overview_onchain"}), seed).unwrap()["total_sat"], 0);
		assert_eq!(dispatch(&mut state, json!({"op":"addresses_onchain"}), seed).unwrap()["addresses"][0]["address"], tap["address"]);
		dispatch(&mut state, json!({"op":"select_onchain_account","account":"segwit"}), seed).unwrap();
		let backup = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"close"}), seed).unwrap();
		let restored = dir.with_extension("restored");
		dispatch(&mut state, json!({"op":"restore","directory":restored,"network":"xbt-regtest","database":backup["database"]}), seed).unwrap();
		dispatch(&mut state, json!({"op":"open","directory":restored,"network":"xbt-regtest"}), seed).unwrap();
		let overview = dispatch(&mut state, json!({"op":"overview_onchain"}), seed).unwrap();
		assert_eq!(overview["account"], "segwit"); assert_eq!(overview["total_sat"],12345);
		dispatch(&mut state, json!({"op":"close"}), seed).unwrap();
		std::fs::remove_dir_all(dir).unwrap(); std::fs::remove_dir_all(restored).unwrap();
	}

	#[test]
	fn electrum_ark_admission_requires_complete_safe_policy_and_package_relay() {
		let good = json!({"features": {"broadcast_package": true}, "policy": {
			"minrelaytxfee": 0.00001000, "mempoolminfee": 0.00001000, "dustrelayfee": 0.00003000,
		}});
		assert!(bark::electrum::validate_ark_capabilities(&good).is_ok());
		for field in ["minrelaytxfee", "mempoolminfee", "dustrelayfee"] {
			let mut missing = good.clone(); missing["policy"].as_object_mut().unwrap().remove(field);
			assert!(bark::electrum::validate_ark_capabilities(&missing).is_err());
			for bad in [json!(-1), json!(0.1), json!("0.000001"), Value::Null] {
				let mut policy = good.clone(); policy["policy"][field] = bad;
				assert!(bark::electrum::validate_ark_capabilities(&policy).is_err());
			}
		}
		let mut unsupported = good.clone(); unsupported["features"] = json!({});
		assert!(bark::electrum::validate_ark_capabilities(&unsupported).is_err());
	}

	#[test]
	fn electrum_package_errors_preserve_recovery_classification() {
		use bark::chain::{parse_electrum_package_result, BroadcastError};
		let parent: bitcoin::Txid = "11".repeat(32).parse().unwrap();
		let child: bitcoin::Txid = "22".repeat(32).parse().unwrap();
		let order = [parent, child];
		assert!(parse_electrum_package_result(&json!({"success": true}), &order).is_ok());
		assert!(parse_electrum_package_result(&json!({}), &order).is_err());
		let rejected = json!({"success": false, "errors": [
			{"txid": child, "error": "bad-txns-inputs-missingorspent"},
			{"txid": parent, "error": "insufficient fee, rejecting replacement"},
		]});
		assert_eq!(parse_electrum_package_result(&rejected, &order), Err(BroadcastError::InsufficientReplacementFee));
		assert!(parse_electrum_package_result(&json!({"success": true, "errors": [{}]}), &order).is_err());
	}

	#[test]
	fn mobile_seed_entropy_bip39_vectors() {
		let mut state = None;
		for (length, last) in [(16, "about"), (32, "art")] {
			let result = dispatch(&mut state, json!({"op": "seed_from_entropy", "entropy": STANDARD.encode(vec![0; length])}), [0; 64]).unwrap();
			let phrase = result["phrase"].as_str().unwrap();
			let expected = format!("{} {}", vec!["abandon"; if length == 16 { 11 } else { 23 }].join(" "), last);
			assert_eq!(phrase, expected);
		}
		for length in [0, 15, 17, 20, 31, 33] {
			assert!(dispatch(&mut state, json!({"op": "seed_from_entropy", "entropy": STANDARD.encode(vec![0; length])}), [0; 64]).is_err());
		}
		assert!(dispatch(&mut state, json!({"op": "seed_from_entropy", "entropy": "invalid!"}), [0; 64]).is_err());
	}

	#[test]
	fn mobile_seed_import_checks_length_checksum_and_derivation() {
		let mut state = None;
		let phrase = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about";
		let result = dispatch(&mut state, json!({"op": "seed_derive", "phrase": phrase}), [0; 64]).unwrap();
		let seed = STANDARD.decode(result["seed"].as_str().unwrap()).unwrap();
		let expected = "5eb00bbddcf069084889a8ab9155568165f5c453ccb85e70811aaed6f6da5fc19a5ac40b389cd370d086206dec8aa6c43daea6690f20ad3d8d48b2d2ce9e38e4";
		assert_eq!(seed.iter().map(|b| format!("{b:02x}")).collect::<String>(), expected);
		let generated = dispatch(&mut state, json!({"op": "seed_generate"}), [0; 64]).unwrap();
		assert_eq!(generated["phrase"].as_str().unwrap().split_whitespace().count(), 24);
		assert!(dispatch(&mut state, json!({"op": "seed_derive", "phrase": generated["phrase"]}), [0; 64]).is_ok());
		assert!(dispatch(&mut state, json!({"op": "seed_derive", "phrase": vec!["abandon"; 12].join(" ")}), [0; 64]).is_err());
		let fifteen = bip39::Mnemonic::from_entropy(&[0; 20]).unwrap();
		assert!(dispatch(&mut state, json!({"op": "seed_derive", "phrase": fifteen.to_string()}), [0; 64]).is_err());
	}

	#[test]
	fn public_wallets_reopen_with_separate_change_and_no_local_spending() {
		let base = std::env::temp_dir().join(format!("paperclip-public-{}-{}", std::process::id(),
			std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos()));
		let secp = bitcoin::secp256k1::Secp256k1::new();
		let root = bitcoin::bip32::Xpriv::new_master(Network::Regtest, &[7; 64]).unwrap();
		let account = root.derive_priv(&secp, &"m/84h/1h/0h".parse::<bitcoin::bip32::DerivationPath>().unwrap()).unwrap();
		let key = format!("[{}/84h/1h/0h]{}", root.fingerprint(&secp), bitcoin::bip32::Xpub::from_priv(&secp, &account));
		let (descriptor, _) = crate::hardware::descriptors(&key, "segwit", "", Network::Regtest, true).unwrap();
		let mut state = None;
		for kind in ["hardware", "watch"] {
			let directory = base.join(kind);
			let request = json!({"op": "create", "kind": kind, "descriptor": descriptor, "network": "xbt-regtest", "directory": directory});
			dispatch(&mut state, request, [8; 64]).unwrap();
			let first = dispatch(&mut state, json!({"op": "address_onchain"}), [8; 64]).unwrap();
			let change = dispatch(&mut state, json!({"op": "addresses_onchain", "change": true}), [8; 64]).unwrap();
			assert_eq!(change["shared_change_branch"], false);
			assert_ne!(first["address"], change["addresses"][0]["address"]);
			for op in ["send_onchain", "quote_onchain", "sign_message_onchain", "address_ark", "backup", "refresh", "ark_hardware_prepare", "ark_hardware_commit", "public_wallet_address", "coinjoin_create", "coinjoin_status"] {
				assert!(dispatch(&mut state, json!({"op": op}), [8; 64]).is_err(), "{kind} allowed {op}");
			}
			if kind == "watch" { assert!(dispatch(&mut state, json!({"op": "hardware_prepare"}), [8; 64]).is_err()); }
			dispatch(&mut state, json!({"op": "close"}), [8; 64]).unwrap();
			assert!(dispatch(&mut state, json!({"op": "open", "network": "xbt-regtest", "directory": directory}), [8; 64]).is_err());
			dispatch(&mut state, json!({"op": "open", "kind": kind, "descriptor": descriptor, "network": "xbt-regtest", "directory": directory}), [8; 64]).unwrap();
			let page = dispatch(&mut state, json!({"op": "addresses_onchain"}), [8; 64]).unwrap();
			assert_eq!(page["addresses"][0]["address"], first["address"]);
			let second = dispatch(&mut state, json!({"op": "address_onchain"}), [8; 64]).unwrap();
			assert_ne!(first, second);
			dispatch(&mut state, json!({"op": "close"}), [8; 64]).unwrap();
		}
		let hot = base.join("mobile-ark");
		dispatch(&mut state, json!({"op": "create", "network": "xbt-regtest", "directory": hot}), [9; 64]).unwrap();
		let source = json!({"directory": base.join("hardware"), "descriptor": descriptor, "identity": STANDARD.encode([8; 64])});
		let hardware_receive = dispatch(&mut state, json!({"op": "public_wallet_address", "source": source}), [9; 64]).unwrap();
		let hot_receive = dispatch(&mut state, json!({"op": "address_onchain"}), [9; 64]).unwrap();
		assert_ne!(hardware_receive, hot_receive);
		let mut wrong = source.clone(); wrong["identity"] = json!(STANDARD.encode([10; 64]));
		assert!(dispatch(&mut state, json!({"op": "public_wallet_address", "source": wrong}), [9; 64]).is_err());
		let mut watch = source.clone(); watch["directory"] = json!(base.join("watch"));
		assert!(dispatch(&mut state, json!({"op": "public_wallet_address", "source": watch}), [9; 64]).is_err());
		dispatch(&mut state, json!({"op": "close"}), [9; 64]).unwrap();
		dispatch(&mut state, json!({"op": "open", "kind": "hardware", "descriptor": descriptor, "network": "xbt-regtest", "directory": base.join("hardware")}), [8; 64]).unwrap();
		let page = dispatch(&mut state, json!({"op": "addresses_onchain"}), [8; 64]).unwrap();
		assert!(page["addresses"].as_array().unwrap().iter().any(|entry| entry["address"] == hardware_receive["address"] && entry["revealed"] == true));
		dispatch(&mut state, json!({"op": "close"}), [8; 64]).unwrap();
		std::fs::remove_dir_all(base).unwrap();
	}

	#[test]
	fn mobile_persistence_and_complete_backup_roundtrip() {
		let base = std::env::temp_dir().join(format!("paperclip-mobile-{}-{}", std::process::id(),
			std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).unwrap().as_nanos()));
		std::fs::create_dir(&base).unwrap();
		let original = base.join("original");
		let restored = base.join("restored");
		let seed = [42; 64];
		let mut state = None;
		let create = json!({"op": "create", "network": "xbt-regtest", "directory": original});
		dispatch(&mut state, create.clone(), seed).unwrap();
		assert!(dispatch(&mut state, json!({"op": "chain_health"}), seed).is_err());
		let overview = dispatch(&mut state, json!({"op": "overview_onchain"}), seed).unwrap();
		assert_eq!(overview["confirmed_sat"], 0);
		assert_eq!(overview["unconfirmed_sat"], 0);
		assert_eq!(overview["immature_sat"], 0);
		assert_eq!(overview["transactions"], json!([]));
		let first = dispatch(&mut state, json!({"op": "address_onchain"}), seed).unwrap();
		assert!(first["address"].as_str().unwrap().starts_with("bcrt1"));
		let proof = dispatch(&mut state, json!({"op": "sign_message_onchain", "address": first["address"], "message": "Exact message\n"}), seed).unwrap();
		let address = first["address"].as_str().unwrap().parse::<bitcoin::Address<_>>().unwrap().require_network(Network::Regtest).unwrap();
		assert!(bark::onchain::message::verify_onchain_message(&address, "Exact message\n", proof["signature"].as_str().unwrap()).unwrap());
		assert!(!bark::onchain::message::verify_onchain_message(&address, "Exact message", proof["signature"].as_str().unwrap()).unwrap());
		assert!(dispatch(&mut state, json!({"op": "sign_message_onchain", "address": first["address"], "message": "x".repeat(4097)}), seed).is_err());
		let page = dispatch(&mut state, json!({"op": "addresses_onchain"}), seed).unwrap();
		assert_eq!(page["addresses"][0]["address"], first["address"]);
		assert_eq!(page["addresses"][0]["revealed"], true);
		assert_eq!(page["addresses"][1]["revealed"], false);
		assert_eq!(page["has_more"], true);
		let last_page = dispatch(&mut state, json!({"op": "addresses_onchain", "start": 20}), seed).unwrap();
		assert_eq!(last_page["addresses"].as_array().unwrap().len(), 1);
		assert_eq!(last_page["has_more"], false);
		assert!(dispatch(&mut state, json!({"op": "addresses_onchain", "start": 21}), seed).is_err());
		assert!(dispatch(&mut state, json!({"op": "addresses_onchain", "start": 2147483648u64}), seed).is_err());
		let backup = dispatch(&mut state, json!({"op": "backup"}), seed).unwrap();
		dispatch(&mut state, json!({"op": "close"}), seed).unwrap();
		assert!(dispatch(&mut state, create, seed).is_err());
		let open = json!({"op": "open", "network": "xbt-regtest", "directory": original});
		assert!(dispatch(&mut state, open.clone(), [43; 64]).is_err());
		dispatch(&mut state, open, seed).unwrap();
		let second = dispatch(&mut state, json!({"op": "address_onchain"}), seed).unwrap();
		assert_ne!(first, second);
		assert_eq!(page["addresses"][1]["address"], second["address"]);
		let mut other = None;
		let restore = json!({"op": "restore", "network": "xbt-regtest", "directory": restored, "database": backup["database"]});
		dispatch(&mut other, restore.clone(), seed).unwrap();
		assert!(dispatch(&mut other, restore, seed).is_err());
		dispatch(&mut other, json!({"op": "open", "network": "xbt-regtest", "directory": restored}), seed).unwrap();
		assert_eq!(dispatch(&mut other, json!({"op": "address_onchain"}), seed).unwrap(), second);
		assert!(dispatch(&mut state, json!({"op": "send"}), seed).is_err());
		drop(state); drop(other);
		std::fs::remove_dir_all(base).unwrap();
	}
	#[test]
	fn own_wallet_destination_preserves_source_and_checks_identity() {
		let base = std::env::temp_dir().join(format!("paperclip-transfer-{}", bitcoin::secp256k1::rand::random::<u64>()));
		std::fs::create_dir(&base).unwrap();
		let source = base.join("source"); let target = base.join("target"); let missing = base.join("missing");
		let mut state = None;
		for (path, seed) in [(&source, [41;64]), (&target, [42;64])] {
			dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":path}), seed).unwrap();
			dispatch(&mut state, json!({"op":"close"}), seed).unwrap();
		}
		dispatch(&mut state, json!({"op":"open", "network":"xbt-regtest", "directory":source}), [41;64]).unwrap();
		let source_id = state.as_ref().unwrap().fingerprint.clone();
		let request = json!({"op":"wallet_destination_address", "network":"xbt-regtest", "directory":target});
		assert!(dispatch(&mut state, request.clone(), [43;64]).is_err());
		let first = dispatch(&mut state, request.clone(), [42;64]).unwrap();
		let second = dispatch(&mut state, request, [42;64]).unwrap();
		assert_ne!(first, second);
		assert_eq!(state.as_ref().unwrap().fingerprint, source_id);
		assert_eq!(state.as_ref().unwrap().dir, source);
		assert!(dispatch(&mut state, json!({"op":"wallet_destination_address", "network":"xbt-mainnet", "directory":target}), [42;64]).is_err());
		assert!(dispatch(&mut state, json!({"op":"wallet_destination_address", "network":"xbt-regtest", "directory":source}), [41;64]).is_err());
		assert!(dispatch(&mut state, json!({"op":"wallet_destination_address", "network":"xbt-regtest", "directory":missing}), [42;64]).is_err());
		assert!(!missing.exists());
		drop(state); std::fs::remove_dir_all(base).unwrap();
	}

	#[test]
	fn backup_export_preserves_older_snapshot_and_remains_restorable() {
		let base = tempfile::tempdir().unwrap();
		let source = base.path().join("source");
		let restored = base.path().join("restored");
		let seed = [41;64];
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":source}), seed).unwrap();
		let first = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		let old = source.join("snapshot.sqlite");
		std::fs::write(&old, b"older interrupted snapshot").unwrap();
		let archive = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
		assert_eq!(std::fs::read(&old).unwrap(), b"older interrupted snapshot");
		assert!(!std::fs::read_dir(&source).unwrap().any(|entry| entry.unwrap().file_name().to_string_lossy().starts_with("backup-export-")));
		let second = dispatch(&mut state, json!({"op":"address_onchain"}), seed).unwrap();
		assert_ne!(first, second);
		let mut other = None;
		dispatch(&mut other, json!({"op":"restore", "network":"xbt-regtest", "directory":restored, "database":archive["database"]}), seed).unwrap();
		dispatch(&mut other, json!({"op":"open", "network":"xbt-regtest", "directory":restored}), seed).unwrap();
		assert_eq!(dispatch(&mut other, json!({"op":"address_onchain"}), seed).unwrap(), second);
		assert_eq!(state.as_ref().unwrap().dir, source);
	}

	#[test]
	fn failed_restore_cleans_staging_and_allows_corrected_retry() {
		let base = tempfile::tempdir().unwrap();
		let source = base.path().join("source");
		let destination = base.path().join("restored");
		let mut state = None;
		let seed = [41; 64];
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":source}), seed).unwrap();
		let archive = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
		dispatch(&mut state, json!({"op":"close"}), seed).unwrap();
		let request = json!({"op":"restore", "network":"xbt-regtest", "directory":destination, "database":archive["database"]});
		let mut damaged = request.clone();
		damaged["database"] = json!(STANDARD.encode(b"damaged database"));
		let mut wrong_network = request.clone();
		wrong_network["network"] = json!("xbt-mainnet");
		for (attempt, key) in [(damaged, seed), (request.clone(), [42;64]), (wrong_network, seed)] {
			assert!(dispatch(&mut state, attempt, key).is_err());
			assert!(state.is_none());
			assert!(!destination.exists());
			assert_eq!(std::fs::read_dir(base.path()).unwrap().count(), 1, "failed restore left staging data");
		}
		// An older interrupted attempt is retained for manual recovery, but it
		// must not block a new restore or be reused as its staging directory.
		let previous = destination.with_extension("restore-staging");
		std::fs::create_dir(&previous).unwrap();
		std::fs::write(previous.join("keep"), b"previous recovery data").unwrap();
		dispatch(&mut state, request.clone(), seed).unwrap();
		assert_eq!(std::fs::read(previous.join("keep")).unwrap(), b"previous recovery data");
		assert_eq!(std::fs::read_dir(base.path()).unwrap().count(), 3);
		assert!(dispatch(&mut state, request, seed).is_err());
		dispatch(&mut state, json!({"op":"open", "network":"xbt-regtest", "directory":destination}), seed).unwrap();
		assert!(dispatch(&mut state, json!({"op":"address_onchain"}), seed).is_ok());
	}

	#[test]
	fn portable_restore_checks_full_owner_before_install_and_can_retry() {
		let (seed, collision) = colliding_fixture_seeds();
		let root = tempfile::tempdir().unwrap();
		let mut state = None;
		dispatch(&mut state, json!({"op":"create","network":"xbt-regtest","directory":root.path().join("source")}), seed).unwrap();
		let archive = dispatch(&mut state, json!({"op":"backup"}), seed).unwrap();
		let mut envelope = json!({"version":1,"owner":payment_attempt::owner(Network::Regtest, &collision),
			"records":[{"kind":"wallet_warning"}]});
		let check = |op: &str, directory: &std::path::Path, records: &Value| json!({"op":op,"network":"xbt-regtest",
			"directory":directory,"database":archive["database"],"app_recovery":records});
		let dest = root.path().join("restored");
		assert!(dispatch(&mut state, check("verify_backup", root.path(), &envelope), seed).is_err());
		assert!(dispatch(&mut None, check("restore", &dest, &envelope), seed).is_err());
		assert!(!dest.exists());
		assert_eq!(std::fs::read_dir(root.path()).unwrap().count(), 1);
		envelope["owner"] = archive["app_recovery_owner"].clone();
		let result = dispatch(&mut state, check("verify_backup", root.path(), &envelope), seed).unwrap();
		assert_eq!(result["app_recovery_owner"], archive["app_recovery_owner"]);
		dispatch(&mut None, check("restore", &dest, &envelope), seed).unwrap();
		assert!(dest.join("db.sqlite").is_file());
	}

	#[test]
	fn backup_check_preserves_active_wallet_and_cleans_staging() {
		let directory = tempfile::tempdir().unwrap();
		let source = directory.path().join("source");
		let mut state = None;
		dispatch(&mut state, json!({"op":"create", "network":"xbt-regtest", "directory":source}), [41;64]).unwrap();
		let archive = dispatch(&mut state, json!({"op":"backup"}), [41;64]).unwrap();
		let request = json!({"op":"verify_backup", "network":"xbt-regtest", "directory":directory.path(), "database":archive["database"]});
		let result = dispatch(&mut state, request.clone(), [41;64]).unwrap();
		assert_eq!(result, json!({"verified":true, "matches_current":true, "app_recovery_owner":archive["app_recovery_owner"]}));
		assert!(dispatch(&mut state, request.clone(), [42;64]).is_err());
		let mut invalid = request.clone(); invalid["database"] = json!(STANDARD.encode(b"damaged database"));
		assert!(dispatch(&mut state, invalid, [41;64]).is_err());
		assert_eq!(state.as_ref().unwrap().dir, source);
		assert_eq!(std::fs::read_dir(directory.path()).unwrap().count(), 1);
		drop(state);
	}

}

fn text<'a>(v: &'a Value, key: &str) -> anyhow::Result<&'a str> {
	v[key].as_str().with_context(|| format!("missing {key}"))
}

pub fn dispatch(state: &mut Option<Session>, request: Value, seed: [u8; 64]) -> anyhow::Result<Value> {
	let op = text(&request, "op")?;
	if op == "backup_capabilities" { return Ok(json!({"recovery_version":2, "app_recovery_version":1})); }
	if op == "joinblaket_jars" {
		let coins: Vec<bark::joinblaket::JarCoin> = serde_json::from_value(request["utxos"].clone())?;
		return Ok(json!({"jars": bark::joinblaket::jar_balances(&coins)?}));
	}
	if op == "seed_generate" {
		let phrase = bip39::Mnemonic::generate(24)?;
		return Ok(json!({"phrase": phrase.to_string()}));
	}
	if op == "seed_from_entropy" {
		let encoded = text(&request, "entropy")?;
		ensure!(encoded.len() <= 44, "invalid BIP39 entropy length");
		let entropy = STANDARD.decode(encoded)?;
		ensure!([16, 32].contains(&entropy.len()), "use 128 or 256 bits of entropy");
		let phrase = bip39::Mnemonic::from_entropy(&entropy)?;
		return Ok(json!({"phrase": phrase.to_string()}));
	}
	if op == "seed_derive" {
		let phrase = bip39::Mnemonic::parse(text(&request, "phrase")?)?;
		ensure!([12, 24].contains(&phrase.word_count()), "use a 12 or 24 word seed phrase");
		return Ok(json!({"seed": STANDARD.encode(phrase.to_seed(""))}));
	}
	let requested_network = || -> anyhow::Result<Network> {
		match text(&request, "network")? {
			"xbt-mainnet" => Ok(Network::Bitcoin),
			"xbt-regtest" => Ok(Network::Regtest),
			_ => bail!("unsupported XBT network"),
		}
	};
	if op == "wallet_destination_address" {
		let active = state.as_ref().context("Open the source wallet first")?;
		let directory = PathBuf::from(text(&request, "directory")?);
		ensure!(directory.join("db.sqlite").is_file(), "Destination wallet database is missing; restore its full backup first");
		ensure!(requested_network()? == active.network, "Destination wallet is on another network");
		ensure!(directory.canonicalize()? != active.dir.canonicalize()?, "Choose a different destination wallet");
		// A separate local session reveals one address. It never changes the source,
		// connects a backend, signs a transaction, or starts maintenance.
		let mut target = None;
		let mut open = request.clone(); open["op"] = json!("open");
		dispatch(&mut target, open, seed)?;
		return dispatch(&mut target, json!({"op": "address_onchain"}), seed);
	}
	if op == "verify_backup" {
		let network = requested_network()?;
		let parent = PathBuf::from(text(&request, "directory")?);
		ensure!(parent.is_absolute() && parent.is_dir(), "Backup check needs a private temporary directory");
		let staging = tempfile::Builder::new().prefix("backup-check-").tempdir_in(parent)?;
		let mut empty = None;
		// Exercise the real restore validator in an isolated directory. Dropping
		// staging removes both successful restores and partial error artifacts.
		let mut restore = json!({"op":"restore", "network":request["network"],
			"directory":staging.path().join("wallet"), "database":request["database"]});
		if let Some(records) = request.get("app_recovery") {
			restore["app_recovery"] = records.clone();
		}
		dispatch(&mut empty, restore, seed)?;
		let matches = state.as_ref().map(|active| active.kind == "hot" && active.network == network &&
			active.seed_commitment == sha256::Hash::hash(&seed)).unwrap_or(false);
		return Ok(json!({"verified":true, "matches_current":matches, "app_recovery_owner":payment_attempt::owner(network, &seed)}));
	}
	if op == "validate_public_wallet" {
		let (receive, change) = crate::hardware::descriptors(text(&request, "public_key")?, text(&request, "script")?,
			request["origin"].as_str().unwrap_or(""), requested_network()?, request["hardware"] == true)?;
		return Ok(json!({"receive": receive, "change": change}));
	}
	if op == "close" { *state = None; return Ok(json!({})); }
	if op == "restore" {
		ensure!(state.is_none(), "restore requires an empty session");
		let network = requested_network()?;
		let dir = PathBuf::from(text(&request, "directory")?);
		ensure!(dir.is_absolute() && !dir.exists(), "restore destination must not exist");
		let owner = payment_attempt::owner(network, &seed);
		if let Some(records) = request.get("app_recovery") {
			crate::app_recovery::validate(records, &owner)?;
		}
		let data = STANDARD.decode(text(&request, "database")?)?;
		ensure!(data.len() < 32 * 1024 * 1024, "backup too large");
		// A unique, private sibling keeps rename on the same filesystem. The
		// guard removes rejected data so a corrected archive can be retried.
		// Never reuse or delete staging data from an older interrupted attempt.
		let staging = tempfile::Builder::new().prefix("restore-staging-")
			.tempdir_in(dir.parent().context("restore destination needs a parent")?)?;
		let dbpath = staging.path().join("db.sqlite");
		std::fs::write(&dbpath, data)?;
		let conn = rusqlite::Connection::open(&dbpath)?;
		let integrity: String = conn.query_row("PRAGMA quick_check", [], |row| row.get(0))?;
		ensure!(integrity == "ok", "damaged recovery database");
		drop(conn);
		let db = Arc::new(SqliteClient::open(&dbpath)?);
		let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build()?;
		runtime.block_on(async {
			let properties = db.read_properties().await?.context("missing recovery properties")?;
			ensure!(properties.network == network && properties.fingerprint == WalletSeed::new_from_seed(network, &seed).fingerprint(),
				"backup key or network mismatch");
			OnchainWallet::load_or_create(network, seed, db.clone()).await?;
			// Verify secondary account descriptors even when Taproot is selected.
			// A successful backup check must not defer a wrong-key/schema failure
			// until after profile installation or the next account switch.
			let selected = account_setting(staging.path(), None)?;
			let conn = rusqlite::Connection::open(&dbpath)?;
			let named: bool = conn.query_row("SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE name='named_bdk_account')", [], |row| row.get(0))?;
			let saved_segwit = named && conn.query_row("SELECT EXISTS(SELECT 1 FROM named_bdk_account WHERE name='main-bip84')", [], |row| row.get::<_, bool>(0))?;
			drop(conn);
			if selected == "segwit" || saved_segwit {
				mobile_onchain(staging.path(), network, seed, db.clone(), "segwit").await
					.map_err(|_| anyhow::anyhow!("Backup SegWit account does not match its key or needs recovery"))?;
			}
			anyhow::Ok(())
		})?;
		payment_attempt::load(staging.path(), &owner)?;
		drop(db);
		std::fs::File::open(&dbpath)?.sync_all()?;
		std::fs::rename(staging.path(), dir)?;
		return Ok(json!({"restored": true}));
	}
	if op == "create" || op == "open" {
		ensure!(state.is_none(), "close the active wallet before opening another");
		let network = requested_network()?;
		let dir = PathBuf::from(text(&request, "directory")?);
		ensure!(dir.is_absolute(), "wallet path must be absolute");
		let dbpath = dir.join("db.sqlite");
		let kind = request["kind"].as_str().unwrap_or("hot");
		ensure!(["hot", "hardware", "watch"].contains(&kind), "unknown wallet type");
		let public = if kind != "hot" {
			Some(crate::hardware::descriptors(text(&request, "descriptor")?, "segwit", "", network, kind == "hardware")?)
		} else { None };
		let marker = dir.join("public-wallet.json");
		if op == "open" {
			if let Some((receive, change)) = &public {
				let saved: Value = serde_json::from_slice(&std::fs::read(&marker)?)?;
				ensure!(saved == json!({"kind": kind, "receive": receive, "change": change}), "public wallet identity mismatch");
			} else { ensure!(!marker.exists(), "this wallet requires its public descriptor"); }
		}
		if op == "create" { ensure!(!dbpath.exists(), "wallet already exists; reopen it"); }
		else { ensure!(dbpath.is_file(), "wallet database is missing; restore a backup"); }
		std::fs::create_dir_all(&dir)?;
		#[cfg(unix)] {
			use std::os::unix::fs::PermissionsExt;
			std::fs::set_permissions(&dir, std::fs::Permissions::from_mode(0o700))?;
		}
		let runtime = tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build()?;
		let wallet_seed = WalletSeed::new_from_seed(network, &seed);
		let fingerprint = wallet_seed.fingerprint();
		let lock = bark::lock_manager::platform_default(Some(&dir), Some(fingerprint))?;
		let db = Arc::new(SqliteClient::open(&dbpath)?);
		#[cfg(unix)] {
			use std::os::unix::fs::PermissionsExt;
			std::fs::set_permissions(&dbpath, std::fs::Permissions::from_mode(0o600))?;
		}
		let onchain = runtime.block_on(async {
			if op == "create" {
				let mut config = Config::network_default(network);
				config.server_address = "http://127.0.0.1:1".into();
				Wallet::create(network, &wallet_seed, &config, &*db, &*lock, true).await?;
			}
			let properties = db.read_properties().await?.context("wallet not initialized")?;
			ensure!(properties.network == network && properties.fingerprint == fingerprint,
				"recovery key or network does not match the wallet");
			if let Some((receive, change)) = &public {
				OnchainWallet::load_or_create_public(network, receive, change, db.clone()).await
			} else { mobile_onchain(&dir, network, seed, db.clone(), &account_setting(&dir, None)?).await }
		})?;
		if op == "create" && let Some((receive, change)) = &public {
			std::fs::write(&marker, serde_json::to_vec(&json!({"kind": kind, "receive": receive, "change": change}))?)?;
		}
		*state = Some(Session { kind: kind.into(), hardware_board: None, hardware_request: None, offer_task: None, receive_task: None, runtime, dir, db, onchain: Arc::new(tokio::sync::RwLock::new(onchain)),
			wallet: None, ark_wallet: None, _lock: lock, fingerprint: fingerprint.to_string(), seed_commitment: sha256::Hash::hash(&seed), network, quote: None, replacement_quote: None, onchain_quote: None, board_quote: None });
		return Ok(json!({"fingerprint": fingerprint.to_string()}));
	}
	let session = state.as_mut().context("open a wallet first")?;
	ensure!(sha256::Hash::hash(&seed) == session.seed_commitment,
		"wallet key mismatch");
	let payment_owner = payment_attempt::owner(session.network, &seed);
	if op == "outgoing_payment" {
		return Ok(json!({"attempt": payment_attempt::load(&session.dir, &payment_owner)?}));
	}
	if session.kind != "hot" {
		ensure!(matches!(op, "close" | "connect" | "config_template" | "chain_health" | "overview_onchain" | "addresses_onchain" | "address_onchain" | "sync_onchain" | "activity" | "hardware_prepare" | "hardware_import" | "hardware_broadcast" | "hardware_cancel"), "This public-only wallet supports on-chain monitoring and QR signing only");
	}
	if op.starts_with("hardware_") { ensure!(session.kind == "hardware", "Choose a QR-signing hardware wallet"); }
	if op == "backup" {
		// Keep each export private and independent of older interrupted
		// snapshots. The guard also cleans partial VACUUM output on failure.
		let staging = tempfile::Builder::new().prefix("backup-export-").tempdir_in(&session.dir)?;
		let path = staging.path().join("snapshot.sqlite");
		let conn = rusqlite::Connection::open(session.dir.join("db.sqlite"))?;
		conn.execute("VACUUM INTO ?1", [path.to_str().context("invalid path")?])?;
		ensure!(std::fs::metadata(&path)?.len() < 32 * 1024 * 1024, "backup exceeds mobile size limit");
		return Ok(json!({"database": STANDARD.encode(std::fs::read(&path)?), "fingerprint": session.fingerprint, "recovery_version":2, "app_recovery_owner":payment_owner}));
	}
	let network = session.network;
	let Session { runtime, wallet, ark_wallet, db, onchain, quote, onchain_quote, replacement_quote, board_quote, offer_task, receive_task, hardware_request, hardware_board, kind, dir, .. } = session;
	runtime.block_on(async {
		if op == "select_onchain_account" {
			ensure!(kind == "hot", "only mobile wallets can switch address accounts");

			let selected = text(&request, "account")?;
			let next = mobile_onchain(dir, network, seed, db.clone(), selected).await?;
			account_setting(dir, Some(selected))?;
			*onchain.write().await = next;
			*onchain_quote = None; *replacement_quote = None; *board_quote = None;
			return Ok(json!({"account":selected}));
		}
		if op == "sign_message_onchain" {
			let address = text(&request, "address")?.parse::<bitcoin::Address<_>>()?.require_network(network)?;
			let signature = onchain.read().await.sign_onchain_message(&address, text(&request, "message")?)?;
			return Ok(json!({"signature": signature, "format": "BIP322-simple"}));
		}
		if op == "overview_onchain" {
			let chain = onchain.read().await;
			let balance = chain.balance();
			return Ok(json!({"account": if kind == "hot" { account_setting(dir, None)? } else { "public".into() }, "confirmed_sat": balance.confirmed.to_sat(),
				"unconfirmed_sat": (balance.trusted_pending + balance.untrusted_pending).to_sat(),
				"immature_sat": balance.immature.to_sat(), "total_sat": balance.total().to_sat(),
				"transactions": chain.list_transaction_infos()?.iter().map(|tx| json!({
					"txid": tx.txid.to_string(), "change_sat": tx.balance_change.to_sat(),
					"confirmed": tx.confirmation.is_some(), "timestamp": tx.timestamp
				})).collect::<Vec<_>>() }));
		}
		if op == "addresses_onchain" {
			let start = request["start"].as_u64().unwrap_or(0);
			ensure!(start < 0x80000000, "invalid address index");
			let (entries, has_more) = onchain.read().await.address_page(start as u32, (kind != "hot" || account_setting(dir, None)? == "segwit") && request["change"].as_bool().unwrap_or(false))?;
			return Ok(json!({"shared_change_branch": kind == "hot" && account_setting(dir, None)? == "taproot", "has_more": has_more, "addresses": entries.into_iter().map(|(index, address, revealed)|
				json!({"index": index, "address": address, "revealed": revealed})).collect::<Vec<_>>()}));
		}
		if op == "address_onchain" {
			return Ok(json!({"address": OnchainWalletTrait::address(&mut *onchain.write().await).await?.to_string()}));
		}
		if op == "ark_hardware_cancel" {
			if let Some(pending) = hardware_board.as_ref() {
				if request["request_id"].as_str() == Some(&pending.psbt.unsigned_tx.compute_txid().to_string()) { *hardware_board = None; }
			}
			return Ok(json!({}));
		}
		if op == "public_wallet_address" {
			let source = crate::hardware::open_funding_wallet(&request["source"], network).await?;
			let address = OnchainWalletTrait::address(&mut *source.onchain.write().await).await?;
			return Ok(json!({"address": address.to_string()}));
		}
		if op == "hardware_cancel" { *hardware_request = None; return Ok(json!({})); }
		if op == "connect" {
			if let Some(task) = offer_task.take() { task.abort(); let _ = task.await; }
			if let Some(task) = receive_task.take() { task.abort(); let _ = task.await; }
			*quote = None;
			*replacement_quote = None;
			*onchain_quote = None;
			*board_quote = None;
			*hardware_board = None;
			*hardware_request = None;
			*wallet = None;
			*ark_wallet = None;
			let config: Config = serde_json::from_value(request["config"].clone())?;
			*wallet = Some(Wallet::open(network, WalletSeed::new_from_seed(network, &seed), config,
				OpenWalletArgs { persister: Some(db.clone()), onchain: Some(onchain.clone()),
					lock_manager: Some(Box::new(MemoryLockManager::new())), run_daemon: false,
					create_if_not_exists: false, ..Default::default() }).await?);
			if !request["ark_config"].is_null() {
				let config: Config = serde_json::from_value(request["ark_config"].clone())?;
				*ark_wallet = Some(Wallet::open(network, WalletSeed::new_from_seed(network, &seed), config,
					OpenWalletArgs { persister: Some(db.clone()), onchain: Some(onchain.clone()),
						lock_manager: Some(Box::new(MemoryLockManager::new())), run_daemon: false,
						create_if_not_exists: false, ..Default::default() }).await?);
			}
			return Ok(json!({"connected": true}));
		}
		if op == "config_template" { return Ok(serde_json::to_value(Config::network_default(network))?); }
		if op.starts_with("coinjoin_") {
			return crate::coinjoin::dispatch(dir, seed, network, wallet.as_ref(), ark_wallet.as_ref().or(wallet.as_ref()), &request).await;
		}
		if matches!(op, "send" | "send_onchain" | "quote" | "quote_onchain") {
			payment_attempt::require_resolved(dir, &payment_owner)?;
		}
		if op == "send" || op == "send_onchain" {
			// An absent quote could have been consumed by an earlier submission
			// whose response was lost. Do not turn that ambiguity into not_sent.
			ensure!(if op == "send" { quote.is_some() } else { onchain_quote.is_some() },
				"No usable quote remains. Check any earlier payment before reviewing another send");
			let preflight = (|| {
				let review = if op == "send" {
					quote.as_ref().map(|(destination, amount, total, time, _)| (destination.as_str(), *amount, *total, *time))
				} else if let Some((destination, amount, psbt, time)) = onchain_quote.as_ref() {
					Some((destination.as_str(), *amount, amount.checked_add(psbt.fee()?.to_sat()).context("Amount overflow")?, *time))
				} else { None };
				validate_send_review(&request, review)?;
				wallet.as_ref().context("Connect to a backend and review again")?;
				Ok::<_, anyhow::Error>(())
			})();
			if let Err(error) = preflight {
				if op == "send" { *quote = None; } else { *onchain_quote = None; }
				return Ok(json!({"state":"not_sent", "reason":error.to_string()}));
			}
		}
		let chain_wallet = wallet.as_ref().context("connect to a backend first")?;
		let w = if matches!(op, "chain_health" | "replacement_prepare" | "replacement_commit" | "sync_onchain" | "quote_onchain" | "send_onchain" | "activity" | "hardware_prepare" | "hardware_import" | "hardware_broadcast") {
			chain_wallet
		} else { ark_wallet.as_ref().unwrap_or(chain_wallet) };
		if op == "receive_listen" {
			if let Some(task) = offer_task.take() { task.abort(); let _ = task.await; }
			if let Some(task) = receive_task.take() { task.abort(); let _ = task.await; }
			if request["enabled"] == true {
				let offers = w.clone();
				*offer_task = Some(tokio::spawn(async move {
					loop {
						let _ = offers.serve_lightning_offer_requests().await;
						tokio::time::sleep(Duration::from_secs(5)).await;
					}
				}));
				let receives = w.clone();
				*receive_task = Some(tokio::spawn(async move {
					loop {
						let _ = receives.sync_pending_lightning_receives().await;
						let _ = receives.try_claim_all_lightning_receives(false).await;
						tokio::time::sleep(Duration::from_secs(5)).await;
					}
				}));
			}
			return Ok(json!({"listening_requested": request["enabled"] == true}));
		}
		match op {
			"check_outgoing_payment" => {
				let Some(mut attempt) = payment_attempt::load(dir, &payment_owner)? else { return Ok(json!({"attempt":null})); };
				if !attempt.unresolved() { return Ok(json!({"attempt":attempt})); }
				if let Some(hash) = attempt.legacy_invoice_hash(network) {
					attempt = payment_attempt::update(dir, &payment_owner, &attempt.attempt_id,
						&json!({"state":attempt.state, "payment_hash":hash}))?;
				}
				if attempt.txid.is_none() {
					if let Some(action) = &attempt.offboard_action_id {
						let movement = w.movement_for_action(action).await?;
						if let Some(txid) = payment_attempt::offboard_txid(&attempt, movement.as_ref())? {
							// Keep the reference even if the following chain lookup fails.
							attempt = payment_attempt::update(dir, &payment_owner, &attempt.attempt_id,
								&json!({"state":"unknown", "txid":txid.to_string()}))?;
						}
					}
				}
				let result = if let Some(hash) = &attempt.payment_hash {
					use bark::actions::lightning::pay::LightningSendState;
					// Read existing settlement evidence; do not drive or replay a send.
					let state = w.lightning_send_state(hash.parse()?).await?;
					json!({"state":match state {
						LightningSendState::Paid(_) => "paid", LightningSendState::InProgress(_) => "pending",
						LightningSendState::Unknown => "unknown",
					}})
				} else if let Some(action) = &attempt.ark_action_id {
					// Read the exact persisted action's movement without driving it.
					payment_attempt::ark_result(&attempt, w.movement_for_action(action).await?.as_ref())?
				} else if let Some(txid) = &attempt.txid {
					let mut state = "unknown";
					let mut confirmed = None;
					for candidate in std::iter::once(txid).chain(attempt.replacement_txids.iter()) {
						let status = chain_wallet.chain().tx_status(candidate.parse()?).await?;
						if status.is_confirmed() { state = "completed"; confirmed = Some(candidate); break; }
						if status.is_known() { state = "submitted"; }
					}
					json!({"state":state, "confirmed_txid":confirmed})
				} else { return Ok(json!({"attempt":attempt})); };
				Ok(json!({"attempt":payment_attempt::update(dir, &payment_owner, &attempt.attempt_id, &result)?}))
			},
			"balance_cached" => {
				let balance = w.balance().await?;
				Ok(json!({"ark_sat": balance.spendable.to_sat(), "pending_sat": balance.pending().to_sat()}))
			},
			"ark_backend_check" => { w.chain().require_funded_policy().await?; Ok(json!({"compatible": true})) },
			"inspect_payment_status" | "check_payment" => {
				use bark::actions::lightning::pay::LightningSendState;
				let hash = text(&request, "payment_hash")?.parse()?;
				let state = if op == "inspect_payment_status" {
					// Restored references are evidence for lookup, never instructions to resume an action.
					w.lightning_send_state(hash).await?
				} else {
					w.check_lightning_payment(hash, false).await?
				};
				Ok(json!({"state": match state {
					LightningSendState::Unknown => "unknown", LightningSendState::InProgress(_) => "pending",
					LightningSendState::Paid(_) => "paid",
				}}))
			},
			"activity" => Ok(json!({"movements": db.get_all_movements().await?,
				"onchain": onchain.read().await.list_transaction_infos()?.iter().map(|tx| json!({
					"txid": tx.txid.to_string(), "change_sat": tx.balance_change.to_sat(),
					"confirmed": tx.confirmation.is_some(), "timestamp": tx.timestamp
				})).collect::<Vec<_>>() })),
			"sync" | "sync_ark" => {
				w.chain().invalidate_caches().await;
				w.refresh_server().await.context("connecting to Ark server")?;
				w.chain().update_fee_rates(w.config().fallback_fee_rate).await.context("reading chain backend fee rates")?;
				if op == "sync" { chain_wallet.sync_onchain().await.context("synchronizing on-chain backend")?; }
				w.sync_pending_rounds().await?;
				w.sync_pending_arkoor_sends().await?;
				w.sync_pending_lightning_send_vtxos().await?;
				w.sync_pending_lightning_receives().await?;
				let receive_warning = w.try_claim_all_lightning_receives(false).await.err().map(|error| format!("{error:#}"));
				w.sync_pending_boards().await?;
				w.sync_pending_offboards().await?;
				w.sync_mailbox().await?;
				w.sync_force_exited_vtxos().await?;
				let recovery_warning = w.catchup_recovery_vtxos().await.err().map(|error| format!("{error:#}"));
				let balance = w.balance().await?;
				let tip = w.chain().tip().await?;
				let vtxos = w.vtxos().await?;
				Ok(json!({"receive_warning": receive_warning, "recovery_warning": recovery_warning, "tip": tip, "ark_sat": balance.spendable.to_sat(), "pending_sat": balance.pending().to_sat(),
					"onchain_sat": onchain.read().await.balance().total().to_sat(),
					"vtxos": vtxos.iter().map(|v| json!({"id": v.id().to_string(), "expiryHeight": v.expiry_height(),
						"spendable": v.state.kind() == bark::vtxo::VtxoStateKind::Spendable})).collect::<Vec<_>>() }))
			},
			"chain_health" => {
				// Force a live backend read; cached balances must not imply connectivity.
				chain_wallet.chain().invalidate_caches().await;
				let tip = chain_wallet.chain().tip().await?;
				Ok(json!({"connected": true, "tip": tip}))
			},
			"sync_onchain" => {
				let id = request["sync_id"].as_u64().unwrap_or(0);
				ensure!(!crate::is_sync_cancelled(id), "On-chain refresh paused.");
				let isolated = chain_wallet.chain().isolated_scan_source().await?;
				let scan_chain = isolated.as_ref().unwrap_or(chain_wallet.chain());
				tokio::select! {
					biased;
					_ = crate::sync_cancelled(id) => {
						if isolated.is_some() { scan_chain.interrupt_read(); }
						anyhow::bail!("On-chain refresh paused.");
					},
					result = async {
						scan_chain.invalidate_caches().await;
						let c = rusqlite::Connection::open(dir.join("db.sqlite"))?;
						c.execute("CREATE TABLE IF NOT EXISTS paperclip_account_scan (kind TEXT PRIMARY KEY)", [])?;
						let selected = account_setting(dir, None)?;
						let scanned: bool = c.query_row("SELECT EXISTS(SELECT 1 FROM paperclip_account_scan WHERE kind=?1)", [&selected], |r| r.get(0))?;
						if (kind == "hot" && selected == "segwit" && !scanned) || onchain.read().await.derivation_index(bdk_wallet::KeychainKind::External).is_none() {
							onchain.write().await.initial_wallet_scan(scan_chain, None).await?;
						} else { onchain.write().await.sync(scan_chain).await.context("synchronizing on-chain backend")?; }
						c.execute("INSERT OR IGNORE INTO paperclip_account_scan VALUES(?1)", [&selected])?;
						Ok(json!({"onchain_sat": onchain.read().await.balance().total().to_sat(), "tip": scan_chain.tip().await?}))
					} => result,
				}

			},
			"ark_hardware_prepare" => {
				*hardware_board = None;
				let amount = request["amount_sat"].as_u64().context("amount required")?;
				ensure!(amount > 0, "amount must be positive");
				w.chain().require_funded_policy().await?;
				let funding = crate::hardware::open_funding_wallet(&request["source"], network).await?;
				let config: Config = serde_json::from_value(request["source"]["config"].clone())?;
				// Only open the source's chain backend. No Ark client or local signer is
				// needed for a public funding wallet; preserve its explicit Tor route.
				let backend = Arc::new(bark::chain::ChainSource::new(config.chain_source()?, network,
					config.fallback_fee_rate, config.socks5_proxy.as_deref()).await?);
				backend.require_version().await?;
				backend.update_fee_rates(config.fallback_fee_rate).await?;
				let estimate = w.estimate_board_offchain_fee(Amount::from_sat(amount)).await?;
				let anchor = estimate.fee.max(ark::exit_policy::paperclip_funding().anchor());
				let miner_fee = ark::exit_policy::paperclip_funding().miner_fee();
				let reserve = anchor.checked_add(miner_fee).context("reserve overflow")?.to_sat();
				let net = ark::fees::validate_and_subtract_fee(Amount::from_sat(amount), Amount::from_sat(reserve))?.to_sat();
				let (key, _) = w.derive_store_next_keypair().await?;
				let (address, expiry) = w.board_funding_address(&key).await?;
				let mut source = funding.onchain.write().await;
				source.sync(&backend).await?;
				let mut psbt = source.prepare_tx(&[(address.clone(), Amount::from_sat(amount))], backend.fee_rates().await.regular).await?;
				crate::hardware::prepare_board(&mut psbt)?;
				let fee = psbt.fee()?.to_sat();
				let bytes = psbt.serialize();
				ensure!(bytes.len() <= crate::hardware::MAX_TRANSFER, "Transaction is too large for QR signing");
				source.persist().await?;
				drop(source);
				let result = json!({"psbt": STANDARD.encode(bytes), "address": address.to_string(), "request_id": psbt.unsigned_tx.compute_txid().to_string(),
					"amount_sat": amount, "total_sat": amount.checked_add(fee).context("amount overflow")?,
					"network_fee_sat": fee, "reserve_sat": reserve, "net_sat": net,
					"anchor_sat": anchor.to_sat(), "miner_fee_sat": miner_fee.to_sat()});
				*hardware_board = Some(HardwareBoardRequest { psbt, signed: None, key, expiry, reserve, amount, time: Instant::now(), funding, backend });
				Ok(result)
			},
			"ark_hardware_import" => {
				let pending = hardware_board.as_mut().context("Prepare an Ark boarding request first")?;
				ensure!(pending.time.elapsed() < Duration::from_secs(1800), "Boarding request expired; review a new request");
				let encoded = text(&request, "signed")?;
				ensure!(encoded.len() <= crate::hardware::MAX_TRANSFER * 2, "signed request too large");
				let signed = crate::hardware::finalized_board(&pending.psbt, &STANDARD.decode(encoded)?)?;
				let result = json!({"verified": true, "txid": signed.unsigned_tx.compute_txid().to_string()});
				pending.signed = Some(signed);
				Ok(result)
			},
			"ark_hardware_commit" => {
				let pending = hardware_board.take().context("Prepare and sign an Ark boarding request first")?;
				ensure!(pending.time.elapsed() < Duration::from_secs(1800), "Boarding request expired; review a new request");
				let signed = pending.signed.context("Scan the hardware signature first")?;
				ensure!(text(&request, "txid")? == signed.unsigned_tx.compute_txid().to_string(), "funding transaction changed");

				let current = w.estimate_board_offchain_fee(Amount::from_sat(pending.amount)).await?;
				ensure!(current.fee.max(ark::exit_policy::paperclip_funding().anchor()).checked_add(ark::exit_policy::paperclip_funding().miner_fee()).context("reserve overflow")?.to_sat() == pending.reserve, "Ark boarding fee changed; review a new request");
				let mut source = pending.funding.onchain.write().await;
				source.sync(&pending.backend).await?;
				let unspent: std::collections::HashSet<_> = source.list_unspent().iter().map(|u| u.outpoint).collect();
				ensure!(signed.unsigned_tx.input.iter().all(|i| unspent.contains(&i.previous_output)), "A funding input was spent; review a new request");
				// board_psbt persists the signed recovery path and durable action BEFORE broadcasting.
				// Never send this funding transaction through the ordinary hardware broadcast operation.
				let tx = signed.clone().extract_tx()?;
				let board = w.board_psbt(signed, pending.key, pending.expiry).await?;
				let cached = source.register_tx(&tx).await.is_ok();
				Ok(json!({"state": "pending", "amount_sat": board.amount.to_sat(), "txid": tx.compute_txid().to_string(), "source_cached": cached}))
			},

			"quote_board" => {
				*board_quote = None;
				let amount = request["amount_sat"].as_u64().context("amount required")?;
				ensure!(amount > 0, "amount must be positive");
				w.chain().require_funded_policy().await?;
				w.chain().update_fee_rates(w.config().fallback_fee_rate).await.context("reading chain backend fee rates")?;
				let estimate = w.estimate_board_offchain_fee(Amount::from_sat(amount)).await?;
				let reserve = estimate.fee.max(ark::exit_policy::paperclip_funding().anchor())
					.checked_add(ark::exit_policy::paperclip_funding().miner_fee()).context("reserve overflow")?.to_sat();
				let net = ark::fees::validate_and_subtract_fee(Amount::from_sat(amount), Amount::from_sat(reserve))?.to_sat();
				let (key, _) = w.derive_store_next_keypair().await?;
				let (address, expiry) = w.board_funding_address(&key).await?;
				let psbt = onchain.write().await.prepare_tx(&[(address, Amount::from_sat(amount))], w.chain().fee_rates().await.regular).await?;
				let total = amount.checked_add(psbt.fee()?.to_sat()).context("amount overflow")?;
				*board_quote = Some((amount, total, reserve, psbt, key, expiry, Instant::now()));
				Ok(json!({"total_sat": total, "net_sat": net, "reserve_sat": reserve, "network_fee_sat": total - amount,
					"board_amount_sat": amount, "boarding_fee_sat": estimate.fee.to_sat(),
					"recovery_anchor_sat": estimate.fee.max(ark::exit_policy::paperclip_funding().anchor()).to_sat(),
					"recovery_miner_fee_sat": ark::exit_policy::paperclip_funding().miner_fee().to_sat()}))
			},
			"board" => {
				let (amount, total, reserve, psbt, key, expiry, time) = board_quote.take().context("review a board first")?;
				ensure!(time.elapsed() < Duration::from_secs(60), "board quote expired");
				ensure!(request["amount_sat"].as_u64() == Some(amount) && request["total_sat"].as_u64() == Some(total), "board changed");
				let current = w.estimate_board_offchain_fee(Amount::from_sat(amount)).await?;
				ensure!(current.fee.max(ark::exit_policy::paperclip_funding().anchor()).checked_add(ark::exit_policy::paperclip_funding().miner_fee()).context("reserve overflow")?.to_sat() == reserve, "board fee changed");
				let signed = {
					let mut wallet = onchain.write().await;
					let unspent: std::collections::HashSet<_> = wallet.list_unspent().iter().map(|u| u.outpoint).collect();
					ensure!(psbt.unsigned_tx.input.iter().all(|i| unspent.contains(&i.previous_output)), "inputs changed; review again");
					wallet.finish_psbt(psbt).await?
				};
				let board = w.board_psbt(signed, key, expiry).await?;
				Ok(json!({"state": "pending", "amount_sat": board.amount.to_sat(), "txid": board.funding_tx.compute_txid().to_string()}))
			},
			"offer_create" => {
				let description = text(&request, "description")?;
				ensure!(description.len() <= 256, "description too long");
				let offer = w.create_lightning_offer(description.into(), request["amount_sat"].as_u64()).await?;
				Ok(json!({"offer": offer.offer, "active": offer.active, "amount_sat": offer.amount_sat, "description": offer.description}))
			},
			"offer_status" => Ok(match w.lightning_offer().await? {
				Some(offer) => json!({"offer": offer.offer, "active": offer.active, "amount_sat": offer.amount_sat, "description": offer.description}),
				None => json!({"active": false}),
			}),
			"offer_disable" => { w.disable_lightning_offer().await?; Ok(json!({"active": false})) },
			"receive_status" | "receive_claim" => {
				use bark::actions::lightning::receive::{LightningReceiveState, Progress};
				let hash = text(&request, "payment_hash")?.parse()?;
				let state = if op == "receive_claim" {
					w.try_claim_lightning_receive(hash, false).await?
				} else { w.lightning_receive_state(hash).await? };
				Ok(json!({"state": match state {
					LightningReceiveState::Settled(_) => "settled",
					LightningReceiveState::InProgress(recv) => match recv.progress {
						Progress::AwaitingPayment => "awaiting_payment",
						Progress::HtlcsReady(_) => "ready_to_claim",
						Progress::PreimageRevealed(_) => "claim_pending",
						Progress::Delivering(_) => "delivery_pending",
					},
				}}))
			},
			"receive_pending" => Ok(json!({"receives": w.pending_lightning_receives().await?.iter().map(|r| json!({
				"payment_hash": r.payment_hash.to_string(), "invoice": r.invoice.to_string()
			})).collect::<Vec<_>>()})),
			"receive_lightning" => {
				let amount = request["amount_sat"].as_u64().context("amount required")?;
				ensure!(amount > 0, "amount must be positive");
				let invoice = w.bolt11_invoice(Amount::from_sat(amount), Some("Paperclip wallet".into()), None).await?;
				Ok(json!({"invoice": invoice.to_string(), "payment_hash": invoice.payment_hash().to_string()}))
			},
			"exit_status" => Ok(json!({"pending": w.exit_mgr().has_pending_exits().await,
				"claimable_height": w.exit_mgr().all_claimable_at_height().await,
				"claimable_count": w.exit_mgr().list_claimable().await.len(),
				"exits": w.exit_mgr().get_exit_vtxo_ids().await.iter().map(ToString::to_string).collect::<Vec<_>>()})),
			"exit_start" => {
				ensure!(request["confirmed"] == true, "confirm emergency exit first");
				w.exit_mgr().start_exit_for_entire_wallet().await?;
				Ok(json!({"state": "registered"}))
			},
			"exit_progress" => {
				let c = rusqlite::Connection::open(dir.join("db.sqlite"))?;
				c.execute("CREATE TABLE IF NOT EXISTS paperclip_account_scan (kind TEXT PRIMARY KEY)", [])?;
				let selected = account_setting(dir, None)?;
				let scanned: bool = c.query_row("SELECT EXISTS(SELECT 1 FROM paperclip_account_scan WHERE kind=?1)", [&selected], |r| r.get(0))?;
				if (kind == "hot" && selected == "segwit" && !scanned) || onchain.read().await.derivation_index(bdk_wallet::KeychainKind::External).is_none() {
					onchain.write().await.initial_wallet_scan(chain_wallet.chain(), None).await?;
				} else { chain_wallet.sync_onchain().await.context("synchronizing on-chain backend")?; }
				w.exit_mgr().progress_exits_with_cpfp(w, None).await?;
				Ok(json!({"pending": w.exit_mgr().has_pending_exits().await,
					"claimable_height": w.exit_mgr().all_claimable_at_height().await}))
			},
			"exit_claim" => {
				ensure!(request["confirmed"] == true, "confirm exit claim first");
				let address = text(&request, "destination")?.parse::<bitcoin::Address<_>>()?.require_network(network)?;
				let claimable = w.exit_mgr().list_claimable().await;
				ensure!(!claimable.is_empty(), "no claimable exits");
				let tx = w.exit_mgr().drain_exits(&claimable, w, address, None).await?.extract_tx()?;
				onchain.write().await.register_tx(&tx).await?;
				let submitted = w.chain().broadcast_tx(&tx).await.is_ok();
				Ok(json!({"state": if submitted { "submitted" } else { "pending_broadcast" }, "txid": tx.compute_txid().to_string()}))
			},
			"recover" => {
				let balance = onchain.write().await.initial_wallet_scan(chain_wallet.chain(), None).await?;
				match w.recover_from_seed().await {
					Ok(report) => Ok(json!({"state": if report.is_complete() { "recovered" } else { "partial" }, "onchain_sat": balance.to_sat(), "report": format!("{report:?}")})),
					Err(_) => Ok(json!({"state": "partial", "onchain_sat": balance.to_sat(),
						"report": "On-chain scan completed. Ark server-assisted recovery is unavailable; retry with the Ark server online or restore a full backup."})),
				}
			},
			"address_ark" => Ok(json!({"address": w.new_address().await?.to_string()})),
			"refresh" => {
				w.sync_pending_rounds().await?;
				let scheduled = w.maybe_schedule_maintenance_refresh_delegated().await?.is_some();
				Ok(json!({"scheduled": scheduled}))
			},
			"hardware_prepare" => {
				*hardware_request = None;
				let address = text(&request, "destination")?.parse::<bitcoin::Address<_>>()?.require_network(network)?;
				w.chain().update_fee_rates(w.config().fallback_fee_rate).await?;
				let mut chain = onchain.write().await;
				chain.sync(w.chain()).await?;
				let (mut psbt, amount) = prepare_payment(&mut chain, address, &request, w.chain().fee_rates().await.regular).await?;
				crate::hardware::prepare(&mut psbt)?;
				let fee = psbt.fee()?.to_sat();
				let bytes = psbt.serialize();
				ensure!(bytes.len() <= crate::hardware::MAX_TRANSFER, "Transaction is too large for QR signing; use fewer inputs");
				chain.persist().await?;
				let encoded = STANDARD.encode(bytes);
				*hardware_request = Some(HardwareRequest { psbt, time: Instant::now(), signed: None });
				Ok(json!({"psbt": encoded, "amount_sat": amount, "fee_sat": fee, "total_sat": amount.checked_add(fee).context("amount overflow")?}))
			},
			"hardware_import" => {
				let pending = hardware_request.as_mut().context("Create a signing request in this wallet first")?;
				ensure!(pending.time.elapsed() < Duration::from_secs(1800), "Signing request expired; create a new request");
				let encoded = text(&request, "signed")?;
				ensure!(encoded.len() <= crate::hardware::MAX_TRANSFER * 2, "signed request too large");
				let tx = crate::hardware::signed_transaction(&pending.psbt, &STANDARD.decode(encoded)?)?;
				let result = json!({"txid": tx.compute_txid().to_string(), "verified": true, "fee_sat": pending.psbt.fee()?.to_sat()});
				pending.signed = Some(tx);
				Ok(result)
			},
			"hardware_broadcast" => {
				let pending = hardware_request.as_ref().context("Create and sign a request first")?;
				ensure!(pending.time.elapsed() < Duration::from_secs(1800), "Signing request expired; create a new request");
				let tx = pending.signed.as_ref().context("Scan and verify the hardware signature first")?.clone();
				ensure!(text(&request, "txid")? == tx.compute_txid().to_string(), "transaction changed");
				let mut chain = onchain.write().await;
				chain.sync(w.chain()).await?;
				let unspent: std::collections::HashSet<_> = chain.list_unspent().iter().map(|u| u.outpoint).collect();
				ensure!(tx.input.iter().all(|input| unspent.contains(&input.previous_output)), "An input is no longer unspent; synchronize and review your wallet");
				// Persist before relay. An uncertain response never authorizes a new payment.
				chain.register_tx(&tx).await?;
				*hardware_request = None;
				let broadcast = w.chain().broadcast_tx(&tx).await.is_ok();
				Ok(json!({"state": if broadcast {"submitted"} else {"pending_broadcast"}, "txid": tx.compute_txid().to_string()}))
			},
			"replacement_prepare" => {
				*replacement_quote = None;
				ensure!(kind == "hot", "Fee replacement requires a hot wallet; QR signing is not enabled for this action");
				let mut chain = onchain.write().await;
				chain.sync(w.chain()).await?;
				let prepared = chain.prepare_replacement(text(&request, "txid")?.parse()?, request["new_fee_sat"].as_u64().context("Enter the new total fee in sats")?).await?;
				let review = serde_json::to_value(&prepared.review)?;
				*replacement_quote = Some(prepared);
				Ok(review)
			},
			"replacement_commit" => {
				let prepared = replacement_quote.take().context("Review a fee replacement first")?;
				let original_id = prepared.review.original_txid.to_string();
				let replacement_id = prepared.review.replacement_txid.to_string();
				let fee = prepared.review.new_fee_sat;
				let mut chain = onchain.write().await;
				chain.sync(w.chain()).await?;
				let tx = chain.commit_replacement_tracked(prepared, text(&request, "replacement_txid")?.parse()?, request["new_fee_sat"].as_u64().context("Missing reviewed fee")?,
					|| payment_attempt::replacement(dir, &payment_owner, &original_id, &replacement_id, fee)).await?;
				let broadcast = w.chain().broadcast_tx(&tx).await.is_ok();
				Ok(json!({"state": if broadcast {"submitted"} else {"pending_broadcast"}, "txid": tx.compute_txid()}))
			},
			"quote_onchain" => {
				*onchain_quote = None;
				let destination = text(&request, "destination")?;
				let address = destination.parse::<bitcoin::Address<_>>()?.require_network(network)?;
				w.chain().update_fee_rates(w.config().fallback_fee_rate).await.context("reading chain backend fee rates")?;
				let rate = w.chain().fee_rates().await.regular;
				let mut chain = onchain.write().await;
				chain.sync(w.chain()).await?;
				let (psbt, amount) = prepare_payment(&mut chain, address, &request, rate).await?;
				let fee = psbt.fee()?.to_sat();
				*onchain_quote = Some((destination.into(), amount, psbt, Instant::now()));
				Ok(json!({"amount_sat": amount, "fee_sat": fee, "total_sat": amount.checked_add(fee).context("amount overflow")?}))
			},
			"send_onchain" => {
				let (destination, amount, psbt, _) = onchain_quote.take().context("review a new on-chain quote")?;
				let mut onchain = onchain.write().await;
				let unspent: std::collections::HashSet<_> = onchain.list_unspent().iter().map(|u| u.outpoint).collect();
				if !psbt.unsigned_tx.input.iter().all(|input| unspent.contains(&input.previous_output)) {
					return Ok(json!({"state":"not_sent", "reason":"Inputs changed; review a new quote"}));
				}
				let address = destination.parse::<bitcoin::Address<_>>()?.require_network(network)?;
				let mut attempt = Attempt::new("onchain", destination, amount, request["total_sat"].as_u64().context("Missing reviewed total")?);
				attempt.txid = Some(psbt.unsigned_tx.compute_txid().to_string());
				payment_attempt::begin(dir, &payment_owner, &attempt)?;
				let tx = onchain.finish_reviewed_send(psbt, &[(address, Amount::from_sat(amount))]).await?;
				let txid = tx.compute_txid();
				let broadcast = w.chain().broadcast_tx(&tx).await.is_ok();
				Ok(serde_json::to_value(payment_attempt::update(dir, &payment_owner, &attempt.attempt_id,
					&json!({"state": if broadcast {"submitted"} else {"pending_broadcast"}, "txid": txid.to_string()}))?)?)
			},
			"inspect_payment" => {
				let payment = w.parse_payment_request(text(&request, "destination")?).await?;
				ensure!(payment.default_option().is_some(), "invalid payment destination");
				Ok(json!({"amount_sat": payment.amount.map(|a| a.to_sat()), "can_send_max": payment.amount.is_none() && payment.default_option().is_some_and(|o| matches!(o.method, bark::movement::PaymentMethod::Ark(_) | bark::movement::PaymentMethod::Bitcoin(_)))}))
			},
			"quote" => {
				*quote = None;
				let destination = text(&request, "destination")?;
				let payment = w.parse_payment_request(destination).await?;
				let option = payment.default_option().context("invalid payment destination")?;
				let maximum = request["send_max"] == true;
				let estimate = if maximum {
					ensure!(payment.amount.is_none(), "This payment requests a fixed amount; Send Max is unavailable");
					w.estimate_max_address_payment(&option.method).await?
				} else {
					let amount = request["amount_sat"].as_u64().map(Amount::from_sat).or(payment.amount).context("amount required")?;
					ensure!(amount > Amount::ZERO, "amount must be positive");
					if let Some(fixed) = payment.amount { ensure!(fixed == amount, "invoice amount mismatch"); }
					match w.estimate_payment_fee(option, amount).await {
						Ok(estimate) => estimate,
						Err(error) => {
							if let Some(issue) = error.downcast_ref::<bark::ArkoorAmountError>() {
								return Ok(arkoor_review_issue(issue, payment.amount.is_some()));
							}
							return Err(error);
						}
					}
				};
				let whole_offboard = maximum && option.method.is_bitcoin();
				*quote = Some((destination.into(), estimate.net_amount.to_sat(), estimate.gross_amount.to_sat(), Instant::now(),
					whole_offboard.then(|| estimate.vtxos_spent.clone())));
				Ok(json!({"amount_sat": estimate.net_amount.to_sat(), "total_sat": estimate.gross_amount.to_sat(), "fee_sat": estimate.fee.to_sat()}))
			},
			"send" => {
				let (destination, amount, total, _, offboard_inputs) = quote.take().context("review a new quote before sending")?;
				// Nothing has been submitted during this preflight. Return a distinct
				// outcome so the UI can safely allow a new review after rejection.
				let preflight = async {
					let payment = w.parse_payment_request(&destination).await?;
					let option = payment.default_option().context("invalid destination")?;
					let estimate = if let Some(ref ids) = offboard_inputs {
						let estimate = w.estimate_max_address_payment(&option.method).await?;
						ensure!(&estimate.vtxos_spent == ids && estimate.net_amount.to_sat() == amount,
							"inputs or withdrawal fee changed; review a new quote");
						estimate
					} else { w.estimate_payment_fee(option, Amount::from_sat(amount)).await? };
					ensure!(estimate.gross_amount.to_sat() == total, "cost changed; review a new quote");
					Ok::<_, anyhow::Error>(option.method.clone())
				}.await;
				let method = match preflight {
					Ok(method) => method,
					Err(error) => return Ok(json!({"state": "not_sent", "reason": format!("{error:#}")})),
				};
				let mut attempt = Attempt::new("ark", destination, amount, total);
				if let bark::movement::PaymentMethod::Invoice(invoice) = &method { attempt.payment_hash = Some(invoice.payment_hash().to_string()); }
				payment_attempt::begin(dir, &payment_owner, &attempt)?;
				let result = if let bark::movement::PaymentMethod::Bitcoin(address) = &method {
					let mut authorized = false;
					let outcome = async {
						let address = address.clone().require_network(network)?;
						let review = payment_attempt::offboard_observer(dir, &payment_owner, &attempt.attempt_id, &address);
						let observer = |action: &bark::actions::offboard::Offboard| {
							review(action)?;
							authorized = true;
							Ok(())
						};
						if let Some(ids) = offboard_inputs {
							w.offboard_vtxos_tracked(ids, address, observer).await
						} else { w.send_onchain_tracked(address, Amount::from_sat(amount), observer).await }
					}.await;
					// Only the completed call can prove it never passed the observer.
					// An interrupted call leaves its durable attempt unresolved.
					return payment_attempt::finish_offboard(dir, &payment_owner, &attempt.attempt_id, authorized, outcome);
				} else if let bark::movement::PaymentMethod::Ark(address) = &method {
					let mut authorized = false;
					let review = payment_attempt::ark_observer(dir, &payment_owner, &attempt.attempt_id);
					let outcome = w.send_arkoor_payment_tracked(address, Amount::from_sat(amount), Some(Amount::from_sat(total)), |id| {
						review(id)?;
						authorized = true;
						Ok(())
					}).await;
					match outcome {
						Ok(id) => {
							ensure!(authorized, "Ark payment completed without its submission observer");
							PaymentInitOutput::Ark(id)
						},
						// A completed error before this fresh action was authorized is
						// different from interruption or an error after submission.
						Err(error) => return payment_attempt::reject_direct_ark(dir, &payment_owner, &attempt.attempt_id, authorized, error),
					}
				} else {
					let opts = LightningSendOptions::default().max_total(
						(!method.is_bitcoin()).then(|| Amount::from_sat(total)),
					).before_submit(payment_attempt::lightning_observer(dir, &payment_owner, &attempt.attempt_id))
						.on_fresh_rejection(payment_attempt::lightning_rejection_observer(dir, &payment_owner, &attempt.attempt_id));
					match w.send_payment_with(&method, Some(Amount::from_sat(amount)), None::<&str>, opts).await {
						Ok(result) => result,
						Err(error) => {
							let saved = payment_attempt::load(dir, &payment_owner)?.context("Saved payment is missing")?;
							if saved.attempt_id == attempt.attempt_id && saved.state == "not_sent" {
								let mut result = serde_json::to_value(saved)?;
								result["reason"] = "Lightning payment was not submitted. Review the amount, fees and connection before trying again.".into();
								return Ok(result);
							}
							return Err(error);
						},
					}
				};
				let mut result = match result {
					PaymentInitOutput::Ark(movement_id) => {
						let saved = payment_attempt::load(dir, &payment_owner)?.context("Saved payment is missing")?;
						ensure!(saved.attempt_id == attempt.attempt_id, "Saved payment changed; check the current attempt");
						let action = saved.ark_action_id.as_deref().context("Saved Ark action is missing")?;
						let movement = w.movement_for_action(action).await?.context("Ark movement is not available yet")?;
						ensure!(movement.id == movement_id, "Ark movement changed; check the saved payment");
						payment_attempt::ark_result(&saved, Some(&movement))?
					},
					PaymentInitOutput::Lightning(invoice) => json!({"state": "pending", "invoice": invoice.to_string(), "payment_hash": invoice.payment_hash().to_string()}),
					PaymentInitOutput::Onchain(txid) => json!({"state": "submitted", "txid": txid.to_string()}),
				};
				let saved = serde_json::to_value(payment_attempt::update(dir, &payment_owner, &attempt.attempt_id, &result)?)?;
				// Preserve existing invoice/movement fields for callers; the journal
				// adds recovery identity without changing the successful-send contract.
				result.as_object_mut().context("Invalid payment result")?.extend(
					saved.as_object().context("Invalid saved payment")?.clone());
				Ok(result)
			},
			_ => bail!("unknown operation"),
		}
	})
}
