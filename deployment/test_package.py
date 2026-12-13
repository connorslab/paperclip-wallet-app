import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('packaging', Path(__file__).with_name('package.py'))
packaging = importlib.util.module_from_spec(spec)
spec.loader.exec_module(packaging)


class PackageTest(unittest.TestCase):
    def test_umbrel_optional_indexers_are_scoped_and_independent_of_knots(self):
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            out = root / 'app-data' / 'paperclip-wallet'
            packaging.package('umbrel', image, out, jam_image=image, umbrel_node_app='paulscode-knots-blake2b')
            services = json.loads((out / 'docker-compose.yml').read_text())['services']
            self.assertEqual(services['wallet']['environment']['PAPERCLIP_UMBREL_INDEXERS'], '${APP_PAPERCLIP_INDEXERS:-}')
            self.assertEqual(services['jam-rpc']['environment']['NODE_BITCOIN_IP'], '${APP_KNOTS_BLAKE2B_NODE_IP:-}')
            self.assertEqual(json.loads((out / 'umbrel-app.yml').read_text())['dependencies'], ['paulscode-knots-blake2b'])
            def indexers(app='paperclip-wallet'):
                env = dict(PATH=os.environ['PATH'], UMBREL_ROOT=str(root), EXPORTS_APP_DIR=str(out),
                           EXPORTS_APP_ID='paperclip-wallet', app=app)
                command = 'set -eu; source "$EXPORTS_APP_DIR/exports.sh"; printf %s "${APP_PAPERCLIP_INDEXERS-}"'
                return subprocess.check_output(['bash', '-c', command], env=env).decode()
            self.assertEqual(indexers(), '')
            expected = ['paulscode-fulcrum-pruned', 'paulscode-electrs-pruned', 'kilombino-electrs-pruned']
            for name in expected + ['electrs', 'unrelated-server']:
                path = out.parent / name
                path.mkdir()
                (path / 'docker-compose.yml').touch()
                (path / 'exports.sh').write_text('exit 1')
            self.assertEqual(indexers(), ','.join(expected))
            self.assertEqual(indexers('another-app'), '')
            file = out.parent / expected[0] / 'docker-compose.yml'
            file.unlink()
            file.symlink_to(out / 'docker-compose.yml')
            self.assertEqual(indexers(), ','.join(expected[1:]))

    def test_umbrel_exports_only_its_public_pairing_trust(self):
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        fixture = Path(__file__).resolve().parents[1] / 'bark-rest/src/api/v1/joinblaket/fixtures/pairing-ca.pem'
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            out = root / 'app-data' / 'paperclip-wallet'
            out.parent.mkdir()
            packaging.package('umbrel', image, out, jam_image=image)
            ingress = root / 'lan-ingress'
            ingress.mkdir()
            ca = ingress / 'ca.pem'
            metadata = ingress / 'server-sans.json'
            ca.write_text(fixture.read_text() + '\nignored trailing data\n')
            metadata.write_text(json.dumps({'dns': ['localhost', 'paperclip.local', 'paperclip.local', 'https://other.local'],
                                            'ips': ['127.0.0.1', '192.168.1.4', '010.0.0.1', '224.0.0.1', '999.0.0.1']}))

            def load_exports(target='paperclip-wallet'):
                env = dict(PATH=os.environ['PATH'], UMBREL_ROOT=str(root), EXPORTS_APP_DIR=str(out),
                           EXPORTS_APP_ID='paperclip-wallet', app=target)
                command = 'set -eu; source "$EXPORTS_APP_DIR/exports.sh"; printf "%s\\0%s" "${APP_PAPERCLIP_JARS_PAIRING_HTTPS_ORIGINS-}" "${APP_PAPERCLIP_JARS_PAIRING_CA_PEM-}"'
                return subprocess.check_output(['bash', '-c', command], env=env).decode().split('\0')

            origins, exported_ca = load_exports()
            self.assertEqual(json.loads(origins), ['https://paperclip.local:38180/', 'https://192.168.1.4:38180/'])
            self.assertEqual(exported_ca, fixture.read_text().strip())
            self.assertEqual(load_exports('another-app'), ['', ''])
            metadata.write_text('not-json')
            self.assertEqual(load_exports(), ['[]', ''])
            ca.unlink()
            ca.symlink_to(fixture)
            metadata.write_text('{"dns":["paperclip.local"],"ips":[]}')
            self.assertEqual(load_exports(), ['[]', ''])

    def test_manifest_security_and_backup_contracts(self):
        with tempfile.TemporaryDirectory() as directory:
            # Synthetic reference used only for generator tests, never published.
            image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
            for platform in ('umbrel', 'startos'):
                out = Path(directory) / platform
                packaging.package(platform, image, out, jam_image=image if platform == 'umbrel' else None)
                if platform == 'umbrel':
                    cfg = json.loads((out / 'docker-compose.yml').read_text())
                    service = cfg['services']['wallet']
                    self.assertNotIn('ports', service)
                    self.assertNotIn('PROXY_AUTH_ADD', cfg['services']['app_proxy']['environment'])
                    self.assertNotIn('APP_SEED', service['environment'])
                    self.assertEqual(service['user'], '1000:1000')
                else:
                    cfg = json.loads((out / 'manifest.yaml').read_text())
                    for action in ('create', 'restore'):
                        self.assertEqual(cfg['backup'][action]['mounts']['main'], '/data')
                        self.assertEqual(cfg['backup'][action]['args'][-1], '/data')
                    self.assertEqual(cfg['dependencies'], {}, 'Do not mandate a BTC node package')
                with self.assertRaises(FileExistsError):
                    packaging.package(platform, image, out, jam_image=image if platform == 'umbrel' else None)

    def test_unpinned_image_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                packaging.package('umbrel', 'repo:latest', Path(directory) / 'new')

    def test_umbrel_cannot_silently_omit_its_jars_runtime(self):
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        with tempfile.TemporaryDirectory() as directory:
            for jam in (None, 'example.invalid/jam:latest'):
                out = Path(directory) / 'incomplete'
                with self.assertRaises(ValueError):
                    packaging.package('umbrel', image, out, jam_image=jam)
                self.assertFalse(out.exists(), 'Reject incomplete packages before writing files')

    def test_bundled_jam_has_separate_data_filtered_rpc_and_verified_loopback_tls(self):
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        jam = 'example.invalid/paperclip-jam:test@sha256:' + 'b' * 64
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / 'umbrel'
            packaging.package('umbrel', image, out, jam_image=jam)
            services = json.loads((out / 'docker-compose.yml').read_text())['services']
            wallet, companion, rpc = (services[name] for name in ('wallet', 'jam', 'jam-rpc'))
            self.assertEqual(companion['image'], jam)
            self.assertEqual(rpc['image'], jam)
            self.assertEqual(companion['environment']['JMWALLETD_HOST'], '127.0.0.1')
            self.assertNotIn('JMWALLETD_NO_TLS', companion['environment'])
            self.assertNotIn('network_mode', wallet)
            self.assertNotIn('jam', wallet.get('depends_on', []))
            self.assertEqual(companion['network_mode'], 'service:wallet')
            self.assertEqual(companion['depends_on'], ['wallet', 'jam-rpc'])
            self.assertEqual(companion['entrypoint'][-1], '/usr/local/lib/paperclip/umbrel-jars-start.py')
            self.assertTrue((out / 'hooks/umbrel-jars-start.py').is_file())
            self.assertEqual(wallet['environment']['BARKD_JARS_PAIRING_ONION'], '${APP_HIDDEN_SERVICE:-}')
            for field in ('HTTPS_ORIGINS', 'CA_PEM'):
                key = 'BARKD_JARS_PAIRING_' + field
                self.assertEqual(wallet['environment'][key], '${APP_PAPERCLIP_JARS_PAIRING_' + field + ':-}')
                self.assertFalse(any(key in service.get('environment', {}) for name, service in services.items() if name != 'wallet'))
            self.assertEqual(wallet['environment']['BARKD_JOINBLAKET_URL'], 'https://localhost:28183')
            self.assertIn('${APP_DATA_DIR}/jam-public:/run/paperclip-jam-public:ro', wallet['volumes'])
            self.assertFalse(any('/jam:' in volume or '/jam-rpc:' in volume for volume in wallet['volumes']))
            self.assertFalse(any('NODE_' in key for key in companion['environment']))
            for service in (wallet, companion, rpc):
                self.assertNotIn('ports', service)
                self.assertEqual(service['cap_drop'], ['ALL'])
                self.assertEqual(service['user'], '1000:1000')
            self.assertEqual(services['app_proxy']['environment']['APP_HOST'], 'paperclip-wallet_wallet_1')
            self.assertEqual(services['app_proxy']['environment']['PROXY_AUTH_WHITELIST'], '/api/v1/paired-jars/request')
            self.assertNotIn('PROXY_AUTH_ADD', services['app_proxy']['environment'])
            manifest = json.loads((out / 'umbrel-app.yml').read_text())
            self.assertEqual(manifest['dependencies'], ['kilombino-bitcoin-knots'])
            self.assertEqual(manifest['version'], '0.10.7')
            for volume in ('data', 'jam', 'jam-rpc', 'jam-public'):
                self.assertTrue((out / volume).is_dir())

    def test_rendered_umbrel_services_use_only_their_declared_provider(self):
        compose = ['docker-compose'] if shutil.which('docker-compose') else ['docker', 'compose']
        if not shutil.which(compose[0]):
            self.skipTest('Docker Compose is required to render the package')
        # No engine, registry, real provider or credentials needed for config.
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        with tempfile.TemporaryDirectory() as directory:
            for dependency, prefix, suffix in [('kilombino-bitcoin-knots', 'APP_KILOMBINO_KNOTS', 'NODE_IP'),
                                              ('blake2b-bitcoin-knots', 'APP_BLAKE2B', 'RPC_HOST'),
                                              ('paulscode-knots-blake2b', 'APP_KNOTS_BLAKE2B', 'NODE_IP'),
                                              ('bitcoin', 'APP_BITCOIN', 'NODE_IP')]:
                out = Path(directory) / dependency
                packaging.package('umbrel', image, out, jam_image=image, umbrel_node_app=dependency)
                self.assertEqual(json.loads((out / 'umbrel-app.yml').read_text())['dependencies'], [dependency])
                # Umbrel supplies the app_proxy image in its base Compose file.
                base = out / 'base.json'
                base.write_text(json.dumps({'services': {'app_proxy': {'image': image}}}))
                cmd = compose + ['-p', 'fixture', '-f', str(base), '-f', str(out / 'docker-compose.yml'),
                                 'config', '--format', 'json']
                host = dependency + '_node_1'
                exports = {f'{prefix}_{suffix}': host, f'{prefix}_RPC_PORT': '8332',
                           f'{prefix}_RPC_USER': 'fixture', f'{prefix}_RPC_PASS': 'fixture-opaque-rpc'}
                env = {'PATH': os.environ['PATH'], 'HOME': directory, 'APP_DATA_DIR': str(out),
                       'APP_PASSWORD': 'fixture-app', 'APP_BITCOIN_NODE_IP': 'other',
                       'APP_BLAKE2B_RPC_HOST': 'other', 'APP_KILOMBINO_KNOTS_NODE_IP': 'other'}
                for missing in (None, f'{prefix}_{suffix}', f'{prefix}_RPC_PORT'):
                    inputs = {**env, **exports}
                    if missing:
                        inputs.pop(missing)
                    services = json.loads(subprocess.check_output(cmd, env=inputs))['services']
                    wallet = services['wallet']['environment']
                    self.assertEqual(wallet['PAPERCLIP_NODE_RPC_URL'], '' if missing else f'http://{host}:8332')
                    if missing:
                        continue
                    rpc = services['jam-rpc']['environment']
                    self.assertEqual(rpc['NODE_BITCOIN_IP'], host)
                    self.assertEqual(rpc['NODE_BITCOIN_PORT'], '8332')
                    self.assertEqual(wallet['PAPERCLIP_NODE_RPC_USER'], rpc['NODE_BITCOIN_USER'])
                    self.assertEqual(wallet['PAPERCLIP_NODE_RPC_PASSWORD'], 'fixture-opaque-rpc')
                    self.assertEqual(rpc['NODE_BITCOIN_PASS'], 'fixture-opaque-rpc')
                    for service in ('jam', 'app_proxy'):
                        self.assertNotIn('fixture-opaque-rpc', json.dumps(services[service]))

    @unittest.skipUnless(sys.platform == 'linux' and os.geteuid() == 0, 'Linux root required for Umbrel volume ownership')
    def test_umbrel_hook_upgrades_old_wallet_without_changing_private_contents(self):
        image = 'example.invalid/paperclip:test@sha256:' + 'a' * 64
        with tempfile.TemporaryDirectory() as directory:
            out = Path(directory) / 'package'
            packaging.package('umbrel', image, out, jam_image=image)
            app_data = Path(directory) / 'old wallet'
            (app_data / 'data').mkdir(parents=True)
            saved = app_data / 'data' / 'fixture'
            saved.write_bytes(b'existing wallet')
            saved.chmod(0o600)
            env = {'APP_DATA_DIR': str(app_data), 'PATH': os.environ['PATH']}
            hook = [str(out / 'hooks/pre-start')]
            (app_data / 'jam-public').symlink_to(app_data / 'missing')
            self.assertNotEqual(subprocess.run(hook, env=env, capture_output=True).returncode, 0)
            self.assertFalse((app_data / 'jam').exists())
            (app_data / 'jam-public').unlink()
            for _ in range(2):
                subprocess.run(hook, env=env, check=True)
                for name in ('data', 'jam', 'jam-rpc', 'jam-public'):
                    st = (app_data / name).stat()
                    self.assertEqual((st.st_uid, st.st_gid, st.st_mode & 0o777), (1000, 1000, 0o700))
                self.assertEqual(saved.read_bytes(), b'existing wallet')
                self.assertEqual((saved.stat().st_uid, saved.stat().st_mode & 0o777), (0, 0o600))


if __name__ == '__main__':
    unittest.main()
