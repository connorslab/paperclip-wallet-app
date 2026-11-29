#!/usr/bin/env python3
"""Sign immutable local candidates; this command does not publish or certify acceptance."""
import argparse
import hashlib
import os
import ssl
from pathlib import Path
import subprocess
import tempfile


def run(arguments, **kwargs):
    result = subprocess.run([str(value) for value in arguments], capture_output=True, **kwargs)
    if result.returncode:
        raise RuntimeError(f'{Path(arguments[0]).name} failed. No release was published.')
    return result.stdout


def certificate_der(data):
    """Compare certificate identities independently of checkout line endings."""
    return ssl.PEM_cert_to_DER_cert(data.decode('ascii').strip())


def sign_manifest(manifest, public_key):
    primary = 'AC121D21CE3BB408763DD608165128AF9E2F3216'
    subkey = 'C286AC4A28045C7BDFDB4EA88DB2EC047CA729C5'
    signature = manifest.with_suffix('.asc')
    # Use the maintainer's GPG keyring and agent. Unattended builds must fail
    # if the release key is unavailable or needs interactive authentication.
    run(['gpg', '--batch', '--no-tty', '--pinentry-mode', 'error', '--local-user', subkey + '!',
         '--armor', '--output', signature, '--detach-sign', manifest], stdin=subprocess.DEVNULL)
    with tempfile.TemporaryDirectory(prefix='pc-verify-', dir='/tmp') as verify:
        gpg = ['gpg', '--homedir', verify, '--batch', '--no-autostart']
        run([*gpg, '--import', public_key])
        status = run([*gpg, '--status-fd', '1', '--verify', signature, manifest])
        signatures = [line.split() for line in status.decode('ascii', errors='replace').splitlines()
                      if line.startswith('[GNUPG:] VALIDSIG ')]
        if len(signatures) != 1 or signatures[0][2] != subkey or signatures[0][-1] != primary:
            raise RuntimeError('Checksum signature does not match the Paperclip release identity.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', required=True, type=Path)
    parser.add_argument('--aab', type=Path, help='Optional upload bundle for a future Play release')
    parser.add_argument('--output', required=True, type=Path)
    parser.add_argument('--signing-home', type=Path, default=Path.home() / 'Library/Application Support/Paperclip Release Signing')
    parser.add_argument('--sdk', required=True, type=Path)
    parser.add_argument('--java-home', required=True, type=Path)
    args = parser.parse_args()
    os.umask(0o077)
    os.environ['JAVA_HOME'] = str(args.java_home.resolve(strict=True))
    if args.output.exists():
        raise RuntimeError('Choose a new candidate directory; never replace signed artifacts.')
    source = Path(__file__).resolve().parent
    tools = args.sdk / 'build-tools/36.0.0'
    # Check identity before producing any signed file. Private keys remain local.
    artifacts = [('apk', 'android-app', 'paperclip-app', args.apk)]
    if args.aab is not None:
        artifacts.append(('aab', 'android-upload', 'paperclip-upload', args.aab))
    for _, account, _, _ in artifacts:
        if certificate_der((args.signing_home / (account + '.pem')).read_bytes()) != certificate_der((source / (account + '.pem')).read_bytes()):
            raise RuntimeError('Signing certificate differs from the reviewed release identity.')
    args.output.mkdir(parents=True, mode=0o700)
    results = {}
    with tempfile.TemporaryDirectory(prefix='.sign-', dir=args.signing_home) as temporary:
        temp = Path(temporary)
        for kind, account, alias, input_file in artifacts:
            secret = run([args.signing_home / 'keychain-helper', 'read', account])
            password_file = temp / (account + '.password')
            password_file.write_bytes(secret)
            keyfile = args.signing_home / (account + '.p12')
            certificate = run([args.java_home / 'bin/keytool', '-exportcert', '-rfc', '-alias', alias, '-keystore', keyfile, '-storepass:file', password_file])
            if certificate_der(certificate) != certificate_der((source / (account + '.pem')).read_bytes()):
                raise RuntimeError('Private keystore does not match the reviewed public certificate.')
            output = args.output / ('Paperclip.' + kind)
            if kind == 'apk':
                aligned = temp / 'aligned.apk'
                run([tools / 'zipalign', '-P', '16', '-f', '4', input_file, aligned])
                # The PKCS12 key uses the store password. Passing the same file
                # again as --key-pass makes apksigner read past its first line.
                run([tools / 'apksigner', 'sign', '--ks', keyfile, '--ks-key-alias', alias, '--ks-pass', 'file:' + str(password_file), '--out', output, aligned])
                result = run([tools / 'apksigner', 'verify', '--verbose', '--print-certs', output])
                run([tools / 'zipalign', '-c', '-P', '16', '4', output])
            else:
                run([args.java_home / 'bin/jarsigner', '-keystore', keyfile, '-storepass:file', password_file, '-keypass:file', password_file, '-sigalg', 'SHA256withRSA', '-digestalg', 'SHA-256', '-signedjar', output, input_file, alias])
                result = run([args.java_home / 'bin/jarsigner', '-verify', output])
                if b'jar verified.' not in result:
                    raise RuntimeError('Bundle signature verification did not succeed.')
            (args.output / (kind + '-signature.txt')).write_bytes(result)
            results[output.name] = hashlib.sha256(output.read_bytes()).hexdigest()
            password_file.unlink()
        (args.output / 'SHA256SUMS').write_text(''.join(f'{digest}  {name}\n' for name, digest in results.items()))
        sign_manifest(args.output / 'SHA256SUMS', source.parents[1] / 'paperclip-release-signing-key.asc')
    print('Candidate and release manifest signatures verified. Candidates are not published.')


if __name__ == '__main__':
    main()
