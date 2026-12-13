"""Private SOCKS client for the server wallet's CLN/LND onion connections."""
import os
from pathlib import Path
import subprocess


def arguments(env):
    # An explicit platform proxy takes precedence. Never change its route or
    # silently fall back to a direct connection when Tor is unavailable.
    if env.get('BARKD_LIGHTNING_TOR_PROXY'):
        return None
    root = Path(env.get('BARKD_DATADIR', '/data/wallet'))
    # The wallet rejects unrecognized contents before create/restore and
    # cleans up on failure. Keep Tor on the same persistent mount, outside
    # that boundary. The supervisor runs once before either service starts.
    legacy = root / 'tor'
    storage = root.with_name(root.name + '-tor')
    for path in (root, legacy, storage):
        if path.is_symlink():
            raise ValueError('Tor storage must not be a symbolic link')
        if path.exists() and (not path.is_dir() or path.stat().st_uid != os.geteuid()):
            raise ValueError('Expected service-owned storage directory')
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    root.chmod(0o700)
    if legacy.exists():
        if storage.exists():
            raise ValueError('Conflicting Tor directories. Neither was moved.')
        legacy.rename(storage)
    storage.mkdir(mode=0o700, exist_ok=True)
    storage.chmod(0o700)
    return ['tor', '--RunAsDaemon', '0', '--ClientOnly', '1',
            '--DataDirectory', str(storage), '--SocksPort', '127.0.0.1:9050',
            '--SocksPolicy', 'accept 127.0.0.1', '--SocksPolicy', 'reject *',
            '--SafeLogging', '1', '--Log', 'err stdout', '--AvoidDiskWrites', '1']


def start(args, env):
    child = subprocess.Popen(args, stdin=subprocess.DEVNULL)
    env['BARKD_LIGHTNING_TOR_PROXY'] = 'socks5h://127.0.0.1:9050'
    return child
