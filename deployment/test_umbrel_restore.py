"""Stopped Umbrel app-data recovery drill using unfunded regtest wallets.

Run "create PATH" in the wallet image, then "restore PATH" in the Jam image
with the same private temporary directory mounted read-only. Only the freshly
created wallet fixture crosses between images. Restore writes to a new directory.
"""
import argparse
from contextlib import closing
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import runpy
import secrets
import shutil
import sqlite3
import stat
import subprocess
import sys
import tarfile
import tempfile
import threading
import unittest

from package import package

DEPLOYMENT = Path(__file__).resolve().parent
GENESIS = '0f9188f13cb7b2c71f2a335e3a4fc328bf5beb436012afca590b1a11466e2206'
VOLUMES = {'data', 'jam', 'jam-rpc', 'jam-public'}


class EmptyChain(BaseHTTPRequestHandler):
    """Read-only synthetic Esplora responses used solely to initialize a Bark DB."""

    def do_GET(self):
        if self.path.startswith('/scripthash/') and self.path.endswith('/txs'):
            response = '[]'
        else:
            response = {
                '/block-height/0': GENESIS, '/blocks/tip/hash': GENESIS, '/blocks/tip/height': '0',
                f'/block/{GENESIS}/header': '00' * 164, '/fee-estimates': '{"2":1}',
                '/blocks': json.dumps([{'id': GENESIS, 'height': 0, 'timestamp': 1296688602,
                    'version': 1, 'tx_count': 1, 'size': 285, 'weight': 1140, 'nonce': 2,
                    'bits': 545259519, 'mediantime': 1296688602, 'difficulty': 1,
                    'merkle_root': '4a5e1e4baab89f3a32518a88c31bc87f618f76673e2cc77ab2127b7afdeda33b'}]),
            }.get(self.path)
        if response is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(response.encode())

    def log_message(self, *_args):
        pass


def create_wallet(root, binary):
    from node_tor import arguments

    data = root / 'data'
    data.mkdir(mode=0o700)  # Refuse to replace an existing wallet.
    wallet = data / 'wallet'
    arguments({'BARKD_DATADIR': str(wallet)})
    state = data / 'wallet-tor/state'
    state.write_text('fixture')
    runpy.run_path(str(DEPLOYMENT / 'container-entrypoint.py'))['prepare_auth'](
        wallet, secrets.token_hex(32))
    token = (wallet / 'auth_token').read_bytes()
    with ThreadingHTTPServer(('127.0.0.1', 0), EmptyChain) as chain:
        worker = threading.Thread(target=chain.serve_forever, daemon=True)
        worker.start()
        try:
            cmd = [binary, '--datadir', str(wallet), '--no-logfile', '--quiet',
                   'create', '--regtest', '--ark', 'http://127.0.0.1:1',
                   '--esplora', f'http://127.0.0.1:{chain.server_port}']
            # Do not mask setup errors with --force. The isolated fixture has
            # no Ark server, so normal creation must reach the handshake and
            # roll back, preserving authentication and the Tor guard state.
            probe = subprocess.run(cmd, capture_output=True, timeout=60)
            assert probe.returncode and b'Failed to connect to provided server' in probe.stderr
            assert not any((wallet / name).exists() for name in ('db.sqlite', 'mnemonic'))
            assert state.read_text() == 'fixture' and (wallet / 'auth_token').read_bytes() == token
            # Offline creation only for this temporary regtest recovery fixture.
            subprocess.run(cmd + ['--force'], check=True, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, timeout=60)
            assert state.read_text() == 'fixture' and (wallet / 'auth_token').read_bytes() == token
        finally:
            chain.shutdown()
            worker.join()


def fingerprint(data):
    with closing(sqlite3.connect((data / 'wallet/db.sqlite').as_uri() + '?mode=ro', uri=True)) as db:
        assert db.execute('PRAGMA quick_check').fetchall() == [('ok',)]
        network, identity = db.execute('SELECT network, fingerprint FROM bark_properties').fetchone()
        assert network == 'regtest' and identity
        return identity


def snapshot(directory):
    return {path.relative_to(directory): (
                stat.S_IMODE(path.stat().st_mode), path.stat().st_uid, path.stat().st_gid,
                hashlib.sha256(path.read_bytes()).digest() if path.is_file() else None)
            for path in directory.rglob('*')}


