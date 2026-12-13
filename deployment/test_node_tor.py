from pathlib import Path
import tempfile
import unittest
from node_tor import arguments


class NodeTorTests(unittest.TestCase):
    def test_local_only_proxy_and_private_persistent_directory(self):
        with tempfile.TemporaryDirectory() as folder:
            wallet = Path(folder, 'wallet')
            args = arguments({'BARKD_DATADIR': str(wallet)})
            self.assertEqual(args[args.index('--SocksPort') + 1], '127.0.0.1:9050')
            self.assertIn('reject *', args)
            storage = Path(args[args.index('--DataDirectory') + 1])
            self.assertEqual(storage, Path(folder, 'wallet-tor'))
            self.assertEqual(storage.stat().st_mode & 0o777, 0o700)
            self.assertEqual(list(wallet.iterdir()), [])
            self.assertNotIn('--ControlPort', args)

    def test_upgrade_keeps_tor_and_wallet_state_on_restart(self):
        with tempfile.TemporaryDirectory() as folder:
            wallet = Path(folder, 'wallet')
            (wallet / 'tor').mkdir(parents=True)
            (wallet / 'tor/state').write_text('guards')
            for name in ('auth_token', 'db.sqlite', 'mnemonic', 'unrecognized'):
                (wallet / name).write_text(name)
            before = {p.name: p.stat().st_ino for p in wallet.iterdir() if p.is_file()}
            for _ in range(2):
                arguments({'BARKD_DATADIR': str(wallet)})
                self.assertFalse((wallet / 'tor').exists())
                self.assertEqual(Path(folder, 'wallet-tor/state').read_text(), 'guards')
                self.assertEqual({p.name: p.stat().st_ino for p in wallet.iterdir()}, before)

    def test_conflicting_or_invalid_storage_is_never_replaced(self):
        for name in ('wallet/tor', 'wallet-tor', 'both'):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as folder:
                wallet = Path(folder, 'wallet')
                wallet.mkdir()
                if name == 'both':
                    (wallet / 'tor').mkdir()
                    Path(folder, 'wallet-tor').mkdir()
                else:
                    Path(folder, name).write_text('keep')
                with self.assertRaises(ValueError):
                    arguments({'BARKD_DATADIR': str(wallet)})
                if name == 'both':
                    self.assertTrue((wallet / 'tor').is_dir())
                    self.assertTrue(Path(folder, 'wallet-tor').is_dir())
                else:
                    self.assertEqual(Path(folder, name).read_text(), 'keep')

    def test_external_proxy_has_no_local_side_effects(self):
        self.assertIsNone(arguments({'BARKD_LIGHTNING_TOR_PROXY': 'socks5h://platform:9050', 'BARKD_DATADIR': '/not-created'}))

    def test_symlink_storage_is_rejected(self):
        for name in ('wallet', 'wallet/tor', 'wallet-tor'):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as folder:
                path = Path(folder, name)
                path.parent.mkdir(exist_ok=True)
                path.symlink_to('/tmp')
                with self.assertRaises(ValueError):
                    arguments({'BARKD_DATADIR': str(Path(folder, 'wallet'))})
