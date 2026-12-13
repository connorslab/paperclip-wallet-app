# Release signing identities

Created on 2026-11-19 for the first Android and native desktop releases.
Only public certificates and the public release key belong in this directory.
Signing is separate from release acceptance and publication.

## Android

Production application ID: `xyz.paperclip.wallet.android`.
Development builds retain `xyz.paperclip.wallet.android.preview`; installing the
production app does not replace the preview or copy its wallets implicitly.
Use an encrypted wallet export and verified restore to migrate between them.

The app signing certificate is `android-app.pem` (RSA 4096):
`5BD144687BB47A210F8462F8B0FA1D6DB2EBFC06DBE5425A0F63566D4FADE189` (SHA-256).
The separate Play upload certificate is `android-upload.pem` (RSA 4096):
`AB16A0F072F6777B2A5534A19342225FD222F6E69607D923204061C78E362BC1`.

If Google Play is added later, during first Play App Signing enrollment, import the **app** key using Google's
PEPK procedure, and register the separate upload certificate. Direct APKs and
Play-delivered APKs must use the same app signing certificate to permit updates
between channels. The AAB upload signature uses the separate upload key.
Never substitute the development certificate or regenerate an identity for an
update. See [Android app signing](https://developer.android.com/studio/publish/app-signing).

Build native libraries with the release profile for both ABIs, then run Gradle
`assembleRelease`. Sign the initial release APK locally:

```
python3 deployment/signing/sign_android.py \
  --apk /absolute/path/app-release-unsigned.apk \
  --output /absolute/path/new-candidate-directory \
  --sdk /absolute/path/android-sdk --java-home /absolute/path/jdk
```

The script obtains passwords through the local no-prompt Keychain helper, uses
private temporary password files, checks the public identities, signs, verifies
the APK signature and alignment, and signs the checksum manifest. It never
publishes. Keep the exact native/source hashes with each candidate. The script
does not turn a development native library into a release library or certify
payment, restore or upgrade acceptance.

After publishing each signed Android beta on GitHub, stage the same APK for
the official F-Droid feed. [Android beta feed update](../fdroid/README.md)

## Linux and release manifests

Use the Paperclip Holdings LLC key and signing subkey specified in
[the release signing policy](../../RELEASE-SIGNING.md) for new APK and desktop
checksum manifests. The signer uses the configured GnuPG keyring and performs
an independent verification against the public key in the repository root.
The archived `linux-release-public.asc` authenticates historical test manifests.

## Private storage and recovery

On the release Mac, private encrypted keystores and the GnuPG home are under
`~/Library/Application Support/Paperclip Release Signing` (owner-only directory).
Passwords are generic-password items in the login Keychain service
`xyz.paperclip.release-signing`: `android-app`, `android-upload`, `linux-release`,
`macos-developer-id`, and `recovery-bundle`. The helper explicitly disables
interactive authentication; a locked or inaccessible Keychain fails the step.
No passwords or private keys are stored in Git or CI secrets.

`keychain.swift` is the source of the local helper. On a replacement Mac, compile
it with `swiftc deployment/signing/keychain.swift -o /private/path/keychain-helper`
and restrict the executable to its owner. Its `read` and `open` actions return
secrets over stdout: use them only from a process that captures the output.
Do not invoke these actions in a terminal or paste their output into chat.
The helper fails when the Keychain requires user interaction. Do not replace the
current executable or change Keychain access policy as part of an unattended build.

An AES-256-GCM recovery archive contains the encrypted private keys, their
passwords, public certificates, and the GPG revocation certificate. Its random
recovery key is the `recovery-bundle` Keychain item. Authenticated decryption was
verified. An isolated restore also verified both Android certificates and a new
signature made with the restored Linux private key. Two encrypted local copies exist: in the private signing directory and
`~/Paperclip Backups/Release Signing`. These are on the same Mac and are **not**
an independent disaster-recovery backup. The owner must retain an off-device
copy and store its recovery key separately before relying on it for recovery.
Never include this signing archive in a wallet release or support attachment.

## Issuer and account requirements

An encrypted macOS RSA key and verified CSR are prepared locally. An Apple-issued
Developer ID Application certificate and notarization are still required.
The existing iOS distribution certificate does not replace Developer ID.
See [Apple Developer ID](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).

The owner approved a self-signed Authenticode publisher for the Windows
0.2.0, 0.2.1, 0.2.2, 0.2.3 and 0.2.4 GitHub beta installers. Its public certificate has SHA-256 fingerprint
`50584a1e0f5445accb33b3742a7764475cff461daf65d33ad7635d397c866ca8`.
The beta release must include the public certificate, a verified RFC 3161
timestamp, the signed release checksum manifest, and a clear notice that
Windows does not trust this publisher by default and may display a SmartScreen
warning. Verify the downloaded EXE with the pinned leaf and verify the timestamp
chain independently. The current exception ends with 0.2.4.

For the approved beta, run `sign_windows_beta.py` on the signing Mac with the
verified unsigned EXE, its SHA-256 from the build artifact and a new output
path. Keep the filename `Paperclip-Wallet-0.2.4-windows-x64.exe` in separate
input and output directories. The helper retrieves the encrypted PKCS#12
password from the owner's existing Keychain helper, obtains a SHA-256 RFC 3161
timestamp from DigiCert, then verifies the publisher fingerprint and timestamp
chain before writing the final installer.

Windows installers are distributed through GitHub Releases. For later releases,
obtain an Authenticode identity from a publicly trusted Windows signing provider.
[Microsoft Artifact Signing](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart)
supports GitHub-distributed installers and requires publisher identity verification.
