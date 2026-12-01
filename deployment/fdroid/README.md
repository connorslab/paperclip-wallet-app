# Stage the Android beta for F-Droid

Paperclip's F-Droid feed distributes the same signed APK as GitHub Releases. Its first build is Android 0.2.0 (version code 7) from [v0.10.0-beta.3](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.3). [Add the official repository to F-Droid](https://ark.paperclip-xbt.xyz/fdroid/repo?fingerprint=F75DE5480EE003A815FC51ACF296FBA0FD9E54278EE4BDC6A407A43F66C905CA).

## Stage an update

Use the release Mac with GnuPG, fdroidserver, Android SDK Build Tools and a native JDK. The durable working directory is `~/Library/Application Support/Paperclip F-Droid`. Keep its `config.yml`, app metadata and icons, previous APKs, index history and cache together between releases. Its config points to the separate `index.p12` keystore, alias `paperclip-fdroid`, and reads both passwords from `PAPERCLIP_FDROID_INDEX_PASSWORD`. The staging command retrieves this value from the existing `fdroid-index` Keychain item when needed.

From the wallet checkout, set the new GitHub release tag and download the APK and its signed checksums into a fresh directory. The example uses the first feed release.

```sh
tag=v0.10.0-beta.3
downloads=$(mktemp -d)
gh release download "$tag" --repo connorslab/paperclip-wallet-app --dir "$downloads" \
  --pattern '*.apk' --pattern 'SHA256SUMS' --pattern 'SHA256SUMS.asc'

export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
python3 deployment/fdroid/stage.py check-release "$downloads"
python3 deployment/fdroid/stage.py stage "$downloads"
```

`check-release` verifies the downloaded manifest against the release key in this checkout, the APK checksum, application ID, release build and APK signature against the reviewed Android certificate. `stage` repeats those checks, installs the APK under its version-code filename, updates the app metadata and runs `fdroid update` locally. Each new APK needs a higher version code. Rerunning the current release requires identical bytes. If indexing is interrupted, rerun the same command with the same signed release directory.

Staging verifies the signature on `entry.jar`, the pinned index certificate, the signed digest of `index-v2.json`, the repository URL, the new APK record and the presence of earlier retained APKs. To repeat verification without changing the repository, run the command below. Use `--repo-dir` for a restored copy and `--build-tools` for an alternate native SDK installation.

```sh
python3 deployment/fdroid/stage.py check-index "$downloads"
```

## Publish the staged generation

Use the website's existing host publication process. Copy the verified APKs, icons and public assets first, then the indexes, into a single remote generation. Activate the generation only after checking every referenced file. Exclude `repo/status/`, configuration, private signing files and the rest of the working directory. Verify the signed index and its APK over HTTPS after activation. [Official feed URL](https://ark.paperclip-xbt.xyz/fdroid/repo)

## Recover the index signing identity

The release Mac keeps the index keystore and its encrypted recovery archive, `fdroid-index-v1.pc-signing-backup`, under `~/Library/Application Support/Paperclip Release Signing/fdroid/`. A second encrypted archive is under `~/Paperclip Backups/Release Signing/`. The index credential is the `fdroid-index` account in the `xyz.paperclip.release-signing` login Keychain service. Preserve the established certificate fingerprint when restoring the signing identity. [Release signing and recovery](../signing/README.md)
