"""Real first-run REST setup with local regtest fixtures. Requires Node and protoc."""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tempfile
import threading
import time
from urllib.error import HTTPError
from urllib.request import ProxyHandler, Request, build_opener

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'deployment'))
from node_tor import arguments
from pruned_rpc import Index, RpcError, XBT_ACTIVATION, make_server
from test_umbrel_restore import EmptyChain, GENESIS, ThreadingHTTPServer
HTTP = build_opener(ProxyHandler({}))


@contextmanager
def local_chain():
    with ThreadingHTTPServer(('127.0.0.1', 0), EmptyChain) as service:
        worker = threading.Thread(target=service.serve_forever, daemon=True)
        worker.start()
        try:
            yield 'http://127.0.0.1:' + str(service.server_port)
        finally:
            service.shutdown()
            worker.join()


@contextmanager
def daemon(binary, wallet, environment):
    discovery = wallet / 'barkd.url'
    discovery.unlink(missing_ok=True)
    env = dict(BARKD_DATADIR=str(wallet), BARKD_BIND_HOST='127.0.0.1',
               BARKD_BIND_PORT='0', **environment)
    with subprocess.Popen([sys.executable, ROOT / 'deployment/container-entrypoint.py'],
                          env=dict(env, PATH=str(binary.parent) + os.pathsep + os.environ['PATH']),
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as proc:
        try:
            for _ in range(100):
                if proc.poll() is not None:
                    raise RuntimeError('Daemon exited before wallet setup')
                if discovery.exists() and (wallet / 'auth_token').exists():
                    break
                time.sleep(.1)
            auth = (wallet / 'auth_token').read_text().strip()
            base = discovery.read_text().strip() + '/api/'
            assert base.startswith('http://127.0.0.1:')

            def call(path, body=None):
                req = Request(base + path, headers={'Authorization': 'Bearer ' + auth,
                              'Content-Type': 'application/json'},
                              data=json.dumps(body).encode() if body is not None else None)
                with HTTP.open(req, timeout=15) as response:
                    if path == 'v1/wallet/prepare-seed':
                        assert 'no-store' in response.headers.get('Cache-Control', '')
                    return json.load(response)
            yield call
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
                raise


class Knots:
    """Two synthetic activated blocks served through the packaged adapter."""
    genesis = '00' * 32
    native_index = False
    syncing = False
    pruned = False
    header = '00' * 164

    def call(self, method, params=()):
        if method == 'getindexinfo':
            return {'txindex': {'synced': True}} if self.native_index else {}
        if method == 'getblockchaininfo':
            return dict(chain='main', blocks=XBT_ACTIVATION+1, bestblockhash='02'*32,
                        initialblockdownload=self.syncing)
        if method == 'getblockheader':
            return self.header
        if method == 'getblockhash':
            return {0:self.genesis, XBT_ACTIVATION:'01'*32, XBT_ACTIVATION+1:'02'*32}[params[0]]
        if method == 'getpeerinfo':
            return []
        if method == 'getblock':
            if self.pruned:
                raise RpcError(-1, 'Block not available (pruned data)')
            return dict(hash=params[0], height=XBT_ACTIVATION + (params[0] == '02'*32),
                        previousblockhash='01'*32, tx=[])
        raise AssertionError(method)


@contextmanager
def knots_adapter(node, first_height):
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        cookie, config = root/'client.cookie', root/'platform-wallet.json'
        cookie.write_text('fixture:' + secrets.token_hex(32))
        index = Index(root/'index.sqlite', node, first_height)
        with make_server(index, '127.0.0.1', 0, cookie) as service:
            worker = threading.Thread(target=service.serve_forever, daemon=True)
            worker.start()
            url = f'http://127.0.0.1:{service.server_port}'
            env = dict(BARKD_UI_PLATFORM='startos', PAPERCLIP_PLATFORM_CONNECTION=str(config),
                       PAPERCLIP_NODE_RPC_URL=url, PAPERCLIP_PRUNED_RPC='1')
            try:
                def connect():
                    config.write_text(json.dumps(dict(bitcoind=dict(bitcoind=url,
                        bitcoind_auth=dict(cookie=dict(cookie=str(cookie)))))))
                yield root, env, index, connect
            finally:
                service.shutdown()
                worker.join()
                index.db.close()


def exercise_knots(binary):
    node = Knots()
    with knots_adapter(node, XBT_ACTIVATION) as (root, env, index, connect):
        env['PAPERCLIP_XBT_MAINNET'] = '1'
        with daemon(binary, root/'wallet', env) as api:
            def check():
                return api('v1/wallet/platform-node?check=installed')
            assert api('v1/wallet/platform-node')['configured']
            assert check() == dict(ready=False, state='unavailable')
            connect()
            assert check() == dict(ready=False, state='indexing', remaining=2)
            assert index.tip() is None
            # Direct requests must still fail before any wallet is written.
            body = dict(network='mainnet', ark_server='http://127.0.0.1:1', force=False,
                        chain_source='platform', seed_generation={'method':'system', 'words':24})
            try:
                api('v1/wallet/create-with-entropy', body)
            except HTTPError as error:
                assert b'2 blocks left' in error.read()
            else:
                raise AssertionError('Accepted incomplete Knots history')
            assert not (root/'wallet/mnemonic').exists()
            assert not (root/'wallet/config.toml').exists()
            node.pruned = True
            try:
                index.sync()
            except RpcError as error:
                assert error.code == -28
            assert check() == dict(ready=False, state='waiting_for_block')
            node.pruned = False
            index.sync(limit=1)
            assert check() == dict(ready=False, state='indexing', remaining=1)
            node.genesis = 'aa'*32
            assert check() == dict(ready=False, state='mismatch')
            node.genesis = Knots.genesis
            index.sync()
            assert check() == dict(ready=True)
            node.native_index = True
            assert check() == dict(ready=True)
            node.syncing = True
            assert check() == dict(ready=False, state='syncing')
            node.syncing = False
            node.header = '00'*80
            assert check() == dict(ready=False, state='mismatch')
            assert api('v1/wallet')['fingerprint'] is None
            assert not (root/'wallet/mnemonic').exists()
    print('PASS installed Knots preflight, private history progress and fail-closed checks')


class RegtestKnots:
    """An empty regtest chain for the initial wallet scan."""
    def call(self, method, params=()):
        if method == 'getblockchaininfo':
            return dict(chain='regtest', blocks=0, headers=0, bestblockhash=GENESIS, bits='207fffff',
                        target='00'*32, difficulty=1, time=1, mediantime=1, verificationprogress=1,
                        initialblockdownload=False, chainwork='00'*32, size_on_disk=1, pruned=False, warnings=[])
        if method == 'getblock':
            return dict(hash=GENESIS, tx=[], height=0, confirmations=1, size=285, weight=1140, version=1,
                        merkleroot='00'*32, time=1296688602, nonce=2, bits='207fffff', difficulty=1,
                        chainwork='01', nTx=0)
        return {'getblockheader':'00'*164, 'getblockhash':GENESIS, 'getbestblockhash':GENESIS,
                'getblockcount':0, 'getnetworkinfo':{'version':290000}, 'getindexinfo':{},
                'getrawmempool':[], 'estimatesmartfee':{'feerate':0.00004, 'blocks':2}}.get(method)


def must_reject(api, path, body, expected=400):
    try:
        api('v1/wallet/' + path, body)
    except HTTPError as error:
        assert error.code == expected, (path, error.code)
    else:
        raise AssertionError('Unexpected success for ' + path)


def verified_setup(api, body, wallet):
    config = dict(body)
    generation = config.pop('seed_generation')
    def preview():
        return api('v1/wallet/prepare-seed', generation)['words']
    def payload(words):
        return dict(wallet=config, words=words)
    first = preview()
    second = preview()
    assert first != second and len(second.split()) == generation['words']
    assert not (wallet / 'mnemonic').exists()
    must_reject(api, 'create-verified', payload(first))
    must_reject(api, 'create-verified', payload(second))
    words = preview()
    must_reject(api, 'create-verified', payload(words + ' extra'))
    assert not (wallet / 'mnemonic').exists()
    words = preview()
    for override in (dict(force=True), dict(birthday_height=0), dict(seed_generation=generation), dict(mnemonic=words)):
        must_reject(api, 'create-verified', dict(wallet={**config, **override}, words=words))
    assert not (wallet / 'mnemonic').exists()
    created = api('v1/wallet/create-verified', payload(words))
    assert set(created) == {'fingerprint'} and created['fingerprint']
    assert (wallet / 'mnemonic').read_text().strip() == words
    must_reject(api, 'prepare-seed', generation)
    must_reject(api, 'create-verified', payload(words))
    must_reject(api, 'mnemonic', None, 404)
    return created['fingerprint']


def exercise_knots_creation(binary, address):
    with knots_adapter(RegtestKnots(), 0) as (root, env, index, connect):
        connect()
        body = dict(network='regtest', ark_server=address, force=False, chain_source='platform',
                    seed_generation={'method':'system', 'words':24})
        with daemon(binary, root/'wallet', env) as api:
            try:
                api('v1/wallet/create-with-entropy', body)
            except HTTPError as error:
                assert b'transaction history is incomplete' in error.read()
            else:
                raise AssertionError('Accepted empty index')
            assert not (root/'wallet/mnemonic').exists()
            assert index.sync()['synced']
            created = verified_setup(api, body, root / 'wallet')
            assert created and api('v1/wallet/identity')['segwit_account']
        with daemon(binary, root/'wallet', env) as api:
            assert api('v1/wallet')['fingerprint'] == created
    print('PASS regtest RPC wallet creation after sync and restart')


def exercise(binary, platform, layout, body):
    env = {'BARKD_UI_PLATFORM': platform}
    if platform == 'umbrel':
        env['APP_PASSWORD'] = secrets.token_hex(32)
    with tempfile.TemporaryDirectory() as folder:
        wallet = Path(folder) / 'wallet'
        if layout == 'legacy':
            (wallet / 'tor').mkdir(parents=True)
            (wallet / 'tor/state').write_bytes(b'guards')
        tor_env = {'BARKD_DATADIR': str(wallet)}
        arguments(tor_env)
        state = Path(folder) / 'wallet-tor/state'
        if layout == 'fresh':
            state.write_bytes(b'guards')
        with daemon(binary, wallet, env) as api:
            assert api('ui-platform')['platform'] == platform
            assert api('v1/wallet')['fingerprint'] is None
            token = (wallet / 'auth_token').read_bytes()
            unknown = wallet / 'unexpected'
            unknown.write_bytes(b'keep')
            try:
                api('v1/wallet/create-with-entropy', body)
            except HTTPError as error:
                assert b'Datadir has unexpected contents' in error.read()
            else:
                raise AssertionError('Unknown wallet data was accepted')
            assert unknown.read_bytes() == b'keep' and not (wallet / 'mnemonic').exists()
            unknown.unlink()
            verified_setup(api, body, wallet)
            assert api('v1/wallet/identity')['segwit_account']
            prefixes = {'v1/segwit/onchain/': 'bcrt1q', 'v1/onchain/': 'bcrt1p'}
            addresses = {}
            for route, prefix in prefixes.items():
                address = api(route + 'addresses/next', {})['address']
                assert address.startswith(prefix)
                addresses[route] = address
                assert api(route + 'balance')['confirmed_sat'] == 0
            identity = api('v1/wallet')['fingerprint']
            assert identity and len((wallet / 'mnemonic').read_text().split()) == 24
            secret = hashlib.sha256((wallet / 'mnemonic').read_bytes()).digest()
        arguments(tor_env)
        with daemon(binary, wallet, env) as api:
            assert api('v1/wallet')['fingerprint'] == identity
            for route, prefix in prefixes.items():
                rows = api(route + 'inventory')['addresses']
                assert {row['address'] for row in rows} == {addresses[route]}
                next_address = api(route + 'addresses/next', {})['address']
                assert next_address.startswith(prefix) and next_address != addresses[route]
            assert (wallet / 'auth_token').read_bytes() == token
            assert hashlib.sha256((wallet / 'mnemonic').read_bytes()).digest() == secret
            assert state.read_bytes() == b'guards' and not (wallet / 'tor').exists()
        print('PASS', platform, layout, 'unforced creation and restart')


if __name__ == '__main__':
    os.umask(0o077)
    binary = Path(sys.argv[1]).resolve(strict=True)
    assert binary.is_file() and binary.name == 'paperclip-walletd'
    exercise_knots(binary)
    with subprocess.Popen(['node', 'scripts/setup-ark-fixture.cjs'], cwd=ROOT,
                          stdout=subprocess.PIPE, text=True) as ark:
        try:
            address = ark.stdout.readline().strip()
            assert address.startswith('http://127.0.0.1:')
            exercise_knots_creation(binary, address)
            with local_chain() as chain:
                body = dict(network='regtest', ark_server=address, force=False,
                            chain_source={'esplora': {'url': chain}},
                            seed_generation={'method': 'system', 'words': 24})
                for platform in ('umbrel', 'startos'):
                    for layout in ('fresh', 'legacy'):
                        exercise(binary, platform, layout, body)
        finally:
            ark.terminate()
