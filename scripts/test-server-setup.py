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
from test_umbrel_restore import EmptyChain, ThreadingHTTPServer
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
                    return json.load(response)
            yield call
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                proc.kill()
                raise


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
            api('v1/wallet/create-with-entropy', body)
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
    with subprocess.Popen(['node', 'scripts/setup-ark-fixture.cjs'], cwd=ROOT,
                          stdout=subprocess.PIPE, text=True) as ark:
        try:
            address = ark.stdout.readline().strip()
            assert address.startswith('http://127.0.0.1:')
            with local_chain() as chain:
                body = dict(network='regtest', ark_server=address, force=False,
                            chain_source={'esplora': {'url': chain}},
                            seed_generation={'method': 'system', 'words': 24})
                for platform in ('umbrel', 'startos'):
                    for layout in ('fresh', 'legacy'):
                        exercise(binary, platform, layout, body)
        finally:
            ark.terminate()
