"""Unfunded desktop backend switch. No external hosts or existing wallet data."""
import base64
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
from socketserver import StreamRequestHandler, ThreadingTCPServer
import subprocess
import sys
import tempfile
import threading
import time
from urllib.error import HTTPError, URLError
from urllib.request import Request, ProxyHandler, build_opener

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'deployment'))
from test_umbrel_restore import EmptyChain, GENESIS

HOST = ('127.0.0.1', 0)
TIP = '00000080' + '00' * 160
HEADER = ('01000000' + '00' * 32 + '3ba3edfd7a7b12b27ac72c3e67768f617fc81bc3888a51323a9fb8aa4b1e5e4a'
          'dae5494dffff7f2002000000')
ENV = {k: os.environ[k] for k in ('PATH', 'TMPDIR', 'SYSTEMROOT') if k in os.environ}
HTTP = build_opener(ProxyHandler({}))


class Electrum(StreamRequestHandler):
    def handle(self):
        for line in self.rfile:
            request = json.loads(line)
            result = {'server.version': ['fixture', '1.4'],
                      'blockchain.headers.subscribe': {'height': 1, 'hex': TIP},
                      'blockchain.block.header': HEADER if request.get('params', [1])[0:1] == [0] else TIP,
                      'blockchain.estimatefee': 0.0001}.get(request['method'], [])
            self.wfile.write(json.dumps(dict(id=request['id'], result=result)).encode() + b'\n')


class RPC(BaseHTTPRequestHandler):
    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.headers.get('Authorization') != 'Basic ' + base64.b64encode(b'test:local-only').decode():
            return self.send_error(401)
        info = dict(chain='regtest', blocks=1, headers=1, bestblockhash=GENESIS, bits='207fffff',
                    target='00'*32, difficulty=1, time=1, mediantime=1, verificationprogress=1,
                    initialblockdownload=False, chainwork='00'*32, size_on_disk=1, pruned=False, warnings=[])
        result = {'getindexinfo': {'txindex': {'synced': True}}, 'getbestblockhash': GENESIS,
                  'getblockheader': TIP, 'getblockchaininfo': info, 'getblockhash': GENESIS,
                  'getnetworkinfo': {'version': 290000}, 'getblockcount': 1}.get(request['method'])
        body = json.dumps(dict(id=request['id'], result=result, error=None)).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


@contextmanager
def server(cls, handler):
    with cls(HOST, handler) as service:
        service.daemon_threads = True
        worker = threading.Thread(target=service.serve_forever, daemon=True)
        worker.start()
        try:
            yield '127.0.0.1:' + str(service.server_address[1])
        finally:
            service.shutdown()
            worker.join()


@contextmanager
def running(binary, root, desktop=True):
    discovery = root/'barkd.url'
    discovery.unlink(missing_ok=True)
    command = [binary, '--datadir', root, '--port', '0', '--no-logfile', '--exit-on-stdin-close']
    if desktop:
        command.append('--desktop-handoff')
    with subprocess.Popen(command, env=ENV, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL) as child:
        def call(body=None, status=200, authenticated=True):
            headers = {'Content-Type':'application/json'}
            if authenticated:
                headers['Authorization'] = 'Bearer ' + (root/'auth_token').read_text().strip()
            url = discovery.read_text().strip() + '/api/v1/desktop-node'
            request = Request(url, headers=headers, data=None if body is None else json.dumps(body).encode())
            try:
                with HTTP.open(request, timeout=10) as response:
                    assert response.status == status
                    return json.load(response)
            except HTTPError as error:
                assert error.code == status, (error.code, status)
        try:
            for _ in range(200):
                if child.poll() is not None:
                    raise AssertionError('Daemon failed to open disposable wallet')
                try:
                    if discovery.exists():
                        call(status=200 if desktop else 404)
                        break
                except (URLError, FileNotFoundError):
                    pass
                time.sleep(.05)
            else:
                raise AssertionError('Startup timed out')
            yield call
        finally:
            child.stdin.close()
            assert child.wait(timeout=20) == 0


def main(directory):
    with tempfile.TemporaryDirectory() as tmp, server(ThreadingHTTPServer, EmptyChain) as original, \
            server(ThreadingTCPServer, Electrum) as electrum, server(ThreadingHTTPServer, RPC) as rpc:
        root = Path(tmp)/'wallet'
        binary = directory/'paperclip-walletd'
        subprocess.run([directory/'paperclip-wallet', '--datadir', root, '--no-logfile', '--quiet',
                        'create', '--force', '--regtest', '--ark', 'http://127.0.0.1:1',
                        '--esplora', 'http://' + original], env=ENV, check=True, timeout=45,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        secret = (root/'mnemonic').read_bytes()
        original_config = (root/'config.toml').read_bytes()
        with running(binary, root, desktop=False):
            pass
        with running(binary, root) as call:
            call(authenticated=False, status=401)
            assert call()['active']['kind'] == 'esplora'
            action = dict(kind='electrum', endpoint='tcp://' + electrum)
            assert call(dict(action, action='test'))['height'] == 1
            assert not (root/'next-node.toml').exists()
            assert call(dict(action, action='save'))['saved']
            assert call()['pending']['kind'] == 'electrum'
            assert (root/'config.toml').read_bytes() == original_config
            assert (root/'next-node.toml').stat().st_mode & 0o077 == 0
        with running(binary, root) as call:
            assert call()['active']['kind'] == 'electrum'
            action = dict(kind='rpc', endpoint='http://' + rpc, username='test', password='local-only')
            call(dict(action, password='wrong', action='save'), status=422)
            assert not call()['pending']
            assert call(dict(action, action='test'))['height'] == 1
            assert call(dict(action, action='save'))['saved']
            assert 'local-only' not in json.dumps(call())
            call(dict(action='discard'))
            assert not call()['pending']
            call(dict(action, action='save'))
        with running(binary, root) as call:
            assert call()['active']['kind'] == 'rpc'
            assert 'local-only' not in json.dumps(call())
            with server(ThreadingTCPServer, Electrum) as temporary:
                call(dict(kind='electrum', endpoint='tcp://' + temporary, action='save'))
        with running(binary, root) as call:
            assert call()['active']['kind'] == 'rpc' and not call()['pending']
        assert (root/'mnemonic').read_bytes() == secret
        print('PASS desktop daemon · API isolation, Electrum and RPC restart, auth failure, cancel, offline rollback')


if __name__ == '__main__':
    main(Path(sys.argv[1]).resolve())
