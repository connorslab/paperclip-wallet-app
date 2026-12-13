//! Fully offline. Mainnet chain rules applied to synthetic blocks in a temporary wallet.
#![cfg(feature = "web-ui")]

use std::sync::Arc;
use bark::onchain::{OnchainWallet, OnchainWalletTrait, bdk_wallet::{
	Update, chain::{BlockId, ConfirmationBlockTime},
}};
use bark::persist::sqlite::SqliteClient;
use bark_json::cli::onchain::OnchainBalance;
use bitcoin::{Amount, BlockHash, FeeRate, Network, Transaction, TxIn, TxOut, hashes::Hash};

#[tokio::test]
async fn staggered_rewards_leave_the_locked_balance_individually() -> anyhow::Result<()> {
	let network = Network::Bitcoin;
	for taproot in [false, true] {
		if taproot && !bitcoin_ext::paperclip_network::enabled(network) { continue; }
		let directory = tempfile::tempdir()?;
		let db = Arc::new(SqliteClient::open(directory.path().join("wallet.sqlite"))?);
		let mut wallet = if taproot {
			OnchainWallet::load_or_create(network, [42; 64], db).await?
		} else {
			OnchainWallet::load_segwit_account(network, [42; 64], db, 0).await?
		};
		let block = |height| BlockId { height, hash: BlockHash::hash(&height.to_le_bytes()) };
		let mut rewards = Vec::new();
		for (height, sats) in [(980_000, 100_000), (980_100, 200_000)] {
			let mined = block(height);
			let checkpoint = wallet.latest_checkpoint().insert(mined);
			let output = TxOut {
				value: Amount::from_sat(sats),
				script_pubkey: wallet.address().await?.script_pubkey(),
			};
			let tx = Transaction {
				version: bitcoin::transaction::Version::TWO, lock_time: bitcoin::absolute::LockTime::ZERO,
				input: vec![TxIn::default()], output: vec![output],
			};
			assert!(tx.is_coinbase());
			let id = tx.compute_txid();
			rewards.push(bitcoin::OutPoint::new(id, 0));
			let mut update = Update { chain: Some(checkpoint), ..Default::default() };
			update.tx_update.txs.push(Arc::new(tx));
			update.tx_update.anchors.insert((ConfirmationBlockTime {
				block_id: mined, confirmation_time: 1_790_000_000,
			}, id));
			wallet.apply_update(update)?;
		}
		for (tip, locked, waits, spendable) in [
			(1_005_918, 300_000, Some((1, 101)), 0),
			(1_005_919, 200_000, Some((100, 100)), 1),
			(1_006_018, 200_000, Some((1, 1)), 1),
			(1_006_019, 0, None, 2),
		] {
			let checkpoint = wallet.latest_checkpoint().insert(block(tip));
			wallet.apply_update(Update { chain: Some(checkpoint), ..Default::default() })?;
			let balance = OnchainBalance::from_wallet(&wallet);
			assert_eq!(balance.immature.to_sat(), locked);
			assert_eq!(balance.confirmed.to_sat(), 300_000 - locked);
			assert_eq!(balance.reward_wait.map(|w| {
				assert_eq!(w.extended_sat, locked);
				(w.first_blocks, w.last_blocks)
			}), waits);
			let eligible = wallet.mature_unspent_outpoints();
			assert_eq!(eligible, rewards[..spendable].iter().copied().collect());
			let destination = wallet.address().await?;
			let max = wallet.prepare_drain_tx(destination, FeeRate::from_sat_per_vb(2).unwrap()).await;
			if spendable == 0 {
				assert!(max.is_err());
			} else {
				let inputs = max?.unsigned_tx.input;
				assert_eq!(inputs.len(), spendable);
				assert!(inputs.iter().all(|i| eligible.contains(&i.previous_output)));
			}
		}
	}
	Ok(())
}
