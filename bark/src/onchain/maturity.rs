//! XBT mainnet coinbase maturity. See Bitcoin Knots v29.5.1, kernel/chainparams.cpp
//! and consensus/tx_verify.cpp. BDK already handles the ordinary 100-block wait.
use bdk_wallet::{LocalOutput, chain::ChainPosition};
use bitcoin::{BlockHash, Network, constants::COINBASE_MATURITY};
use crate::chain::{ChainSource, ChainSourceClient};
use super::OnchainWallet;

const HISTORICAL_START: u32 = 973_440;
const HISTORICAL_RELEASE: u32 = 979_920;
const ROLLING_START: u32 = 979_919;
const ROLLING_DEPTH: u32 = 180 * 144;
const RDTS_EXPIRY: u64 = 1_819_756_800;

use super::Maturity;

fn maturity(network: Network, mined: u32, tip: u32, after_expiry: bool) -> Maturity {
	let normal = mined.saturating_add(COINBASE_MATURITY);
	let spend_height = match (network, mined) {
		(Network::Bitcoin, ROLLING_START..) if !after_expiry => mined.saturating_add(ROLLING_DEPTH),
		(Network::Bitcoin, HISTORICAL_START..ROLLING_START) => normal.max(HISTORICAL_RELEASE),
		_ => normal,
	};
	Maturity {
		extended: spend_height > normal,
		spend_height,
		blocks_remaining: spend_height.saturating_sub(tip.saturating_add(1)),
	}
}

// Expiry depends on the mining block's parent MTP, never the wall clock or today's
// tip. Follow links back from the exact anchor. A failed lookup keeps the long wait.
async fn after_expiry(chain: &ChainSource, mut height: u32, mut hash: BlockHash) -> anyhow::Result<bool> {
	let mut times = [0; 11];
	for distance in 0..=11 {
		let header = match chain.inner() {
			#[cfg(feature = "electrum")]
			ChainSourceClient::Electrum(client) => {
				use bdk_electrum::electrum_client::ElectrumApi;
				client.run(move |c| Ok(c.inner.block_header(height as usize)?)).await?
			},
			#[cfg(feature = "bitcoind-rpc")]
			ChainSourceClient::Bitcoind { rpc, .. } => {
				use bitcoind_async_client::traits::Reader;
				rpc.get_block_header(&hash).await?
			},
			ChainSourceClient::Esplora(client) => client.get_header_by_hash(&hash).await?,
		};
		anyhow::ensure!(header.block_hash() == hash, "Maturity header mismatch");
		if distance > 0 { times[distance - 1] = u64::from(header.time); }
		hash = header.prev_blockhash;
		height -= 1;
	}
	times.sort_unstable();
	Ok(times[5] >= RDTS_EXPIRY)
}

impl OnchainWallet {
	pub(super) fn immature_outpoints(&self) -> Vec<bitcoin::OutPoint> {
		self.inner.list_unspent().filter(|coin| self.immature(coin).is_some())
			.map(|coin| coin.outpoint).collect()
	}

	/// Recheck the selected inputs at the current tip before signing or relaying.
	pub fn mature_unspent_outpoints(&self) -> std::collections::HashSet<bitcoin::OutPoint> {
		self.inner.list_unspent().filter(|coin| self.immature(coin).is_none())
			.map(|coin| coin.outpoint).collect()
	}

	pub fn coinbase_maturity(&self, output: &LocalOutput) -> Option<Maturity> {
		let ChainPosition::Confirmed { anchor, .. } = &output.chain_position else { return None };
		if !self.inner.tx_graph().get_tx(output.outpoint.txid)?.is_coinbase() { return None; }
		Some(maturity(self.network(), anchor.block_id.height, self.latest_checkpoint().height(),
			self.reward_expiry.get(&anchor.block_id.hash) == Some(&true)))
	}

	pub fn immature(&self, output: &LocalOutput) -> Option<Maturity> {
		self.coinbase_maturity(output).filter(|m| m.blocks_remaining > 0)
	}

	pub(super) async fn refresh_reward_expiry(&mut self, chain: &ChainSource) {
		if self.network() != Network::Bitcoin { return; }
		for output in self.list_unspent() {
			let ChainPosition::Confirmed { anchor, .. } = &output.chain_position else { continue };
			let id = anchor.block_id;
			// A valid block's time is strictly above parent MTP. No header queries
			// are necessary for pre-expiry timestamps or ordinary transactions.
			if anchor.confirmation_time <= RDTS_EXPIRY || id.height < ROLLING_START ||
				self.reward_expiry.contains_key(&id.hash) ||
				!self.immature(&output).is_some_and(|m| m.extended) { continue; }
			match after_expiry(chain, id.height, id.hash).await {
				Ok(expired) => { self.reward_expiry.insert(id.hash, expired); },
				Err(_) => {
					log::warn!("Unable to verify coinbase maturity expiry; retaining extended wait");
					break;
				},
			}
		}
	}
}

