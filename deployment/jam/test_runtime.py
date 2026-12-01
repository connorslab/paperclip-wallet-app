"""Real pinned Jam signer and HTTP routes, with an unfunded synthetic chain.

Run in the pinned dependency environment after applying install.py. No node,
production credentials or externally funded wallet is accessed by these tests.
"""
import asyncio
from dataclasses import replace
from datetime import datetime, timezone
from pathlib import Path
import shutil
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import AsyncMock, Mock, patch

from fastapi.testclient import TestClient
from loguru import logger
from mnemonic import Mnemonic
from jmcore.bitcoin import get_txid, parse_transaction
from jmcore.timenumber import timestamp_to_timenumber
from jmwallet.backends.base import Transaction, UTXO
from jmwallet.wallet.address import pubkey_to_p2wpkh_script, script_to_p2wsh_scriptpubkey
from jmwallet.wallet.bond_registry import BondRegistry, create_bond_info, load_registry, save_registry
from jmwallet.wallet.models import UTXOInfo
from jmwallet.wallet.service import WalletService
from jmwalletd.app import create_app
from jmwalletd.deps import get_daemon_state
from jmwalletd.cli import _generate_self_signed_cert
from jmwalletd.wallet_ops import _save_wallet_file

from paperclip_jam.adapter import JamAdapter


