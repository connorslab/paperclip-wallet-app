"""Exercise the packaged Umbrel services together using local images and an offline node fixture."""
import base64
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, urlopen


class FixtureNode(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def do_POST(self):
        expected = base64.b64encode(b'fixture:compose-$-test').decode()
        if self.headers.get('Authorization') != 'Basic ' + expected:
            self.send_error(401)
            return
        call = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        tip = 'a' * 64
        results = {'getblockchaininfo': {'chain': 'main', 'bestblockhash': tip, 'blocks': 961650,
                   'difficulty_blake2b': 1, 'initialblockdownload': False},
                   'getblockheader': {'hash': tip, 'height': 961650, 'header_version': 2},
                   'getbestblockhash': tip, 'getindexinfo': {'txindex': {'synced': True}}, 'listwallets': []}
        result = results.get(call['method'])
        if call['method'] == 'getblockheader' and call.get('params') == [tip, False]:
            result = '00' * 164
        if call['method'] == 'listwallets' and not Path('/capability/enabled').exists():
            Path('/capability/unavailable').touch()
            result = None
        error = None if result is not None else {'code': -32601, 'message': 'Unknown fixture RPC'}
        body = json.dumps({'result': result, 'error': error, 'id': call['id']}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def check_wallet():
    assert Path('/data/wallet-tor/upgrade-test').read_text() == 'upgrade fixture'
    assert not Path('/data/wallet/tor').exists()
    # Use the same authenticated operation as the web Jars tab. This traverses
    # the external RPC filter during Jam startup and the verified HTTPS handoff.
    token = Path('/data/wallet/auth_token').read_text()
    headers = {'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json'}
    request = Request('http://127.0.0.1:3000/api/v1/joinblaket/request',
                      data=b'{"operation":"wallets"}', headers=headers)
    with urlopen(request, timeout=5) as response:
        assert json.load(response)['wallets'] == []
    saved = json.loads(Path('/data/chain/platform-wallet.json').read_text())
    assert saved['bitcoind']['bitcoind'] == 'http://kilombino-bitcoin-knots_node_1:18453'


def run_stack(wallet_image, jam_image):
    from package import package

    if sys.platform != 'linux' or os.geteuid() != 0:
        raise RuntimeError('Run on a disposable Linux Docker host as root to exercise the real volume hook')
    app = 'pc-test-' + secrets.token_hex(4)
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        out = root / app
        # Only the immutable syntax matters to generation here. Use the locally
        # built images for execution and explicitly disable pulls.
        pin = 'example.invalid/fixture:qa@sha256:' + 'a' * 64
        package('umbrel', pin, out, app, pin)
        data = root / 'old-app'
        (data / 'data').mkdir(parents=True)
        env = {**os.environ, 'APP_DATA_DIR': str(data), 'APP_PASSWORD': 'ab' * 32,
               'APP_KILOMBINO_KNOTS_NODE_IP': 'kilombino-bitcoin-knots_node_1', 'APP_KILOMBINO_KNOTS_RPC_PORT': '18453',
               'APP_KILOMBINO_KNOTS_RPC_USER': 'fixture', 'APP_KILOMBINO_KNOTS_RPC_PASS': 'compose-$-test'}
        # Umbrel upgrades the hooks directory alongside the Compose definition.
        shutil.copytree(out / 'hooks', data / 'hooks')
        subprocess.run([str(out / 'hooks/pre-start')], env=env, check=True)
        # Simulate the previous package starting Tor before the first wallet.
        wallet = data / 'data/wallet'
        legacy = wallet / 'tor'
        legacy.mkdir(parents=True)
        marker = legacy / 'upgrade-test'
        marker.write_text('upgrade fixture')
        for path in (wallet, legacy, marker):
            os.chown(path, 1000, 1000)
        model = json.loads((out / 'docker-compose.yml').read_text())
        services = model['services']
        # umbreld consumes app_proxy itself and enforces legacy container names.
        del services['app_proxy']
        for name, service in services.items():
            service['container_name'] = f'{app}_{name}_1'
            service['image'] = wallet_image if name == 'wallet' else jam_image
        fixture_file = str(Path(__file__).resolve()) + ':/fixture.py:ro'
        services['wallet']['volumes'].append(fixture_file)
        capability = root / 'capability'
        capability.mkdir()
        os.chown(capability, 1000, 1000)
        services['fixture'] = {'image': wallet_image, 'entrypoint': ['python3', '/fixture.py', 'node'],
                               'volumes': [fixture_file, str(capability) + ':/capability'],
                               'networks': {'default': {'aliases': [env['APP_KILOMBINO_KNOTS_NODE_IP']]}}}
        model['networks'] = {'default': {'internal': True}}
        runtime = out / 'qa.json'
        runtime.write_text(json.dumps(model))
        compose = ['docker', 'compose', '-p', app, '-f', str(runtime)]
        try:
            subprocess.run(compose + ['up', '--pull', 'never', '-d'], env=env, check=True)
            deadline = time.monotonic() + 180
            while not (capability / 'unavailable').exists():
                if time.monotonic() >= deadline:
                    raise RuntimeError('Jars never checked wallet RPC through its filter')
                time.sleep(1)
            health = compose + ['exec', '-T', 'wallet', 'python3', '/usr/local/lib/paperclip/health.py']
            while subprocess.run(health, env=env, capture_output=True).returncode:
                if time.monotonic() >= deadline:
                    raise RuntimeError('Wallet unavailable while Jars was waiting for wallet RPC')
                time.sleep(1)
            assert not (data / 'jam-public/cert.pem').exists(), 'Jars started against a wallet-disabled node'
            (capability / 'enabled').touch()
            deadline = time.monotonic() + 180
            while True:
                probe = subprocess.run(compose + ['exec', '-T', 'wallet', 'python3', '/fixture.py', 'check'],
                                       env=env, capture_output=True, text=True)
                if probe.returncode == 0:
                    break
                if time.monotonic() >= deadline:
                    subprocess.run(compose + ['ps', '-a'], env=env)
                    raise RuntimeError('Wallet to Jars discovery or installed-node selection failed: ' + probe.stderr[-1500:])
                time.sleep(3)
            print('Authenticated wallet discovered the empty Jars wallet list over verified TLS and selected the installed XBT node.')
        finally:
            subprocess.run(compose + ['down', '--timeout', '10', '--volumes'], env=env, check=True)


if __name__ == '__main__':
    if sys.argv[1:] == ['node']:
        ThreadingHTTPServer(('0.0.0.0', 18453), FixtureNode).serve_forever()
    elif sys.argv[1:] == ['check']:
        check_wallet()
    else:
        run_stack(*sys.argv[1:])