def check_restore(data, kopia):
    sys.path.insert(0, str(DEPLOYMENT / 'jam'))
    from test_runtime import RuntimeTest
    from paperclip_jam.hosting import export_certificate

    original_id = fingerprint(data)
    class UmbrelRestore(RuntimeTest):
        def runTest(self):
            self.check_bond_recovery_after_restore(self.restore_volumes)

        def restore_volumes(self, closed_jam, recovered_jam):
            with tempfile.TemporaryDirectory() as temp:
                work = Path(temp).resolve()
                source = work / 'app-data' / 'paperclip-wallet'
                fixture_image = 'example.invalid/wallet:test@sha256:' + 'a' * 64
                package('umbrel', fixture_image, source, jam_image=fixture_image)
                compose = json.loads((source / 'docker-compose.yml').read_text())
                mounts = [mount for svc in compose['services'].values() for mount in svc.get('volumes', [])
                          if mount.startswith('${APP_DATA_DIR}/')]
                hook = '${APP_DATA_DIR}/hooks/umbrel-jars-start.py:/usr/local/lib/paperclip/umbrel-jars-start.py:ro'
                self.assertIn(hook, mounts)
                self.assertEqual({mount.split(':', 1)[0] for mount in mounts if mount != hook},
                                 {'${APP_DATA_DIR}/' + name for name in VOLUMES})
                manifest = json.loads((source / 'umbrel-app.yml').read_text())
                self.assertFalse(manifest.get('backupIgnore'))
                self.assertFalse(manifest.get('storage', {}).get('dataRoot'))
                for name in VOLUMES:
                    (source / name).chmod(0o700)
                shutil.copytree(data, source / 'data', dirs_exist_ok=True)
                shutil.copytree(closed_jam, source / 'jam', dirs_exist_ok=True)
                cookie = source / 'jam-rpc/client.cookie'
                with cookie.open('xb') as out:
                    out.write(b'fixture:' + secrets.token_hex(32).encode())
                cookie.chmod(0o600)
                export_certificate(source / 'jam', source / 'jam-public/cert.pem')
                # Package definitions are reconstructed on install. Exercise every
                # app file together, using the actual mounted layout as the oracle.
                before = snapshot(source)
                recovered = recovered_jam.parent
                if kopia:
                    backup_with_kopia(kopia, work, source, recovered)
                else:
                    archive = work / 'stopped-app.tar'
                    with tarfile.open(archive, 'x') as output:
                        output.add(source, arcname='.')
                    with tarfile.open(archive) as saved:
                        saved.extractall(recovered, filter='tar')
                self.assertTrue(snapshot(recovered) == before, 'Recovered files, modes or owners differ')
                self.assertEqual(fingerprint(recovered / 'data'), original_id)
                for secret in ('mnemonic', 'db.sqlite', 'auth_token'):
                    self.assertEqual(stat.S_IMODE((recovered / 'data/wallet' / secret).stat().st_mode), 0o600)
                self.assertEqual(stat.S_IMODE((recovered / 'jam-rpc/client.cookie').stat().st_mode), 0o600)
                self.assertEqual({p.name for p in (recovered / 'jam-public').iterdir() if p.name != '.gitkeep'},
                                 {'cert.pem'})
                self.assertTrue((recovered / 'jam-public/cert.pem').read_bytes() ==
                                (recovered_jam / 'ssl/cert.pem').read_bytes())

    return unittest.TextTestRunner().run(unittest.TestSuite([UmbrelRestore('runTest')])).wasSuccessful()


def backup_with_kopia(binary, work, source, recovered):
    # All configs, caches, logs and repository secrets are local to this drill.
    env = dict(os.environ, HOME=str(work), KOPIA_PASSWORD=secrets.token_urlsafe(32),
               KOPIA_LOG_DIR=str(work / 'logs'), KOPIA_CACHE_DIRECTORY=str(work / 'cache'),
               KOPIA_CHECK_FOR_UPDATES='false', XDG_CACHE_HOME=str(work / 'cache'),
               XDG_CONFIG_HOME=str(work / 'config'), XDG_STATE_HOME=str(work / 'state'))
    def run(*args):
        return subprocess.run([binary, '--config-file', str(work / 'repo.config'), *args],
                              env=env, capture_output=True, check=True, timeout=90).stdout
    run('repository', 'create', 'filesystem', '--path', str(work / 'repo'),
        '--no-persist-credentials', '--no-use-keychain')
    run('policy', 'set', '--global', '--one-file-system=true')
    result = json.loads(run('snapshot', 'create', str(source), '--json'))
    run('snapshot', 'restore', result['id'], str(recovered))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['create', 'restore'])
    parser.add_argument('fixture', type=Path)
    parser.add_argument('--wallet-binary', default='paperclip-wallet')
    parser.add_argument('--kopia', help='Use the Umbrel backup engine for the stopped-volume snapshot')
    args = parser.parse_args()
    os.umask(0o077)
    if args.step == 'create':
        create_wallet(args.fixture.resolve(), args.wallet_binary)
    else:
        sys.exit(0 if check_restore(args.fixture.resolve() / 'data', args.kopia) else 1)