class RuntimeTest(unittest.TestCase):
    def setUp(self):
        logger.remove()  # Synthetic keys and token material must not reach test logs.
        self.temp = tempfile.TemporaryDirectory()
        self.directory = Path(self.temp.name).resolve()
        self.backend = AsyncMock()
        self.backend.get_block_height.return_value = 200
        self.backend.get_median_time_past.return_value = 1_800_000_000
        self.backend.broadcast_transaction.side_effect = lambda raw: get_txid(raw)
        self.wallet = WalletService(Mnemonic('english').to_mnemonic(bytes(32)),
            self.backend, network='regtest', data_dir=self.directory, scan_range=10)
        self.wallet.sync_with_registered_bonds = AsyncMock()
        self.wallet.utxo_cache = {jar: [] for jar in range(5)}
        address = self.wallet.get_receive_address(0, 0)
        key = self.wallet.get_key_for_address(address)
        self.coin = UTXOInfo(txid='1' * 64, vout=0, value=100_000,
            address=address, confirmations=10,
            scriptpubkey=pubkey_to_p2wpkh_script(key.get_public_key_bytes().hex()).hex(),
            path="m/84'/1'/0'/0/0", mixdepth=0)
        self.wallet.utxo_cache[0] = [self.coin]
        self.backend.get_utxo.return_value = self.coin
        self.app = create_app(data_dir=self.directory)
        self.assertTrue(hasattr(self.app.state, 'paperclip_payments'), 'Patch the pinned runtime before testing')
        self.state = get_daemon_state()
        self.state.wallet_service = self.wallet
        self.state.wallet_name = 'fixture.jmdat'
        self.token = self.state.token_authority.issue(self.state.wallet_name).token
        self.client = TestClient(self.app, raise_server_exceptions=True)
        self.client.headers['Authorization'] = 'Bearer ' + self.token
        self.backend_patch = patch('paperclip_jam.adapter.get_backend', AsyncMock(return_value=self.backend))
        self.backend_patch.start()
        self.base = '/api/v1/wallet/fixture.jmdat/paperclip/payments'
        self.body = {'id': 'a' * 64, 'purpose': 'send', 'jar': 0,
            'destination': self.wallet.get_receive_address(1, 0),
            'amount_sat': 20_000, 'send_max': False, 'fee_rate_millisat_vb': 1000,
            'max_fee_sat': 1000, 'max_total_sat': 21_000, 'rbf': False,
            'input_utxos': [self.coin.outpoint]}

    def test_coinjoin_capability_and_request_constraints(self):
        features = self.client.get('/api/v1/paperclip/capabilities').json()
        self.assertEqual(features['version'],2)
        self.assertTrue(features['coinjoin_payments'])
        # Invalid choices fail before the network-facing negotiation can start.
        with patch('paperclip_jam.adapter.coinjoin.prepare', AsyncMock()) as prepare:
            for extra in ({'rbf':True}, {'input_utxos':[self.coin.outpoint]}, {'amount_sat':0,'send_max':True}):
                body={**self.body,'coinjoin':True,'input_utxos':None,**extra}
                response=self.client.post(self.base,json=body)
                self.assertEqual(response.status_code,422)
            prepare.assert_not_awaited()
        self.backend.broadcast_transaction.assert_not_awaited()

    def tearDown(self):
        self.backend_patch.stop()
        self.client.close()
        self.app.state.paperclip_payments.journal.close()
        self.temp.cleanup()

    def prepare(self):
        response = self.client.post(self.base, json=self.body)
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def test_market_comparison_is_read_only_and_available_during_review(self):
        self.prepare()
        result = {'amount_sat':100000, 'fetched_at':2000000000, 'book_updated_at':None,
                  'status':'unavailable', 'maker_count':0, 'median_fee_sat':None}
        with patch('paperclip_jam.api.snapshot', AsyncMock(return_value=result)) as market:
            self.assertEqual(self.client.get('/api/v1/paperclip/market/100000').json(), result)
            self.assertEqual(self.client.get('/api/v1/paperclip/market/1').status_code, 422)
            market.assert_awaited_once()
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_maker_capacity_uses_one_eligible_jar_and_change_after_pairing(self):
        path = self.base.replace('/payments', '/maker-capacity')
        body = {'txfee': '0', 'ordertype': 'sw0absoffer', 'cjfee_a': '0',
                'cjfee_r': '0', 'minsize': '100000'}
        self.backend.get_rescan_status.return_value = None
        # More than the minimum in jar zero, but its independent deposits
        # cannot be merged. Jar three holds the largest eligible pool.
        self.wallet.utxo_cache[0].append(replace(self.coin, vout=1, value=99_000))
        self.wallet.utxo_cache[3] = [replace(self.coin, vout=i, mixdepth=3, **terms)
            for i, terms in enumerate([
                {'value': 80_000}, {'value': 47_301}, {'value': 800_000, 'frozen': True},
                {'value': 900_000, 'confirmations': 0}, {'value': 500_000, 'locktime': 1_900_000_000},
                {'value': 700_000}], start=2)]
        reserved = self.wallet.utxo_cache[3][-1]
        self.assertTrue(self.wallet.reserve_coinjoin_inputs({(reserved.txid, reserved.vout)}))
        self.prepare()
        pairing = self.base.replace('/payments', '/pairing-session')
        for scope in ('jars_manage_v1', 'jars_pay_v1'):
            self.client.headers['Authorization'] = 'Bearer ' + self.token
            token = self.client.post(pairing, json={'scope': scope}).json()['token']
            self.client.headers['Authorization'] = 'Bearer ' + token
            result = self.client.post(path, json=body)
            self.assertEqual(result.status_code, 200)
            self.assertEqual(result.json(), {'wallet': 'fixture.jmdat', 'minimum_sat': 100_000,
                'eligible_balance_sat': 127_301, 'max_fillable_sat': 100_000,
                'guaranteed_max_sat': 90_000, 'change_reserve_sat': 27_301, 'status': 'insufficient'})
            self.assertEqual(self.client.post(path.replace('fixture.jmdat', 'other.jmdat'), json=body).status_code, 401)
        # Strict inequalities at both boundaries. No additional deposit is needed
        # to see the effect of reviewing a lower proposed minimum.
        for minimum, expected in ((99_999, 'variable'), (90_000, 'variable'), (89_999, 'ready')):
            self.assertEqual(self.client.post(path, json={**body, 'minsize': str(minimum)}).json()['status'], expected)
        self.assertFalse(self.state.maker_running)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_maker_capacity_requires_live_authorization_and_complete_sync(self):
        path = self.base.replace('/payments', '/maker-capacity')
        body = {'txfee': '0', 'ordertype': 'sw0reloffer', 'cjfee_a': '0',
                'cjfee_r': '0.00002', 'minsize': '27300'}
        self.backend.get_rescan_status.return_value = None
        for bad in ({'minsize': '27299'}, {'cjfee_r': '0'}, {'cjfee_r': '1'},
                    {'minsize': '2100000000000001'}, {'cjfee_a': '100'}, {'txfee': '1'}):
            self.assertEqual(self.client.post(path, json={**body, **bad}).status_code, 422)
        self.client.headers.pop('Authorization')
        self.assertEqual(self.client.post(path, json=body).status_code, 401)
        self.client.headers['Authorization'] = 'Bearer ' + self.token
        with patch.object(self.state, 'live_rescan_status', AsyncMock(return_value=(True, 0.2))):
            self.assertEqual(self.client.post(path, json=body).status_code, 503)
        self.wallet.sync_with_registered_bonds.assert_not_awaited()
        self.wallet.sync_with_registered_bonds.side_effect = RuntimeError('private-fixture-detail')
        failure = self.client.post(path, json=body)
        self.assertEqual(failure.status_code, 503)
        self.assertNotIn('private-fixture-detail', failure.text)
        self.assertNotIn('eligible_balance_sat', failure.json())
        self.wallet.sync_with_registered_bonds.side_effect = self.state._invalidate_ws_clients
        changed = self.client.post(path, json=body)
        self.assertEqual(changed.status_code, 409)
        self.assertNotIn('eligible_balance_sat', changed.json())
        self.assertFalse(self.state.maker_running)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_maker_capacity_encloses_actual_randomized_offer_terms(self):
        from jmcore.settings import get_settings
        from maker.config import OfferConfig
        from maker.offers import OfferManager
        from paperclip_jam.maker_capacity import MakerTerms, maker_capacity

        current = JamAdapter(self.state, self.token, self.state.wallet_name)
        settings = get_settings().maker.model_copy(update={'cjfee_factor': 0.5, 'size_factor': 0.1})
        manager = OfferManager(self.wallet, settings, 'fixture')
        for kind, absolute, relative in (('sw0absoffer', 100, '0'), ('sw0reloffer', 0, '0.00005')):
            terms = MakerTerms(txfee='0', ordertype=kind, minsize='27300',
                               cjfee_a=str(absolute), cjfee_r=relative)
            cfg = OfferConfig(offer_type=kind, min_size=27300, cj_fee_absolute=absolute,
                              cj_fee_relative=relative, tx_fee_contribution=0,
                              cjfee_factor=settings.cjfee_factor, size_factor=settings.size_factor)
            with patch('paperclip_jam.maker_capacity.get_settings', return_value=SimpleNamespace(maker=settings)):
                check = asyncio.run(maker_capacity(current, terms))
            for endpoint, expected in ((0.0, 'guaranteed_max_sat'), (1.0, 'max_fillable_sat')):
                # Uniform bounds drive the real maker through both extremes.
                with patch('maker.offers.secure_random.uniform', side_effect=lambda lo, hi: lo if endpoint == 0 else hi), \
                        patch('maker.offers.secure_random.random', return_value=endpoint):
                    fee, txfee, numeric = manager._randomize_offer_fees(cfg)
                    actual = manager._create_single_offer(0, cfg, check['eligible_balance_sat'], 0, fee, txfee, numeric)
                self.assertIsNotNone(actual)
                self.assertEqual(actual.maxsize, check[expected])
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_pairing_identity_is_authenticated_and_survives_pending_review(self):
        target = self.base.replace('/payments', '/identity')
        expected = {'wallet': 'fixture.jmdat', 'identity': JamAdapter(self.state, self.token, 'fixture.jmdat').identity}
        self.assertEqual(self.client.get(target).json(), expected)
        self.prepare()
        self.assertEqual(self.client.get(target).json(), expected)
        self.assertNotEqual(self.client.get(target.replace('fixture.jmdat', 'other.jmdat')).status_code, 200)
        self.client.headers['Authorization'] = 'Bearer invalid-fixture'
        self.assertEqual(self.client.get(target).status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_first_run_creation_password_backup_and_existing_file_preservation(self):
        # Real encryption/file creation and password checks, synthetic chain only.
        # Never use response.text in assertions: lifecycle replies contain secrets.
        logger.remove()
        self.state.wallet_service = None
        self.state.wallet_name = None
        self.client.headers.pop('Authorization', None)
        wallet = 'new-fixture.jmdat'
        password = 'synthetic-test-password'
        with patch('jmwalletd._backend.get_backend', AsyncMock(return_value=self.backend)), \
                patch('jmwalletd.wallet_ops._get_network', return_value='regtest'), \
                patch.object(WalletService, 'sync', AsyncMock()), \
                patch.object(self.state, 'start_tx_monitor'), \
                patch.object(self.state, 'wait_tx_monitor_ready', AsyncMock(return_value=True)):
            created = self.client.post('/api/v1/wallet/create', json={
                'walletname': wallet, 'password': password, 'wallettype': 'sw-fb'})
            self.assertEqual(created.status_code, 201)
            self.assertTrue(Mnemonic('english').check(created.json()['seedphrase']))
            wallet_file = self.state.wallets_dir / wallet
            before = wallet_file.read_bytes()
            self.assertTrue(wallet_file.stat().st_mode & 0o777 == 0o600)
            seed_path = f'/api/v1/wallet/{wallet}/getseed'
            self.assertEqual(self.client.get(seed_path).status_code, 401)
            invalid = self.client.post(f'/api/v1/wallet/{wallet}/unlock', json={'password':'wrong-fixture'})
            self.assertNotEqual(invalid.status_code, 200)
            # The wrong-password backoff is tested upstream; skip its clock here.
            with patch.object(self.state, 'unlock_retry_delay', return_value=0):
                unlocked = self.client.post(f'/api/v1/wallet/{wallet}/unlock', json={'password':password})
            self.assertEqual(unlocked.status_code, 200)
            self.client.headers['Authorization'] = 'Bearer ' + unlocked.json()['token']
            backup = self.client.get(seed_path)
            self.assertEqual(backup.status_code, 200)
            self.assertTrue(backup.json()['seedphrase'] == created.json()['seedphrase'])
            self.state.wallet_service = None
            self.state.wallet_name = None
            duplicate = self.client.post('/api/v1/wallet/create', json={
                'walletname':wallet, 'password':password, 'wallettype':'sw-fb'})
            self.assertNotEqual(duplicate.status_code, 201)
            self.assertTrue(wallet_file.read_bytes() == before)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_owner_backup_remains_available_during_pending_payment(self):
        self.state.wallet_mnemonic = Mnemonic('english').to_mnemonic(bytes(32))
        self.prepare()
        target = '/api/v1/wallet/fixture.jmdat/getseed'
        response = self.client.get(target)
        self.assertEqual(response.status_code, 200)
        self.assertTrue(Mnemonic('english').check(response.json()['seedphrase']))
        self.client.headers['Authorization'] = 'Bearer invalid-fixture'
        self.assertEqual(self.client.get(target).status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_host_delegation_is_scoped_and_independent_of_short_jwt_expiry(self):
        import jwt
        target = self.base.replace('/payments', '/pairing-session')
        result = self.client.post(target, json={})
        self.assertEqual(result.status_code, 200)
        delegation = result.json()['token']
        self.assertTrue(delegation.startswith('pjh1_'))
        expired = jwt.encode({'exp': 1, 'scope': self.state.token_authority.scope}, self.state.token_authority._access_key, algorithm='HS256')
        self.client.headers['Authorization'] = 'Bearer ' + expired
        self.assertEqual(self.client.get('/api/v1/session').status_code, 401)
        self.client.headers['Authorization'] = 'Bearer ' + delegation
        self.assertEqual(self.client.get(self.base.replace('/payments', '/identity')).status_code, 200)
        self.assertEqual(self.client.get(self.base).status_code, 200)
        from unittest.mock import patch, AsyncMock
        with patch('paperclip_jam.api.snapshot', AsyncMock(return_value={'status': 'unavailable'})) as market:
            self.assertEqual(self.client.get('/api/v1/paperclip/market/100000').status_code, 200)
            market.assert_awaited_once()
        for method, path in [('POST', target), ('POST', self.base),
                ('POST', self.base + '/' + 'a' * 64 + '/commit'),
                ('POST', self.base + '/' + 'a' * 64 + '/cancel'),
                ('GET', '/api/v1/wallet/fixture.jmdat/seed'),
                ('GET', '/api/v1/wallet/fixture.jmdat/getseed'),
                ('POST', '/api/v1/wallet/create'),
                ('POST', '/api/v1/wallet/fixture.jmdat/unlock'),
                ('GET', '/api/v1/wallet/all'), ('GET', '/api/v1/wallet/other.jmdat/utxos')]:
            self.assertEqual(self.client.request(method, path).status_code, 401, path)
        self.app.state.paperclip_delegations.record['expires'] = 1
        self.assertEqual(self.client.get(self.base).status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_payment_delegation_is_separate_and_never_exports_or_unlocks(self):
        target = self.base.replace('/payments', '/pairing-session')
        manage = self.client.post(target, json={}).json()['token']
        granted = self.client.post(target, json={'scope':'jars_pay_v1'})
        self.assertEqual(granted.status_code,200)
        pay = granted.json()['token']
        self.assertTrue(manage != pay)
        self.assertEqual(granted.json()['scope'],'jars_pay_v1')
        self.assertEqual(self.client.post(target,json={'scope':'all'}).status_code,422)
        for token in (manage,pay):
            self.client.headers['Authorization']='Bearer '+token
            for method,path in [('POST',target),('GET','/api/v1/wallet/fixture.jmdat/getseed'),
                    ('POST','/api/v1/wallet/fixture.jmdat/unlock'),('POST','/api/v1/wallet/create'),
                    ('POST','/api/v1/wallet/fixture.jmdat/taker/direct-send'),('POST','/api/v1/wallet/fixture.jmdat/taker/coinjoin'),
                    ('GET','/api/v1/wallet/other.jmdat/paperclip/payments')]:
                self.assertEqual(self.client.request(method,path).status_code,401,path)
        self.client.headers['Authorization']='Bearer '+manage
        self.assertEqual(self.client.post(self.base,json=self.body).status_code,401)
        self.client.headers['Authorization']='Bearer '+pay
        self.assertEqual(self.client.get('/api/v1/paperclip/capabilities').status_code,200)
        saved=self.prepare()
        self.backend.broadcast_transaction.assert_not_awaited()
        self.client.headers['Authorization']='Bearer '+manage
        self.assertEqual(self.client.post(self.base+'/'+'a'*64+'/commit',json={'approval':saved['approval']}).status_code,401)
        self.client.headers['Authorization']='Bearer '+pay
        self.backend.broadcast_transaction.side_effect=TimeoutError('Synthetic lost response')
        response=self.client.post(self.base+'/'+'a'*64+'/commit',json={'approval':saved['approval']})
        self.assertEqual(response.status_code,504)
        repeated=self.client.post(self.base+'/'+'a'*64+'/commit',json={'approval':saved['approval']})
        self.assertEqual(repeated.json()['state'],'unknown')
        self.backend.broadcast_transaction.assert_awaited_once()
        self.state._invalidate_ws_clients()
        self.assertEqual(self.client.get(self.base).status_code,401)

    def test_payment_delegation_can_cancel_only_an_unsent_review(self):
        target=self.base.replace('/payments','/pairing-session')
        pay=self.client.post(target,json={'scope':'jars_pay_v1'}).json()['token']
        self.client.headers['Authorization']='Bearer '+pay
        self.prepare()
        cancelled=self.client.post(self.base+'/'+'a'*64+'/cancel')
        self.assertEqual(cancelled.status_code,200)
        self.assertEqual(cancelled.json()['state'],'cancelled')
        self.app.state.paperclip_delegations.payment_record['expires']=1
        self.assertEqual(self.client.get(self.base).status_code,401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_host_delegation_is_invalidated_by_wallet_lock_and_session_change(self):
        target = self.base.replace('/payments', '/pairing-session')
        delegation = self.client.post(target, json={}).json()['token']
        self.client.headers['Authorization'] = 'Bearer ' + delegation
        self.state._invalidate_ws_clients()
        self.assertEqual(self.client.get(self.base).status_code, 401)
        self.client.headers['Authorization'] = 'Bearer ' + self.token
        delegation = self.client.post(target, json={}).json()['token']
        self.client.headers['Authorization'] = 'Bearer ' + delegation
        self.assertEqual(self.client.get(self.base).status_code, 200)
        self.state.token_authority.reset()
        self.assertEqual(self.client.get(self.base).status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_real_signing_review_and_once_only_commit(self):
        review = self.prepare()
        self.assertEqual(review['state'], 'prepared')
        self.assertEqual(review['quote']['amount_sat'], 20_000)
        self.assertGreater(review['quote']['fee_sat'], 0)
        self.assertEqual(review['quote']['total_sat'], 20_000 + review['quote']['fee_sat'])
        self.assertNotIn('signed_tx', review)
        self.backend.broadcast_transaction.assert_not_awaited()
        self.assertEqual(self.prepare(), review)
        commit = self.base + '/' + self.body['id'] + '/commit'
        result = self.client.post(commit, json={'approval': review['approval']})
        self.assertEqual(result.status_code, 200, result.text)
        self.assertEqual(result.json()['state'], 'submitted')
        self.assertEqual(self.client.post(commit, json={'approval': review['approval']}).json()['state'], 'submitted')
        self.backend.broadcast_transaction.assert_awaited_once()
        raw = self.backend.broadcast_transaction.await_args.args[0]
        self.assertEqual(get_txid(raw), review['quote']['txid'])

    def test_frozen_coin_after_review_blocks_broadcast(self):
        review = self.prepare()
        self.coin.frozen = True
        result = self.client.post(self.base + '/' + self.body['id'] + '/commit', json={'approval': review['approval']})
        self.assertEqual(result.status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def registered_bond(self):
        locktime = int(datetime(2028, 1, 1, tzinfo=timezone.utc).timestamp())
        index = timestamp_to_timenumber(locktime)
        address = self.wallet.get_fidelity_bond_address(index, locktime)
        script = self.wallet.get_fidelity_bond_script(index, locktime)
        key = self.wallet.get_fidelity_bond_key(index, locktime)
        path = f"{self.wallet.root_path}/0'/2/{index}"
        bond = create_bond_info(address, locktime, index, path,
            key.get_public_key_bytes().hex(), script, self.wallet.network)
        registry = BondRegistry()
        registry.add_bond(bond)
        save_registry(registry, self.directory, self.wallet.wallet_fingerprint)
        return bond, script

    def bond_withdrawal(self):
        bond, script = self.registered_bond()
        self.coin = UTXOInfo(txid='3' * 64, vout=1, value=100_000,
            address=bond.address, confirmations=10,
            scriptpubkey=script_to_p2wsh_scriptpubkey(script).hex(),
            path=bond.path, mixdepth=0, locktime=bond.locktime)
        self.wallet.utxo_cache[0] = [self.coin]
        self.backend.get_utxo.return_value = self.coin
        self.body.update(purpose='withdraw_bond', bond_locktime=bond.locktime,
            amount_sat=0, send_max=True, max_total_sat=self.coin.value,
            input_utxos=[self.coin.outpoint])
        return bond, script

    def test_bond_inventory_uses_chain_time_and_scoped_read_access(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime
        target = self.base.replace('/payments', '/bonds')
        delegated = self.client.post(self.base.replace('/payments', '/pairing-session'), json={'scope':'jars_manage_v1'})
        self.assertEqual(delegated.status_code, 200)
        self.client.headers['Authorization'] = 'Bearer ' + delegated.json()['token']
        result = self.client.get(target)
        self.assertEqual(result.status_code, 200, result.text)
        inventory = result.json()
        self.assertEqual(inventory['chain_time'], bond.locktime)
        self.assertEqual(inventory['bonds'], [{'outpoint':self.coin.outpoint, 'value_sat':100000,
            'locktime':bond.locktime, 'confirmations':10, 'frozen':False, 'signable':True}])
        self.coin.frozen = True
        self.assertTrue(self.client.get(target).json()['bonds'][0]['frozen'])
        self.backend.get_median_time_past.return_value = None
        self.assertEqual(self.client.get(target).status_code,409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_external_bond_is_visible_but_cannot_start_hosted_withdrawal(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        with patch.object(self.wallet, 'get_key_for_address', return_value=None):
            inventory = self.client.get(self.base.replace('/payments', '/bonds')).json()
            self.assertFalse(inventory['bonds'][0]['signable'])
            with patch('paperclip_jam.adapter.prepare_direct_send', new_callable=AsyncMock) as prepare:
                response = self.client.post(self.base, json=self.body)
                self.assertEqual(response.status_code, 409)
                self.assertIn('cannot sign for this bond', response.json()['message'])
                prepare.assert_not_awaited()
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_withdrawal_rejects_changed_value_and_never_repeats_lost_submission(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        self.body['max_total_sat'] = self.coin.value + 1
        self.assertEqual(self.client.post(self.base,json=self.body).status_code,409)
        self.body.update(id='b'*64,max_total_sat=self.coin.value)
        delegated = self.client.post(self.base.replace('/payments','/pairing-session'),json={'scope':'jars_pay_v1'})
        self.client.headers['Authorization']='Bearer '+delegated.json()['token']
        review=self.prepare()
        self.assertEqual(review['quote']['bond_outpoint'],self.coin.outpoint)
        self.backend.broadcast_transaction.side_effect=TimeoutError('Synthetic lost withdrawal response')
        target=self.base+'/'+self.body['id']+'/commit'
        self.assertEqual(self.client.post(target,json={'approval':review['approval']}).status_code,504)
        self.assertEqual(self.client.post(target,json={'approval':review['approval']}).json()['state'],'unknown')
        self.backend.broadcast_transaction.assert_awaited_once()

    def test_bond_funding_sweeps_only_selected_coins_less_fee(self):
        bond, _ = self.registered_bond()
        second = replace(self.coin, txid='2' * 64, value=50_000)
        other = replace(self.coin, txid='3' * 64, value=300_000)
        self.wallet.utxo_cache[0].extend([second, other])
        points = [self.coin.outpoint, second.outpoint]
        total = self.coin.value + second.value
        self.body.update(purpose='fund_bond', destination=bond.address, bond_locktime=bond.locktime,
            amount_sat=0, send_max=True, input_utxos=points, max_total_sat=total)
        with patch('paperclip_jam.adapter.time.time', return_value=bond.locktime - 3600):
            quote = self.prepare()['quote']
        self.assertCountEqual([coin['outpoint'] for coin in quote['inputs']], points)
        self.assertEqual(quote['amount_sat'] + quote['fee_sat'], total)
        self.assertEqual(quote['change_sat'], 0)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_registered_bond_funding_signs_only_after_exact_date_review(self):
        bond, script = self.registered_bond()
        self.body.update(purpose='fund_bond', destination=bond.address,
            bond_locktime=bond.locktime)
        with patch('paperclip_jam.adapter.time.time', return_value=bond.locktime - 3600):
            review = self.prepare()
            self.assertEqual(review['quote']['bond_locktime'], bond.locktime)
            self.backend.broadcast_transaction.assert_not_awaited()
            result = self.client.post(self.base + '/' + self.body['id'] + '/commit',
                json={'approval': review['approval']})
        self.assertEqual(result.status_code, 200)
        self.backend.broadcast_transaction.assert_awaited_once()
        transaction = parse_transaction(self.backend.broadcast_transaction.await_args.args[0])
        outputs = [output for output in transaction.outputs
            if output.script == script_to_p2wsh_scriptpubkey(script)]
        self.assertEqual(len(outputs), 1)
        self.assertEqual(outputs[0].value, self.body['amount_sat'])

    def test_delegated_bond_funding_preserves_date_and_never_repeats_submission(self):
        bond, _ = self.registered_bond()
        delegated = self.client.post(self.base.replace('/payments', '/pairing-session'),
            json={'scope':'jars_pay_v1'})
        self.assertEqual(delegated.status_code,200)
        self.client.headers['Authorization']='Bearer '+delegated.json()['token']
        self.body.update(purpose='fund_bond',destination=bond.address,bond_locktime=bond.locktime)
        with patch('paperclip_jam.adapter.time',SimpleNamespace(time=lambda:bond.locktime-3600)):
            review=self.prepare()
            self.assertEqual(review['quote']['bond_locktime'],bond.locktime)
            self.backend.broadcast_transaction.assert_not_awaited()
            self.backend.broadcast_transaction.side_effect=TimeoutError('Synthetic lost bond submission')
            target=self.base+'/'+self.body['id']+'/commit'
            self.assertEqual(self.client.post(target,json={'approval':review['approval']}).status_code,504)
            self.assertEqual(self.client.post(target,json={'approval':review['approval']}).json()['state'],'unknown')
            self.backend.broadcast_transaction.assert_awaited_once()

    def test_bond_funding_rejects_wrong_date_and_ordinary_send_bypass(self):
        bond, _ = self.registered_bond()
        self.body.update(destination=bond.address)
        for number, changes in enumerate([
                {}, {'purpose':'fund_bond', 'bond_locktime':bond.locktime + 86400},
                {'purpose':'fund_bond', 'bond_locktime':bond.locktime,
                 'destination':self.wallet.get_receive_address(1, 0)}]):
            with self.subTest(changes=number):
                body = {**self.body, **changes, 'id': f'{number + 1:064x}'}
                self.assertEqual(self.client.post(self.base, json=body).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_bond_funding_cannot_commit_after_unlock_date(self):
        bond, _ = self.registered_bond()
        self.body.update(purpose='fund_bond', destination=bond.address,
            bond_locktime=bond.locktime)
        with patch('paperclip_jam.adapter.time.time', return_value=bond.locktime - 3600):
            review = self.prepare()
        with patch('paperclip_jam.adapter.time.time', return_value=bond.locktime):
            result = self.client.post(self.base + '/' + self.body['id'] + '/commit',
                json={'approval': review['approval']})
        self.assertEqual(result.status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_bond_withdrawal_requires_chain_maturity_and_real_cltv_witness(self):
        bond, script = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime
        self.assertEqual(self.client.post(self.base, json=self.body).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()
        # Failed preparation is terminal; explicitly create a different review.
        self.body['id'] = 'b' * 64
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        review = self.prepare()
        self.assertEqual(review['quote']['amount_sat'] + review['quote']['fee_sat'], self.coin.value)
        self.assertEqual(review['quote']['change_sat'], 0)
        result = self.client.post(self.base + '/' + self.body['id'] + '/commit',
            json={'approval': review['approval']})
        self.assertEqual(result.status_code, 200)
        self.backend.broadcast_transaction.assert_awaited_once()
        transaction = parse_transaction(self.backend.broadcast_transaction.await_args.args[0])
        self.assertEqual(transaction.locktime, bond.locktime)
        self.assertEqual(len(transaction.inputs), 1)
        self.assertLess(transaction.inputs[0].sequence, 0xffffffff)
        self.assertEqual(transaction.witnesses[0][-1], script)

    def test_bond_withdrawal_rechecks_chain_time_and_freeze_after_review(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        review = self.prepare()
        target = self.base + '/' + self.body['id'] + '/commit'
        self.backend.get_median_time_past.return_value = bond.locktime
        self.assertEqual(self.client.post(target, json={'approval':review['approval']}).status_code, 409)
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        self.coin.frozen = True
        self.assertEqual(self.client.post(target, json={'approval':review['approval']}).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_bond_withdrawal_rechecks_confirmation_and_spent_input(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        self.coin.confirmations = 0
        self.assertEqual(self.client.post(self.base,json=self.body).status_code,409)
        self.coin.confirmations = 6
        self.body['id'] = 'b'*64
        review = self.prepare()
        target = self.base+'/'+self.body['id']+'/commit'
        self.coin.confirmations = 0
        self.assertEqual(self.client.post(target,json={'approval':review['approval']}).status_code,409)
        self.coin.confirmations = 6
        self.backend.get_utxo.return_value = None
        self.assertEqual(self.client.post(target,json={'approval':review['approval']}).status_code,409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_bond_withdrawal_rejects_node_confirmation_loss_despite_stale_wallet_cache(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        review = self.prepare()
        # A reorg can occur after the wallet sync and before the node's final
        # unspent-output read. The cached coin still says it is confirmed.
        chain_coin = UTXO(txid=self.coin.txid, vout=self.coin.vout, value=self.coin.value,
            address=self.coin.address, confirmations=0, scriptpubkey=self.coin.scriptpubkey)
        self.backend.get_utxo.return_value = chain_coin
        self.assertGreater(self.coin.confirmations, 0)
        target = self.base + '/' + self.body['id'] + '/commit'
        for confirmations in (0, -1, None, True):
            with self.subTest(confirmations=confirmations):
                chain_coin.confirmations = confirmations
                result = self.client.post(target, json={'approval': review['approval']})
                self.assertEqual(result.status_code, 409)
                self.backend.broadcast_transaction.assert_not_awaited()
                self.assertEqual(self.client.get(self.base + '/' + self.body['id']).json()['state'], 'prepared')
        # Once the node confirms it, an explicit still-valid commit is possible.
        chain_coin.confirmations = 1
        self.assertEqual(self.client.post(target, json={'approval': review['approval']}).status_code, 200)
        self.backend.broadcast_transaction.assert_awaited_once()

    def test_ordinary_send_never_spends_matured_bond_even_automatically(self):
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        self.body.update(purpose='send', bond_locktime=None)
        self.assertEqual(self.client.post(self.base, json=self.body).status_code, 409)
        self.body.update(id='b' * 64, input_utxos=None)
        self.assertEqual(self.client.post(self.base, json=self.body).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_chain_spent_coin_cannot_be_sent_from_stale_cache(self):
        review = self.prepare()
        self.backend.get_utxo.return_value = None
        result = self.client.post(self.base + '/' + self.body['id'] + '/commit', json={'approval': review['approval']})
        self.assertEqual(result.status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_lost_broadcast_reply_is_reconciled_without_resending(self):
        review = self.prepare()
        captured = []
        async def uncertain(raw):
            captured.append(raw)
            raise TimeoutError('Synthetic lost response')
        self.backend.broadcast_transaction.side_effect = uncertain
        target = self.base + '/' + self.body['id']
        result = self.client.post(target + '/commit', json={'approval': review['approval']})
        self.assertEqual(result.status_code, 504)
        self.backend.get_transaction.return_value = None
        self.assertEqual(self.client.get(target).json()['state'], 'unknown')
        self.assertEqual(self.client.post(target + '/commit', json={'approval': review['approval']}).json()['state'], 'unknown')
        self.assertEqual(self.client.post(target + '/cancel').status_code, 409)
        self.backend.get_transaction.return_value = Transaction(review['quote']['txid'], captured[0], 0)
        self.assertEqual(self.client.get(target).json()['state'], 'submitted')
        self.backend.broadcast_transaction.assert_awaited_once()

    def test_restored_jam_volume_preserves_bond_recovery_and_revokes_old_sessions(self):
        self.check_bond_recovery_after_restore(shutil.copytree)

    def check_bond_recovery_after_restore(self, restore):
        # Real encrypted wallet, bond registry, TLS files and durable journal;
        # all chain observations and broadcasts remain isolated synthetic data.
        bond, _ = self.bond_withdrawal()
        self.backend.get_median_time_past.return_value = bond.locktime + 1
        password = 'synthetic-restore-password'
        wallet_file = self.state.wallets_dir / self.state.wallet_name
        _save_wallet_file(wallet_path=wallet_file,
            mnemonic=Mnemonic('english').to_mnemonic(bytes(32)), password=password,
            wallet_type='sw-fb', creation_height=1, bip39_passphrase='')
        _generate_self_signed_cert(self.directory / 'ssl')
        encrypted = wallet_file.read_bytes()
        certificate = (self.directory / 'ssl' / 'cert.pem').read_bytes()
        paired = self.client.post(self.base.replace('/payments', '/pairing-session'),
            json={'scope': 'jars_pay_v1'})
        self.assertEqual(paired.status_code, 200)
        old_pairing = paired.json()['token']
        review = self.prepare()
        self.backend.broadcast_transaction.side_effect = TimeoutError('Synthetic lost withdrawal reply')
        target = self.base + '/' + self.body['id']
        self.assertEqual(self.client.post(target + '/commit', json={'approval': review['approval']}).status_code, 504)
        signed = self.backend.broadcast_transaction.await_args.args[0]
        self.client.close()
        self.app.state.paperclip_payments.journal.close()
        asyncio.run(self.wallet.close())

        restored_root = tempfile.TemporaryDirectory()
        self.addCleanup(restored_root.cleanup)
        restored = Path(restored_root.name).resolve() / 'jam'
        restore(self.directory, restored)
        self.app = create_app(data_dir=restored)
        self.state = get_daemon_state()
        self.client = TestClient(self.app, raise_server_exceptions=True)
        self.assertTrue((restored / 'wallets' / 'fixture.jmdat').read_bytes() == encrypted)
        self.assertTrue((restored / 'ssl' / 'cert.pem').read_bytes() == certificate)
        for credential in (self.token, old_pairing):
            self.client.headers['Authorization'] = 'Bearer ' + credential
            self.assertEqual(self.client.get(target).status_code, 401)
        self.client.headers.pop('Authorization', None)
        # Opening the actual encrypted file derives the recovered identity;
        # no restored wallet object or session is injected into the daemon.
        self.backend.set_wallet_creation_height = Mock()
        with patch('jmwalletd._backend.get_backend', AsyncMock(return_value=self.backend)), \
                patch('jmwalletd.wallet_ops._get_network', return_value='regtest'), \
                patch('jmwalletd.routers.wallet._background_wallet_sync', AsyncMock()), \
                patch.object(WalletService, 'sync_with_registered_bonds', AsyncMock()), \
                patch.object(self.state, 'start_tx_monitor'), \
                patch.object(self.state, 'wait_tx_monitor_ready', AsyncMock(return_value=True)):
            unlock = '/api/v1/wallet/fixture.jmdat/unlock'
            self.assertNotEqual(self.client.post(unlock, json={'password': 'wrong-fixture'}).status_code, 200)
            with patch.object(self.state, 'unlock_retry_delay', return_value=0):
                opened = self.client.post(unlock, json={'password': password})
            self.assertEqual(opened.status_code, 200)
        recovered = self.state.wallet_service
        registered = load_registry(restored, recovered.wallet_fingerprint, allow_legacy_fallback=False)
        self.assertEqual(registered.get_bond_by_address(bond.address).locktime, bond.locktime)
        self.assertEqual((restored / 'ssl' / 'key.pem').stat().st_mode & 0o777, 0o600)
        self.assertEqual((restored / 'wallets' / 'fixture.jmdat').stat().st_mode & 0o777, 0o600)
        self.client.headers['Authorization'] = 'Bearer ' + opened.json()['token']
        self.backend.get_transaction.return_value = None
        saved = self.client.get(target)
        self.assertEqual(saved.status_code, 200)
        self.assertEqual(saved.json()['state'], 'unknown')
        self.assertEqual(saved.json()['quote']['wallet_identity'], review['quote']['wallet_identity'])
        self.assertEqual(saved.json()['quote']['bond_outpoint'], self.coin.outpoint)
        self.assertEqual(self.client.post(target + '/commit', json={'approval': review['approval']}).json()['state'], 'unknown')
        self.assertEqual(self.client.post(target + '/cancel').status_code, 409)
        self.assertEqual(self.client.post(self.base, json={**self.body, 'id': 'b' * 64}).status_code, 409)
        self.backend.broadcast_transaction.assert_awaited_once()
        self.backend.get_transaction.return_value = Transaction(review['quote']['txid'], signed, 1)
        self.assertEqual(self.client.get(target).json()['state'], 'submitted')
        self.assertEqual(self.client.post(target + '/commit', json={'approval': review['approval']}).json()['state'], 'submitted')
        self.backend.broadcast_transaction.assert_awaited_once()
        # Full data restore does not resurrect a phone's old delegation.
        self.client.headers['Authorization'] = 'Bearer ' + old_pairing
        self.assertEqual(self.client.get(target).status_code, 401)
        self.assertTrue((restored / 'wallets' / 'fixture.jmdat').read_bytes() == encrypted)

    def test_revoked_session_after_input_lookup_cannot_broadcast(self):
        review = self.prepare()
        async def revoke(*args):
            self.state.token_authority.reset()
            return self.coin
        self.backend.get_utxo.side_effect = revoke
        result = self.client.post(self.base + '/' + self.body['id'] + '/commit', json={'approval': review['approval']})
        self.assertEqual(result.status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_pending_review_blocks_legacy_maker_and_direct_send(self):
        self.prepare()
        for suffix in ('maker/start', 'taker/direct-send', 'taker/coinjoin'):
            result = self.client.post('/api/v1/wallet/fixture.jmdat/' + suffix, json={})
            self.assertEqual(result.status_code, 409, result.text)
        result = self.client.get('/api/v1/wallet/fixture.jmdat/address/new/0')
        self.assertEqual(result.status_code, 409)
        self.assertEqual(self.client.get(self.base).status_code, 200)
        self.assertEqual(self.client.post(self.base + '/' + self.body['id'] + '/cancel').status_code, 200)
        self.assertFalse(self.app.state.paperclip_payments.journal.pending())

    def test_active_maker_blocks_prepare_and_requires_new_review(self):
        self.state.maker_running = True
        self.assertEqual(self.client.post(self.base, json=self.body).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_strict_amounts_and_limits(self):
        for field, value in [('amount_sat', True), ('amount_sat', '20000'),
                ('amount_sat', 0), ('fee_rate_millisat_vb', 999), ('jar', 5),
                ('input_utxos', []), ('input_utxos', [self.coin.outpoint] * 2),
                ('purpose', 'withdraw_bond'), ('bond_locktime', 2_000_000_000)]:
            body = {**self.body, field: value}
            self.assertEqual(self.client.post(self.base, json=body).status_code, 422, field)
        self.assertEqual(self.client.post(self.base, json={**self.body, 'max_fee_sat': 1}).status_code, 409)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_wrong_wallet_or_expired_token_cannot_read_or_commit(self):
        review = self.prepare()
        self.assertNotEqual(self.client.get(self.base.replace('fixture.jmdat', 'other.jmdat')).status_code, 200)
        self.client.headers['Authorization'] = 'Bearer invalid-fixture'
        self.assertEqual(self.client.get(self.base).status_code, 401)
        self.assertEqual(self.client.post(self.base + '/' + self.body['id'] + '/commit',
            json={'approval': review['approval']}).status_code, 401)
        self.backend.broadcast_transaction.assert_not_awaited()

    def test_short_fingerprint_collision_cannot_read_saved_payment(self):
        review = self.prepare()
        original = JamAdapter(self.state, self.token, self.state.wallet_name).identity
        other = WalletService(Mnemonic('english').to_mnemonic(bytes([1]) * 32),
            self.backend, network='regtest', data_dir=self.directory / 'other', scan_range=10)
        other.wallet_fingerprint = self.wallet.wallet_fingerprint
        self.state.wallet_service = other
        current = JamAdapter(self.state, self.token, self.state.wallet_name).identity
        self.assertNotEqual(current, original)
        self.assertEqual(self.client.get(self.base).json(), {'payments': []})
        self.assertEqual(self.client.post(self.base + '/' + self.body['id'] + '/commit',
            json={'approval': review['approval']}).status_code, 409)


if __name__ == '__main__':
    unittest.main()
