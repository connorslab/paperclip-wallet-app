"""Sign the reviewed Windows GitHub beta installer with the owner's beta-only identity."""
import argparse
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path.home() / 'Library/Application Support/Paperclip Release Signing'
PUBLISHER = ROOT / 'windows-beta'
FINGERPRINT = '50584a1e0f5445accb33b3742a7764475cff461daf65d33ad7635d397c866ca8'
CA = '/opt/homebrew/opt/ca-certificates/share/ca-certificates/cacert.pem'
SIGN_TOOL = '/opt/homebrew/bin/osslsigncode'

def sha256(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()

def sign_windows_beta(unsigned, expected, output):
    approved = 'Paperclip-Wallet-0.2.0-windows-x64.exe'
    if unsigned.name != approved or output.name != approved:
        raise ValueError('This signing exception applies only to the 0.2.0 x64 Windows beta installer.')
    if not unsigned.is_file() or sha256(unsigned) != expected:
        raise ValueError('The reviewed unsigned installer checksum does not match.')
    if output.exists() or output.is_symlink():
        raise ValueError('Choose an unused signed installer path.')
    if sha256(PUBLISHER / 'Paperclip-Windows-Beta-Publisher.cer') != FINGERPRINT:
        raise ValueError('Beta publisher mismatch.')
    password = subprocess.check_output([ROOT / 'keychain-helper', 'read', 'windows-beta'])
    with tempfile.TemporaryDirectory(dir=output.parent) as temp:
        stage = Path(temp) / 'signed.exe'
        subprocess.run([SIGN_TOOL, 'sign', '-pkcs12', PUBLISHER / 'publisher.p12',
            '-readpass', '/dev/stdin', '-h', 'sha256', '-n', 'Paperclip Wallet Windows Beta',
            '-i', 'https://github.com/connorslab/paperclip-wallet-app',
            '-ts', 'http://timestamp.digicert.com', '-in', unsigned, '-out', stage],
            input=password + b'\n', check=True, timeout=150)
        result = subprocess.check_output([SIGN_TOOL, 'verify', '-CAfile', PUBLISHER / 'publisher.pem',
            '-TSA-CAfile', CA, '-require-leaf-hash', 'sha256:' + FINGERPRINT, '-in', stage],
            text=True, timeout=150, stderr=subprocess.STDOUT)
        print(result)
        if 'Timestamp Server Signature verification: ok' not in result or 'Signature verification: ok' not in result:
            raise ValueError('The timestamp and Authenticode signature must both verify.')
        if sha256(unsigned) != expected:
            raise ValueError('Unsigned source changed.')
        os.link(stage, output)
        print('Signed EXE SHA-256', sha256(output))

if __name__ == '__main__':
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('unsigned', type=Path)
    parser.add_argument('expected_sha256', help='Checksum from the verified source-build artifact')
    parser.add_argument('signed', type=Path)
    args = parser.parse_args()
    sign_windows_beta(args.unsigned, args.expected_sha256, args.signed)
