"""Determine the minimum native macOS version required by a completed app."""
from pathlib import Path
import re
import subprocess


# 32/64-bit Mach-O and universal binaries in both byte orders.
MACH_MAGIC = {value.to_bytes(4, order) for value in
              (0xfeedface, 0xfeedfacf, 0xcafebabe, 0xcafebabf)
              for order in ('little', 'big')}


def minimum_macos(contents: Path, architecture: str) -> str:
    minimum = (13, 0)  # Native AppKit launcher's deployment target.
    for path in contents.rglob('*'):
        if path.is_symlink() or not path.is_file():
            continue
        with path.open('rb') as stream:
            if stream.read(4) not in MACH_MAGIC:
                continue
        # Swift, Python, extensions, libraries and Tor can target different OSes.
        output = subprocess.check_output(
            ['xcrun', 'vtool', '-arch', architecture, '-show-build', str(path)],
            text=True)
        if 'platform MACOS' in output:
            field = 'minos'
        elif 'LC_VERSION_MIN_MACOSX' in output:
            field = 'version'
        else:
            raise ValueError(f'No {architecture} macOS deployment target for {path.relative_to(contents)}')
        versions = re.findall(rf'^\s*{field}\s+([0-9]+(?:\.[0-9]+)+)\s*$', output, re.MULTILINE)
        if len(versions) != 1:
            raise ValueError(f'Unexpected macOS load commands for {path.relative_to(contents)}')
        minimum = max(minimum, tuple(int(part) for part in versions[0].split('.')))
    return '.'.join(str(part) for part in minimum)