#[test]
fn xbt_coinbase_maturity_boundaries() {
	use Network::*;
	let wait = |height, tip| maturity(Bitcoin, height, tip, false).blocks_remaining;
	assert_eq!(wait(973_439, 973_538), 0);
	assert_eq!(wait(973_440, 973_539), 6_380);
	assert_eq!(wait(979_818, 979_918), 1);
	assert_eq!(wait(979_818, 979_919), 0);
	assert_eq!(wait(979_918, 979_919), 98);
	assert_eq!(wait(979_919, 980_018), 25_820);
	assert_eq!(wait(979_919, 1_005_837), 1);
	assert_eq!(wait(979_919, 1_005_838), 0);
	assert_eq!(wait(980_000, 1_005_838), 81);
	assert!(!maturity(Bitcoin, 1_100_000, 1_100_099, true).extended);
	assert_eq!(maturity(Regtest, 980_000, 980_099, false).blocks_remaining, 0);
}

#[cfg(all(test, feature = "sqlite"))]
#[tokio::test]
async fn extended_maturity_balance_and_send_max() {
	use std::sync::Arc;
	use bdk_wallet::{chain::{BlockId, ConfirmationBlockTime}, test_utils::*};
	use bitcoin::{Amount, FeeRate, Transaction, TxIn, TxOut, hashes::Hash};
	use crate::{onchain::OnchainWalletTrait, persist::sqlite::SqliteClient};

	let directory = tempfile::tempdir().unwrap();
	let db = Arc::new(SqliteClient::open(directory.path().join("wallet.sqlite")).unwrap());
	let mut wallet = OnchainWallet::load_coinjoin(Network::Bitcoin, [42;64], db).await.unwrap();
	let block = |height| BlockId { height, hash: BlockHash::hash(&height.to_le_bytes()) };
	let mined = block(980_000);
	insert_checkpoint(&mut wallet.inner, mined);
	let script_pubkey = wallet.address().await.unwrap().script_pubkey();
	let value = Amount::from_sat(900_000);
	let tx = Transaction { version: bitcoin::transaction::Version::TWO, lock_time: bitcoin::absolute::LockTime::ZERO,
		input: vec![TxIn::default()], output: vec![TxOut { value, script_pubkey }] };
	assert!(tx.is_coinbase());
	let id = tx.compute_txid();
	let mut update = bdk_wallet::Update::default();
	update.tx_update.txs.push(Arc::new(tx));
	update.tx_update.anchors.insert((ConfirmationBlockTime { block_id: mined, confirmation_time: 1_790_000_000 }, id));
	wallet.inner.apply_update(update).unwrap();
	let regular = Amount::from_sat(100_000);
	receive_output_in_latest_block(&mut wallet.inner, regular);
	for height in [980_001, 980_099, 1_005_918] {
		insert_checkpoint(&mut wallet.inner, block(height));
		let balance = wallet.balance();
		assert_eq!(balance.confirmed, regular);
		assert_eq!(balance.immature, value);
		assert_eq!(balance.total(), regular + value);
		assert_eq!(wallet.mature_unspent_outpoints().len(), 1);
		let history = wallet.list_transaction_infos().unwrap();
		let reward = history.iter().find(|tx| tx.txid == id).unwrap();
		assert!(reward.immature.unwrap().extended);
		assert!(!reward.is_cpfp);
		let destination = wallet.address().await.unwrap();
		let rate = FeeRate::from_sat_per_vb(2).unwrap();
		assert!(wallet.prepare_tx(&[(destination.clone(), value)], rate).await.is_err());
		let psbt = wallet.prepare_drain_tx(destination, rate).await.unwrap();
		assert_eq!(psbt.unsigned_tx.input.len(), 1);
		assert_ne!(psbt.unsigned_tx.input[0].previous_output.txid, id);
	}
	insert_checkpoint(&mut wallet.inner, block(1_005_919));
	assert_eq!(wallet.mature_unspent_outpoints().len(), 2);
	assert_eq!(wallet.balance().immature, Amount::ZERO);
	assert_eq!(wallet.balance().confirmed, regular + value);
}
