# Coordinated Paperclip release

The next major release includes iOS, Android, Umbrel, StartOS and signed Linux,
macOS and Windows desktop packages from one reviewed source revision. The initial Android release is a **direct signed APK download**. Windows distribution is an **MSI or EXE in GitHub Releases only**;
Microsoft Store distribution is excluded. Prepare candidates independently, then publish in one coordinated
release window after every platform meets the acceptance criteria below. Store
review and propagation can finish at different times; do not promise simultaneous
availability to the minute.

The production release version and date are pending. The dated verification
sections identify the builds tested on each platform. Do not reuse an uploaded
build number, rewrite an existing release tag, or replace a published binary in
place.

## StartOS publication checks

1. Confirm that the registry accepted both signed packages for x86-64 and ARM64.
2. Update the Paperclip Wallet card on the [Start9 registry page](https://start9.paperclip-xbt.xyz/) and the StartOS section of the [wallet directory](https://paperclip-xbt.xyz/wallet/). The registry upload leaves the public page unchanged.
3. Open both pages without signing in. Check the package revision and beta number. Follow the release links and verify that both pages point to the same GitHub release and signed downloads.

## Web wallet beta 10, December 13, 2026

[Wallet source](https://github.com/connorslab/paperclip-wallet-app/commit/377c7b6fef91aec6bf233361d9167dbdf0839394) · [Browser tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49169691995) · [Downloads](https://paperclip-xbt.xyz/wallet/)

Setup checks Knots BLAKE2b transaction history before creating a wallet and displays the remaining blocks while the managed index catches up. If historical blocks are missing, the index can try other full peers. Incomplete, stale or wrong-chain history still blocks creation.

For **new wallets only**, the web app displays 12 or 24 numbered words, hides them, then requires all the words in order before saving. Server users need HTTPS or Tor for this step. The desktop launcher uses loopback. **Existing wallets never require seed entry to update.** Retain the full app backup, including Ark and Jars, and finish pending payments and CoinJoins before updating.

All 31 local web checks and six daemon setup cases passed. Two browser runs created and reopened isolated regtest wallets through the real daemon with 12 and 24 words. Checks covered mismatches, cancellation, superseded challenges and restart. These tests used no live funds and did not establish the current sync state of any installed node.

| Platform | Publication and upgrade evidence |
| --- | --- |
| [StartOS 0.10.0:24](https://github.com/connorslab/paperclip-wallet-startos/releases/tag/v0.10.0-beta.10) | Both [native packages](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49169694246) matched the existing package signer. [Upgrades from revisions 22 and 23](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49174855907) passed on x86-64 and ARM64, including encrypted Jars recovery. [Registry publication](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49175670061) succeeded for both. |
| [Umbrel 0.10.7](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.10) | [AMD64 and ARM64 tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49169692594) covered installation, upgrade and stopped-volume recovery. Both [published image indexes](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49172882753) and 49 layers verified anonymously. The public [community catalog](https://github.com/connorslab/paperclip-umbrel-app-store/commit/2272340fe3e653e16abe80b49f1a7110cbada236) manifest and Compose file matched the tested files. |
| [Linux 0.2.4](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.10) | The [amd64 Debian package](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49169691985) matched the reviewed daemon and UI. [Upgrade from 0.2.3 and removal](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49173559139) preserved a test data marker. |
| [Windows 0.2.4](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.10-windows) | The [native build](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49169692006) and [signed upgrade from 0.2.3](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49172174056) passed, including reinstall and removal. The public x64 installer matched the pinned self-signed publisher and the DigiCert timestamp verified. Windows may show a SmartScreen warning. |

The four signed checksum manifests verified against the Paperclip release key. Anonymous downloads of all 36 GitHub assets matched the staged copies. The [wallet directory](https://paperclip-xbt.xyz/wallet/#server) and [Start9 page](https://start9.paperclip-xbt.xyz/) displayed the new versions at 390 and 1280 pixels. Both linked to the same StartOS release, and the installer links returned HTTP 200. Native mobile and macOS releases were unchanged.

## Web wallet beta 9, December 13, 2026

[Shared UI and payment code](https://github.com/connorslab/paperclip-wallet-app/commit/cc9d7c43a1a3096a88aec969f4f8b485d0f77ce6) · [Browser tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49135437062) · [Wallet downloads](https://paperclip-xbt.xyz/wallet/)

The on-chain Send page keeps the recipient and amount alongside the funding summary on wide screens. Use **Choose coins** to spend specific confirmed outputs. Send Max deducts the miner fee from that selection. Review shows the number of inputs, change, fee and total. Pending and immature outputs remain unavailable. Jars accepts Enter to unlock, shows the next maker setup step and compares fees with the order book. Lightning setup separates node details from credentials and certificate settings.

| Platform | Verification |
| --- | --- |
| [StartOS 0.10.0:23](https://github.com/connorslab/paperclip-wallet-startos/releases/tag/v0.10.0-beta.9) | Both [native packages](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49135440921) matched the previous signer. The [upgrade tests](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49140870258) covered revisions 20 and 22 on x86-64 and ARM64, including encrypted Jars recovery. The installed x86-64 upgrade from 20 passed all three health checks. All 30 public web assets matched the reviewed files over trusted HTTPS, and an anonymous wallet lookup returned 401. [Registry submission](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49141742502) succeeded for both architectures. |
| [Linux 0.2.3](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.9) | The [amd64 Debian package](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49137405888) included the reviewed web files and matched the distribution daemon. An [upgrade from the public 0.2.2 installer](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49141536350) and removal preserved a disposable user data marker. |
| [Umbrel 0.10.6](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.9) | [AMD64 and ARM64 tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49136591043) checked the upgrade, node and Jars discovery, and stopped-volume restores. The [published images](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49141706896) matched all four tested image IDs. Anonymous pulls verified both image indexes and 49 layers. The [community catalog](https://github.com/connorslab/paperclip-umbrel-app-store/commit/bd5871134574f76cd303e3a7b15e02426c7f06b1) retained the provider, proxy rules and volume mappings. |
| [Windows 0.2.3](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.9-windows) | The [native build](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49137405955) and [signed upgrade from 0.2.2](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49143214371) passed. A test data marker survived upgrade, reinstall and removal. The [public x64 EXE](https://github.com/connorslab/paperclip-wallet-app/releases/download/v0.10.0-beta.9-windows/Paperclip-Wallet-0.2.3-windows-x64.exe) matched the signed checksums, pinned publisher and verified DigiCert timestamp. Windows does not trust this self-signed beta publisher by default and may show a SmartScreen warning. |

Nine browser suites ran against the static files retrieved from the upgraded StartOS host using simulated wallets. Eight loopback regtest sends covered fixed amounts and Send Max on SegWit and Taproot in the StartOS and Umbrel configurations. The signed transactions used exactly the selected inputs. Wrong-account selections, invalid or insufficient inputs, changed totals and repeated commits were rejected. These checks used no live funds.

## Desktop and server beta 8, December 13, 2026

[Wallet directory](https://paperclip-xbt.xyz/wallet/) · [Wallet source](https://github.com/connorslab/paperclip-wallet-app/commit/1c4a2f404b12c3eafe01de1a7baeae8aca2c62a5)

The on-chain card opens on native SegWit (BIP84) for supported hot wallets. Select Taproot (BIP86) to use existing Taproot funds. The choice stays with the hot wallet in that tab. Switching resets the previous receive QR, address and send draft. It never moves coins. Paired public wallets retain their own address type.

Immature mining rewards appear separately from confirmed funds. The balance shows the range of remaining block waits, with an approximate time based on 144 blocks per day. Each UTXO shows its own first eligible block and flags extended coinbase maturity. Only eligible coins can be selected for Send Max. In the offline staggered-rewards test, synthetic blocks unlocked two rewards 100 blocks apart on each address type. The locked balance fell from 300,000 to 200,000 to zero sats. Run `PAPERCLIP_XBT_MAINNET=1 cargo test -p bark-rest --features web-ui --test extended_rewards` to enable both descriptor types for this temporary wallet fixture.

| Distribution | Verification |
| --- | --- |
| [StartOS 0.10.0:22](https://github.com/connorslab/paperclip-wallet-startos/releases/tag/v0.10.0-beta.8) | Both [signed packages](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49086251052) passed [upgrade from revision 20](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49089691626) with encrypted Jars and bond withdrawal recovery checks. [Registry publication](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49090156974) passed for x86_64 and aarch64. |
| [Umbrel 0.10.5](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.8) | [AMD64 and ARM64 checks](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49086245961) passed. Verified both image indexes, all 49 distinct layers and the [published community store files](https://github.com/connorslab/paperclip-umbrel-app-store/commit/24aec97e4be4623640d8ac441a5b21e1c5e67370). |
| [Linux and Windows 0.2.2](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.8) | The [Debian package](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49086230969) matched the distribution daemon. The [Windows EXE](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49086230882) uses the approved self-signed beta certificate with a verified timestamp. Windows can warn about an untrusted publisher. [Upgrade from 0.2.1 and removal](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49089445705) preserved a data marker on both platforms. |

[Browser checks](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49086230900) passed on rerun after a Krux removal control timed out. The same flow passed three additional local runs. All signed checksum manifests verified, and anonymous installer and package downloads matched. Isolated tests used synthetic transactions and regtest fixtures. No live payments were made. Production acceptance remains separate.

## Umbrel beta 7, December 13, 2026

[Umbrel 0.10.4](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.7) fixed fresh setup when Tor created state in the wallet directory. Update in place without deleting data or forcing wallet creation. Umbrel 0.10.5 and StartOS revision 22 include this fix.

## Desktop and server beta 6, December 13, 2026

The [wallet directory](https://paperclip-xbt.xyz/wallet/) lists the desktop and server releases. The on-chain dashboard, coin and address views, experimental Ark flows, payment review and receipts are shared. Desktop adds a per-wallet **Settings → Node connection** section for Electrum, Fulcrum and Knots RPC. The Jars connection stays separate. Mobile versions are unchanged.

| Distribution | Verification |
| --- | --- |
| [StartOS 0.10.0:20](https://github.com/connorslab/paperclip-wallet-startos/releases/tag/v0.10.0-beta.6) | Both architectures passed native package signature checks and [archived upgrades from revision 18](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49075648799). [Registry publication](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/49076533927) passed. |
| [Umbrel 0.10.3](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.6) | [Community store](https://github.com/connorslab/paperclip-umbrel-app-store/commit/ccc1358cab9c386c131e2415b5a242593a9cbe7d) preserves the Bitcoin provider selection and all data mounts. [AMD64 and ARM64 tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49075224800) covered the integrated Jars stack and stopped-volume restore. Anonymous pulls verified the two published image indexes and all 49 distinct layers. |
| [Linux 0.2.1](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.6) | The [amd64 Debian package](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49076233159) contains the verified distribution daemon. [Upgrade from public 0.2.0 and removal](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49079991908) preserved a test data marker. |
| [Windows 0.2.1](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.6) | The [release-profile installer](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49076743864) has the owner-approved self-signed beta publisher and a verified RFC 3161 timestamp. [Upgrade, reinstall and removal](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49078926192) preserved the test data marker. Windows reports an untrusted root under default policy. |

The [browser suite](https://github.com/connorslab/paperclip-wallet-app/actions/runs/49076233157) includes desktop node editing. Run `python3 scripts/test-desktop-node-daemon.py target/debug` after building both CLIs with the web UI to exercise the authenticated switch, cancellation and offline fallback using an unfunded regtest wallet. This checks a server becoming unavailable during a switch. It requires a running wallet to initiate the change.

These are beta checks. The isolated tests did not send live funds. Production acceptance remains separate.

## Mobile LND connection hotfix, December 1, 2026

iOS 0.2.0 (85) is available to external testers in the Paperclip Beta group. The setup screen distinguishes TLS negotiation and certificate failures from an incorrect REST endpoint or a rejected macaroon. It accepts colon-separated SHA-256 certificate fingerprints and explains which LND access presets cover connection checks and payments. All 147 Swift tests and the native setup UI test passed. An iOS 27.2 simulator verified pinned HTTPS and confirmed that failed TLS checks sent no macaroon. [Public TestFlight](https://testflight.apple.com/join/GJNNFBEj)

Android 0.2.0 (9) is available through Paperclip’s F-Droid repository and as a direct APK. The GitHub APK and the F-Droid APK match the checksum signed with Paperclip’s established release key. All 18 public F-Droid files verified, and applying the signed incremental update to the build 8 catalog produced the published build 9 catalog exactly. [Wallet downloads](https://paperclip-xbt.xyz/wallet/) · [APK and signed checksums](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.5)

F-Droid 2.0.3 offered the update to an existing build 8 installation on Android 16. After installing build 9, the original watch-only wallet opened again, and the installed APK matched the signed GitHub checksum. The signed app rejected an incorrect pin before sending credentials, identified a permission error from the test node, and read node and channel information with a valid configuration.

## Mobile Jars maker and reconnection hotfix, December 1, 2026

iOS 0.2.0 (84) and Android 0.2.0 (8) reconnect the last verified Jars pairing when the wallet is unlocked and Jars opens. Forgetting the connection clears the saved grant. If the host revokes the grant or restarts its Jars service, unlock Jars on the host and pair the phone again. [Public TestFlight](https://testflight.apple.com/join/GJNNFBEj) · [Signed Android release](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.4)

Maker setup shows the minimum and fee together. Hosts that supply the maker nickname let the phone identify its own offer in a fresh order book. Hosts that support the capacity check calculate the eligible amount for the proposed terms before the user starts the maker. In an isolated regtest, a pre-funded wallet produced insufficient, variable and ready results at the expected minimums while the maker stayed idle.

All 143 Swift tests and four iOS UI tests passed. Android passed 17 Jars device checks and a separate pinned HTTPS pairing test. Upgrading the signed Android APK from build 7 preserved a watch-only wallet and its pairing across cold launches. Forget prevented a subsequent connection on both platforms. Apple approved build 84 for the external Paperclip Beta group. Both the APK signer and the public release checksum signature verified against the established Paperclip keys.

F-Droid 2.0.3 updated an existing build 7 installation to build 8 through Paperclip's public repository. The watch-only wallet survived the update and the installed APK matched the GitHub checksum. All 16 public files verified. Applying the signed incremental update to the original build 7 catalog produced the signed build 8 catalog exactly. The wallet downloads page lists the new builds and offers the same verified APK through both Android download paths. [Wallet downloads](https://paperclip-xbt.xyz/wallet/)

Two disposable makers advertised to an isolated regtest directory. Both mobile clients identified the correct public offer from its authenticated nickname and showed the offer as absent in a fresh snapshot containing only the other maker. iOS also dropped the listed status when the snapshot expired. The build 84 Swift client queried a live regtest wallet through both direct pinned HTTPS and a new phone pairing and read the same three capacity results through each.

The signed StartOS 0.10.0:19 candidate includes the new capacity endpoint and maker nickname support. The archived :17-to-:19 upgrade passed on native x86-64 and ARM64. Both preserved the owner credential, encrypted Jars wallet and pending bond-withdrawal record on the same disposable volume. Each architecture passed 36 runtime checks against the packaged companion. The public registry remains on :18. [Signed package tests](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46775466259)

## Android beta updates through F-Droid, December 1, 2026

The wallet downloads page offers Paperclip's signed F-Droid repository as the primary Android channel and the GitHub APK as a direct download. At launch, both served the same 0.2.0 build 7. F-Droid 2.0.3 on Android 16 updated a GitHub installation of build 6 in place. After unlocking build 7, the same watch-only test wallet was still selected. The installed APK matched the signed GitHub release checksum. [Wallet downloads](https://paperclip-xbt.xyz/wallet/) · [Stage and verify the next F-Droid update](fdroid/README.md)

## Mobile fidelity bond hotfix, December 1, 2026

[iOS 0.2.0 (83) on TestFlight](https://testflight.apple.com/join/GJNNFBEj) and the [signed Android 0.2.0 (7) APK](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.3) recognize confirmed ordinary outputs at pairing and refresh. Users can choose eligible outputs from a funded jar, including one below the maker minimum, and review the fixed bond amount, fee and unlock date before submitting. Existing pairings work with the December 1 server releases.

An isolated Knots regtest funded two jars before issuing a new phone grant. The packaged host prepared a bond using the selected coins, returned the same review on retrieval and discarded it without broadcasting. iOS passed 141 Swift tests and three native UI checks. Android passed 127 JVM tests and all 16 Jars and pairing device checks. Android 15 and 16 upgraded build 6 to the signed build 7 in place and cold-launched the wallet. On Android 16 the upgrade retained an app-private test file and the existing camera grant.

## Public beta distribution, December 1, 2026

The table records the original six-platform rollout. The mobile hotfix above supersedes iOS build 82 and Android build 6.

| Platform | Verified public distribution |
| --- | --- |
| iOS | Apple approved 0.2.0 (82) for external testing. App Store Connect showed `IN_BETA_TESTING` for that build in the public Paperclip Beta group. [TestFlight](https://testflight.apple.com/join/GJNNFBEj) |
| Android | The production-signed 0.2.0 (6) APK supports ARM64 and x86-64. An Android 15 emulator upgraded from build 5 and cold-launched build 6. [GitHub release](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.2) |
| Linux | The 0.2.0 amd64 Debian package passed native install, upgrade, removal and browser handoff tests. [Build and validation](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46724929048) |
| Windows | The 0.2.0 x64 EXE passed native install, reinstall and removal with user data preserved. The owner approved a self-signed publisher certificate for this beta. Its Authenticode signature and trusted RFC 3161 timestamp verified. Windows reports an untrusted publisher root by default. [GitHub release and trust notice](https://github.com/connorslab/paperclip-wallet-app/releases/tag/v0.10.0-beta.2) |
| Umbrel | The public community store offers 0.10.2. Both wallet and Jars image indexes and their AMD64 and ARM64 contents were verified through anonymous pulls. [Signed release](https://github.com/connorslab/paperclip-umbrel-app-store/releases/tag/v0.10.0-beta.2) |
| StartOS | The registry offers 0.10.0:18 on x86-64 and ARM64. Both signed packages passed the archived upgrade and encrypted recovery tests from :17. [Registry](https://start9.paperclip-xbt.xyz) · [Signed downloads](https://github.com/connorslab/paperclip-wallet-startos/releases/tag/v0.10.0-beta.2) |
| macOS | Deferred for this public beta. The Apple Silicon candidate passed native wallet and Jars tests on macOS 15 and 26. A future public disk image still requires Developer ID signing and notarization. |

The owner reported successful pairing on their iPhone before the beta rollout.
The GitHub release manifests were signed with the existing Paperclip release
key. Anonymous downloads from each published release matched the signed
SHA-256 values. The [wallet downloads page](https://paperclip-xbt.xyz/wallet/)
lists all six released platforms, including the StartOS registry and both native packages.

## Hosted package acceptance, December 1, 2026

StartOS 0.4.0.4 completed an encrypted system and Paperclip backup before
upgrading the installed x86-64 wallet from 0.10.0:13 to 0.10.0:17. The wallet
UI, Jars HTTPS and restricted RPC all returned to Ready. Ten authenticated
reads passed. The wallet fingerprint and first Ark address matched the values
recorded before the upgrade. Both signed architectures also passed the archived
:13-to-:17 upgrade and encrypted Jars recovery tests. The SDK backup and
restore callbacks recovered all four service volumes in a disposable Linux test.
[Signed package upgrade tests](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46688690551)
[SDK restore test](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46680265541)

A fresh x86-64 StartOS 0.4.0.4 guest installed the signed :17 package,
backed it up to a separate disk, rejected an incorrect backup password, and
restored the package offline after uninstall. A second run restored a wallet
created by the signed Paperclip CLI and an encrypted Jars wallet together.
All four volumes retained their expected contents, owners and modes. The
primary wallet passed its SQLite integrity check and retained its fingerprint.
Jars unlocked, recovered its bond and reconciled an uncertain withdrawal
without a second broadcast.
[Offline recovery](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46693156487)
[Combined wallet and Jars restore](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46696393472)

The upgraded StartOS pairing API advertised both authenticated TLS certificate
fingerprints. iOS Simulator and Android API 35 reached the paired API with a
synthetic invalid grant and correctly received HTTP 401. Both rejected an
unrelated certificate. Android used the advertised LAN IP with its default
resolver and required a test DNS mapping for the mDNS name. This host had no
published Paperclip onion address. Physical QR pairing and payment settlement
on the installed service remain unverified.

The Umbrel 0.10.1 wrapper selects a wallet-capable XBT Knots provider, preserves
the existing wallet directory on upgrade, and waits for descriptor wallet RPC
before starting Jars. An isolated Knots regtest exercised both wallet-disabled
and wallet-enabled configurations through the restricted filter. The enabled
configuration created and listed a watch-only descriptor wallet. On macOS, a
stopped four-volume Kopia restore preserved the main wallet fingerprint, Jars
bond and pending withdrawal. The restored journal prevented a second broadcast.
Both native image jobs passed the wallet-only layout upgrade, bundled Jars
discovery and stopped-volume recovery, then exported the tested images with
their original configuration hashes. [AMD64 and ARM64 image tests](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46689289070)

A disposable stock Umbrel OS 2.0.1 host installed the published 0.10.0
app, created a wallet, made an encrypted native backup and recovered the same
wallet after restore and reboot. Its app manager then upgraded the existing
app to 0.10.1 from a private store using the exact tested AMD64 images. The
wallet fingerprint and owner credential survived. On the new gateway, an
unauthenticated phone API request reached Paperclip and returned its JSON 401.
The owner interface continued to require Umbrel login. The fresh Kilombino
Knots mainnet dependency was still validating pre-activation blocks.

With the installed app pointing to an activated XBT regtest node, the owner
created and reopened an unfunded Jars wallet. A scoped phone grant reached the
wallet through the native Umbrel gateway and received HTTP 401 after revocation.
Umbrel backed up all four candidate volumes to an external encrypted disk.
After a full restore and reboot on the same guest, the original owner
credential worked, the primary wallet fingerprint matched, and the original
Jars password reopened the wallet with identical recovery words. The payment
journal, RPC credential, TLS certificates and private file permissions also
survived. The first backup mount timed out before data replacement. The same
snapshot restored successfully after pausing mainnet header sync in the guest.
The physical Umbrel came back online and reported umbrelOS 2.0.0. Its
Paperclip gateway redirected anonymous owner requests and the phone wallet
lookup to Umbrel login. That phone lookup cannot reach Paperclip on the
installed configuration. The owner dashboard confirmed Paperclip 0.10.0 on
x86-64 and showed backup setup with no configured destination. The exported
public CA matched the fingerprint in the owner's dashboard and verified HTTPS
on both the dashboard and Paperclip ports. The phone route also redirected
over verified HTTPS.

The installed PaulsCode Knots companion 29.5.0.0 had a synchronized mainnet
tip, an active XBT version 2 header and working wallet RPC. It prunes old
blocks and does not advertise a transaction index. Electrs Pruned was also
installed. This host needs the candidate's `bitcoin` dependency variant to
select the existing provider.

The physical host subsequently completed the in-place update from 0.10.0 to
0.10.1. Before the update, the stopped wallet was backed up to the release Mac.
An isolated restore matched every file and directory in the 18-entry inventory,
including contents, Linux ownership and permissions. The native app manager
applied the private x86-64 candidate and selected the existing PaulsCode node.
All three running container images matched their tested configurations. The
original owner credential still worked, and Jars returned an empty wallet list
over verified TLS. The restricted RPC filter reached the synchronized XBT
mainnet provider. Only Paperclip Wallet used the private catalog.

After the update, the physical gateway sent the phone request to Paperclip,
which returned JSON HTTP 401 for an invalid grant. Owner requests continued to
redirect to Umbrel login. iOS Simulator reached both the local hostname and LAN
IP with the verified certificate pin. Android API 35 reached the LAN IP and
required a test DNS mapping for the hostname. Both clients rejected an
unrelated pin. On the installed candidate, the Jars pairing page could not
discover the LAN certificate pin automatically, and the host advertised no
onion endpoint. Physical QR scanning with a real grant remains unverified.

The 0.10.2 Umbrel candidate obtains the local HTTPS certificate from the phone
API route. An isolated candidate daemon returned the independently verified
certificate for the physical Umbrel and both valid certificates for StartOS.
In a separate test, the desktop generated a QR code for an unfunded Jars
wallet with the fingerprint field empty. Both native mobile clients read the
code, verified its certificate, read five jars, saved the connection and
rejected the saved grant after revocation. These tests used Simulator and
emulator clients. The x86-64 and ARM64 packages passed the wallet-only upgrade,
bundled Jars discovery and stopped wallet and Jars restore tests.
[Native package checks](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46714455351)

A disposable Umbrel then upgraded its private 0.10.1 installation to 0.10.2
through the native app manager. The owner credential survived, bundled Jars
listed wallets, and the wallet verified the actual ingress certificate for
both its local hostname and IPv4 address. A separate client outside the guest
verified the same certificate. The guest used Kilombino Knots regtest.

The AMD64 candidate also passed an isolated test with the installed provider's
exact 29.5.0.0 image. With pruning enabled and the transaction index disabled,
the restricted RPC connection created and reloaded a watch-only descriptor
wallet. Paperclip created and reopened an unfunded Jars wallet with the
original password and recovery words. The node accepted a rescan of retained
blocks and returned a pruning error for a rescan that needed discarded blocks.

Paperclip's shared Electrum client negotiated protocol 1.8 with that physical
Electrs server. It verified linked headers, retrieved the XBT tip and completed
the batch history test using public unspendable scripts. The server returned
method-not-found for `mempool.get_info` and omitted package relay from its
advertised features. These results verify the on-chain reads. Funded Ark use
through this Electrum endpoint still lacks the required policy evidence.

On loopback, the candidate's gateway rule also passed with the physical
host's exact umbrelOS 2.0.0 gateway source. A fresh phone grant could read all
five jars without an Umbrel browser cookie. Invalid and revoked grants received
HTTP 401, and the wallet owner routes still required both credentials.
[Umbrel 2.0.0 gateway source](https://github.com/getumbrel/umbrel/blob/9298257b0e904ca8d8270b1702672666343f0b86/packages/umbreld/source/modules/app-gateway/app-gateway.ts)

Two disposable hosted wallets also completed a payment on activated XBT Knots
regtest through the ordinary wallet HTTP API. Preparing the review left the
mempool empty. One commit delivered 25,000 regtest sats and the sender's debit
matched the reviewed total. Both wallets were then recovered to new paths from
an encrypted backup taken before the payment. After syncing the two missed
blocks, their balances and confirmed transaction matched the originals.

The bundled macOS Jars companion and hosted wallet API created a Jars wallet
against the same type of restricted node connection. A selected jar UTXO
funded one bond. The wallet refused an early withdrawal. After chain median
time passed the unlock date on regtest, Knots confirmed the reviewed
whole-bond withdrawal with the expected recipient and mining fee. A
management-only phone grant could read the five jars and could not prepare a
payment. A separate spending grant reopened the same review and submitted it
once. Knots confirmed 21,000 regtest sats to the reviewed recipient and a
282-sat fee. Both grants returned HTTP 401 after revocation.
[Signed StartOS bond funding and withdrawal](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46695660167)

Three independent hosted Jars wallets completed a CoinJoin on activated
regtest. Two makers each funded a fidelity bond and advertised through a
private JoinBlaket directory. The taker's saved review included both makers
and left the mempool empty. A single commit produced the reviewed transaction.
Knots confirmed at least three equal outputs, including 800,000 regtest sats
to the intended recipient.

iOS Simulator and Android emulator each parsed a disposable pairing code and
read all five jars through Umbrel 2.0.1's gateway over an isolated v3 onion
network. Both received the revoked-pairing error after the owner revoked the
grant. The test used the shipping client transports with explicitly configured
SOCKS, a synthetic Jam session and a disposable Umbrel account stub.
Both native clients also paired over pinned HTTPS with a real, unfunded
bundled Jars wallet, read its five empty jars, and rejected the revoked grant.

## Portable payment recovery, December 1, 2026

The iOS simulator and Android emulator each restored a version 3 archive written
by the other app, using a synthetic regtest wallet. The restored records covered
an older warning with no reference, a Lightning node payment and both Bridge
directions. The tests exercised re-export, isolation from another wallet,
wrong-owner rejection and duplicate-send guards. Version 1 and 2 archives remain
readable. A new backup on the original device is needed to include app records
that those formats omitted.

Restoring a payment reference does not submit or authorize a payment. Use a
read-only status check on the original node or wallet. A Bridge receive remains
unresolved until the original node reports the invoice outcome. A Bridge send
distinguishes proof for the recipient from the funding payment. The backup
carries per-swap read tokens where available. Device-only node credentials and
reusable-offer management credentials require separate recovery.

On desktop, StartOS and Umbrel, an older uncertain receipt can recover a
missing hash or transaction ID from the exact original review. The wallet checks
the saved request digest before attaching the reference. A later invoice for the
same offer, amount or recipient cannot establish the outcome of that payment.

The hosted wallet now preserves its payment journals using the platform's
private atomic writer. The native Windows job passed the restart and restored
uncertain-payment checks. The hosted package acceptance section records the
platform restore and chain rescan trials. Final-device settlement remains open.
[Windows recovery verification](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46674887771)

## First-release verification, November 29, 2026

The coordinated release remains on hold. These checks update the November 17
matrix. Installed-device, settlement, recovery and publisher acceptance below
still apply.

| Platform | Latest evidence |
| --- | --- |
| iOS | Native device archive 0.2.0 (80), 135 simulator tests with one skip, and a fresh import, relaunch and address-generation UI test passed. Distribution signing and resolution of the existing App Store review are open. |
| Android | Direct APK verified against the release Android certificate on arm64 and x86_64. An in-place upgrade and cold launch passed. All 56 device tests passed on local API 36 and [CI passed on API 35 and 36](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46289915672). Detached checksum signing with the published release key is pending. |
| StartOS | Both signed 0.10.0:16 archives matched the expected wrapper, wallet source and signer; all archived files were read successfully. Installed host upgrade, backup, restore and phone pairing still require acceptance. [Package build](https://github.com/connorslab/paperclip-wallet-startos/actions/runs/46290004872) |
| Umbrel | Nonpublishing builds exercised the wallet and bundled Jars on AMD64 and ARM64. Installed Umbrel upgrade, restore and phone pairing still require acceptance. [Container verification](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46290757031) |
| Windows | Per-user EXE passed install, upgrade and uninstall with a retained data marker. Public distribution requires a publisher signature and timestamp. [Windows installer verification](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46292785964) |
| macOS | Versioned ARM64 app passed relocation, Jars isolation, crash recovery, strict ad hoc signature verification and a read-only DMG mount. Developer ID signing and notarization remain open. |
| Linux | Initial Debian package installed and upgraded on the build host, but its Nix-built daemon failed to launch in clean Ubuntu. The corrected package uses the optimized Debian-built hosted daemon. Its installation, upgrade and clean Ubuntu 24.04 startup checks passed. Detached release signing remains open. [Clean-system verification](https://github.com/connorslab/paperclip-wallet-app/actions/runs/46294725069) |

## November 17 acceptance summary

The coordinated release is not ready. The table separates completed automated
checks from the required implementation and acceptance work. Results apply to
their recorded revision and environment; the dated sections below record later
checks and their limits.

| Area | Verified in the current test pass | Still required |
| --- | --- | --- |
| iOS | 129 shared Swift tests; six isolated native Keychain recovery cases and two native backup/profile cases; 17 safe UI cases on both regular-phone and open-Duo simulators | Physical signer, camera, accessibility and interrupted/folded payment acceptance; final signed candidate and upgrade |
| Android | 112 JVM tests (four live cases excluded); 52 instrumentation cases across 19 classes on both API 35/36 CI at `2a299374`, including cross-platform backup/profile installation; authenticated CLN/LND reads and pin rejection | Final release identity, signed APK upgrade compatibility and physical/foldable acceptance |
| Shared desktop UI | All 17 existing browser-flow suites plus entropy, transport and QR checks; phone, foldable and desktop widths where each suite defines them | Installed-host and native desktop acceptance; accept multiple-hot-wallet profiles and hardware-funded Ark workflows |
| StartOS/Umbrel | Shared REST checks, authenticated CLN/LND reads; both StartOS candidate architectures built and source/checksums checked | Complete backup/restore, candidate installation, bundled Jam pairing/revocation/Tor and upgrades; matching frozen wrappers |
| Linux/macOS/Windows | Isolated Apple Silicon and Linux daemon authentication, duplicate-instance rejection and crash/restart; macOS bundled Tor/Jars/helper runtime passes 15 relocated isolation cases; Linux bundled Tor/Jars passes TLS/proxy, relocation, frozen-window and Chromium checks; Windows native storage/ownership and bundled Tor/Jars/wallet/window lifecycle pass at `47f2cb77`, including saved-node setup/replacement controller checks | Installed browser/accessibility and bundled-Tor/Jars acceptance; supported OS matrix, signed installers, notarization and clean install/upgrade tests |
| Jars | Reviewed direct/CoinJoin toggle and bond funding/withdrawal clients; pinned signer, API, bond and interrupted-submission checks; encrypted Jam volume restore on a synthetic chain | Live CoinJoin, direct-send and bond-funding/withdrawal acceptance, installed payment-pairing acceptance, live maker and physical QR signer acceptance |
| Payments and recovery | 297 shared wallet tests and 55 mobile Rust tests (one external Electrum case excluded), exact-cost/RBF/unknown-outcome and secondary-account restore checks; native Android-to-iOS and iOS-to-Android encrypted restore on synthetic regtest; unified-signature and Electrum-header checks; 173 protocol and 38 support tests with the explicit Knots script oracle | Live BOLT12/Ark/Bridge settlement, portable app-state recovery/restore and current-source XBT consensus acceptance |

### Open release gates — consolidated 2026-11-17

Use this list for the current release decision. Older dated sections below retain
historical evidence and can describe work that later sections completed. The
coordinated scope is iOS, Android, StartOS, Umbrel, Linux, macOS and Windows.

1. **Finish functional parity.** Accept the shared desktop/server hot-wallet profiles and guided transfers,
   and the shared hardware/QR-funded Ark workflow, including
   boarding and recovery. The desktop/server client is now implemented; installed
   and physical-signer acceptance is still required. Complete the remaining end-to-end review of boarding,
   hardware signing and exit paths. Mobile wallet switching alone does not close
   the desktop profile requirement.
2. **Finish native runtime delivery.** The complete frozen Windows Tor/Jars service
   and owned desktop integration pass native CI at `193ae47`, including the
   packaged window. Owned Tor component checks now pass on all five pinned native targets, including
   explicit SOCKS activation. Read-only native node preflight is implemented and
   verified on macOS, Linux and Windows. Initial private configuration storage is
   implemented, with no replacement of existing connections. Saved-node activation
   through an owned restricted RPC child is implemented and passes macOS source
   and frozen-helper checks plus Linux container checks on both architectures.
   Windows activation/status package run `44258480321` passes.
   Read-only saved-state inspection is implemented and does not imply a live
   connection. Guided initial setup is implemented in AppKit and the shared
   Linux/Windows shell; macOS synthetic-node and relocated package checks pass.
   The saved-node review/change flow is implemented in AppKit and the shared
   Linux/Windows shell, including clean shutdown before editing and a separate
   replacement confirmation. Full Windows package run `44272566190` passes at
   `47f2cb77`, as does Linux/Lightning package run `44272566221`. The actual
   Windows review-dialog interaction passes source CI and the frozen QA runner
   at `965a3c31` (full package run `44303445337`). Complete combined installed Jam/Tor runtime
   acceptance. No external Python or
   separate Kilombino app may be required for the bundled-host promise.
3. **Accept recovery on final candidates.** Mobile encrypted backups now carry
   wallet-bound unresolved payment references across iOS and Android. Restore
   checks the full wallet key and network before installing a profile. Check the
   final builds against version 1, 2 and 3 archives and exercise interruption,
   original-node reconnection and confirmed settlement. An older signed BOLT11
   invoice can identify its payment by hash. Where no exact evidence survives,
   preserve the uncertain outcome and use independent reconciliation. Reconnect
   device-only credentials on the destination. Keep installed full-volume
   restoration and final-device payment acceptance under gates 4 and 5.
4. **Accept the installed server packages.** On both StartOS and Umbrel, verify
   install, restricted CLN/LND RPC access, Tor/TLS, phone pairing and revocation,
   maker ownership, shutdown and restart. Complete full-volume backup/restore,
   chain rescan, upgrades and downgrade/recovery policy for Paperclip and its
   separate Jam data. The synthetic encrypted-Jam restore test is not this gate.
5. **Verify real payment and recovery flows.** Record settlement evidence for
   CLN/LND, BOLT12, Ark, both Bridge directions, Jam direct/CoinJoin sends, maker
   operation and bond funding/matured withdrawal. Exercise on-chain/RBF and
   interrupted or uncertain submissions against the exact saved references.
   Reconcile the existing uncertain Ark test rather than retrying it. The private
   ledger currently reserves or spends 10,110 of the 25,000-sat authorization;
   further authorization is required before exceeding the total.
6. **Accept physical signing and device UX.** Complete physical XBT Krux and
   XBT SeedSigner camera/signing round trips, wallet switching, five Jars paths
   and hardware-funded flows. Verify the full cold-bond CLTV review and signing
   flow on XBT Krux. XBT SeedSigner cold-bond withdrawal is outside the first
   release's supported features. Verify its “not compatible” notice and the
   absence of a withdrawal action for external keys; ordinary SeedSigner sends
   and hosted Jam withdrawals still need their own acceptance.
   Accept real iPhone/Duo and Android/foldable behavior, hinge/orientation changes,
   large text and screen readers. Verify installed desktop default-browser,
   keyboard/accessibility and compact-window behavior on the supported OS matrix.
7. **Close correctness and security acceptance.** Establish current-source XBT
   chain/transaction acceptance. The explicit Knots script suite now passes 173
   protocol tests and 38 support tests, with no exclusions. Historical Bitcoin
   signatures remain covered as rejected XBT authorizations. This closes the
   script-verifier/fixture mismatch, not full-node or final-candidate acceptance. Complete
   final candidate regression and security review of spending, RBF, PSBT/change
   validation, permissions, TLS, storage failure and recovery. Process-crash tests
   do not establish storage power-loss or actual-payment shutdown acceptance.
8. **Finish signed distribution and upgrades.** Verify Android's direct APK release
   identity and upgrade compatibility; produce the final signed iOS candidate.
   Obtain/verify macOS Developer ID and notarization, Windows publisher signing
   and timestamps, and Linux release-key signatures. Define and test supported
   OS/CPU combinations, clean installs, in-place upgrades, failed-update recovery
   and data-preserving uninstall behavior. Publish source/license notices,
   checksums and signing provenance with immutable artifacts. The local Apple
   inventory did not contain Developer ID Application; availability elsewhere
   and other release signing identities remain unverified.
9. **Freeze and coordinate the release.** Select one reviewed revision and version,
   regenerate matching StartOS/Umbrel wrappers and build every final artifact
   from that revision with matching daemon/helper provenance. Re-run acceptance
   on those exact artifacts, complete Apple App Store eligibility and review,
   and coordinate publication only after every gate above passes.

Jars Direct/CoinJoin controls and server-wallet bond funding/withdrawal client
flows are implemented. Their live/installed acceptance remains open; they should
not be reported as entirely missing features. Native macOS/Linux shells, Windows
launcher/storage, ordinary mobile send journals and synthetic Jam restore also
have recorded passing checks, with the limits documented below.

Owner participation will be needed for local StartOS backup authentication and an
approved maintenance window, physical phones/signers, and unavailable release
signing/account access. Existing prohibitions on production restarts and funded
physical-device changes remain in force until the specific work is authorized.

The saved uncertain Ark attempt remains reserved in the private payment ledger.
A failed sender plus an unavailable receiver record does not justify a retry or
release of that reservation. The historical 36-failure Bitcoin-kernel run is superseded for XBT script
acceptance by `just unit-xbt`. The upstream `just unit` verifier remains Bitcoin-only
and is not the XBT release oracle. No candidate was installed or published in this test pass.

The additional support-crate suite passes 136 tests. RPC cookie rotation passes
in direct and SOCKS configurations; the transport tests reject redirects and
check that HTTPS starts with TLS rather than plaintext credentials. Two new Jam
tests terminate a writer without cleanup on either side of the durable submission
boundary. The copied pending journal cannot replay or cancel an uncertain payment.
The local Jam suite passes 45 cases with one container-only case skipped. Both
architectures also pass the bundled Jam CI run at `86c1245`. This does not establish full host-volume backup/restore or power-loss acceptance.

### Shared desktop/server hot-wallet profiles

The shared host now supports explicitly addressed hot-wallet profiles, each with
separate keys, databases, node/Bridge state, signing reviews and submission
receipts. Tabs retain their own selection; saved selections are checked against
the authenticated catalog before any wallet request. Missing profiles never
fall back to the main wallet. Jars keeps its separate host-level authorization.
Public QR accounts belong to the selected hot profile's network and catalog.

Manage wallets offers named profiles and the existing entropy setup flow. Guided
on-chain transfers can fetch an address from another hot profile without switching
the sender, with a destination-network check before address generation. Profile
registration is idempotent and creates no keys. All saved wallets are opened for
background maintenance, and host shutdown waits for their tasks. Main-wallet
creation failure, force cleanup and deletion preserve other profiles. Private
profile markers and daemon locks prevent a managed profile from accidentally
starting as a separate host. Backups must include the complete host data volume,
including `hot-wallets`; profiles are not separate permission boundaries.

Validation covers authenticated native macOS host registration, rename, missing
IDs, disabled mnemonic access, graceful shutdown and restart without creating
keys. Rust tests cover independent state/locks, catalog persistence, alias and
missing-storage rejection, and failed-creation cleanup. Browser fixtures exercise
hot/public selection, remembered sessions, two-tab isolation, late responses,
per-wallet warnings, cross-profile receiving-address lookup and new-wallet setup
at 390/840/1280px. These tests do not
establish funded multi-wallet operation, installed package upgrades, funded cross-profile
transfers or hardware-funded Ark acceptance. Those gates remain open.

### Shared QR-funded Ark boarding

The desktop, StartOS and Umbrel UI now offers Move to my Ark wallet from a QR
account. Its review names both wallets, explains that the receiving hot wallet
controls the Ark funds, and shows funding amount, network fee, recovery reserve,
net Ark amount and total source debit. Native SegWit and Taproot signing use the
same stable-transaction and signature checks as mobile. Watch-only accounts do
not gain spending access; legacy and nested inputs cannot use this boarding path.

Signing purpose, source account, funding transaction, cost, expiry and receiving
wallet are checked before commit. The source inputs and Ark reserve are checked
again. Commit goes through the receiving wallet's durable submission journal and
Ark recovery checkpoint, never the ordinary hardware broadcast route. A lost
reply is uncertain and cannot trigger an automatic resend. The receiving-wallet
shortcut opens pending boards and their funding references. Empty or unavailable
records do not imply that an uncertain payment failed.

Validation: 111 shared REST tests passed (one existing ignored test); seven QR
crypto tests passed; native macOS build and mandatory checks passed. Synthetic
browser cases at 390/840/1280px cover malformed costs, custody review, cancellation,
dedicated signature verification, pending/unknown replies, receiving-wallet
navigation, unavailable/empty recovery states and no replay after reload. Existing
hardware, wallet-race, hot-profile, hot-boarding and submission tests passed.
The phone review was visually inspected. No actual signing device, funds or
production service was used, so live boarding/registration and installed-host
recovery acceptance remain open.

### Hot-wallet entropy choices

Paperclip hot-wallet creation now offers secure system randomness and physical
D6/D12/D20 dice with 12- or 24-word phrases in the shared StartOS/Umbrel/native
desktop UI. Secure random remains the default. The dice derivation and minimum
roll counts match iOS and Android; every supplied roll contributes, up to 1000.
Mobile also retains optional local sensor input mixed with system randomness.
Sensors never substitute for secure system randomness or claim extra entropy.

Desktop creation checks host support before submission and binds the selected
source and phrase length to the review. Its distinct creation route prevents an
older host from ignoring the selection, including during a version change. It
refuses ordinary plaintext LAN dice submission, invalid rolls and ambiguous
retries. Hidden-page and lock transitions
clear the private input. The native daemon rejects malformed choices before it
creates keys. Existing API clients without a selection retain their prior behavior.
The OpenAPI specification and client were regenerated. Shared source changes are
mirrored to the Android branch; installed packages still require a new candidate.

Validation includes matching mobile/Rust dice vectors, invalid-source rejection,
browser flows at 390/840/1280px, native daemon HTTP checks, 112 Swift tests, Android
JVM tests and an ARM64 iOS simulator build. iOS now rejects missing sensor input
instead of silently falling back to system randomness. Android also rejects an
unknown source and clears dice input on backgrounding. Generic Intel simulator
linking exposed the existing ARM64-only Rust library search path; it is not covered
by the successful ARM64 build and remains a native toolchain limitation.
Android, regular-phone and Duo preparation-screen checks verify source switching,
disabled generation without required input, and cancellation without creating seed
words. The test uses the sheet's own scroll view and scrolls toward each control.
Initial harness attempts selected the underlying view on Duo or dismissed the
compact sheet with a downward swipe; both test assumptions were corrected.
The corrected regular-phone test passes. A final Duo harness rerun stalled before
test execution during severe host CPU/memory pressure and was stopped. The earlier
Duo pass remains the available evidence; the final rerun is not counted as a pass.

Android CI at `7940fbd` passed API 35 but failed API 36 during the onboarding
capture: the emulator showed a System UI not-responding dialog. The app main
thread was idle, with no recorded app process exit. That run remains failed.
The later `7c97c3d` run `43981075219` passed Android CI, including both emulator
jobs. Backend run `43981075178` and browser run `43981075345` also passed at that
revision. These results precede the following Jars changes.

### Jars fees, market comparison and unsent review recovery

The Jars overview now separates four tasks: Maker settings, Market fees, Fidelity
bond, and How earning works. iOS opens native navigation pages; Android opens a
focused sheet; the shared desktop UI uses a keyboard-accessible dialog. The long
inline form no longer pushes market comparison and bond setup down the overview.
Maker settings keeps the next required step, expandable checks and review action
together. iOS amount inputs have persistent labels and a separate sats unit.
Fee drafts survive moving between these pages; comparison never changes the offer.
Changing the wallet/session closes the task screen and pending confirmations.
The existing readiness and review requirements remain in place.

Fixed-sat and percentage maker fees now use the pinned JoinBlaket grid on iOS,
Android and the shared desktop/StartOS/Umbrel UI. Percentages include a worked
example and stay exact through the restricted pairing proxy. Unsupported or
mixed fee modes fail before submission. Collapsed setup help explains jar coins,
bond coins, lock dates, backup, public funding traceability and server availability.
Default takers require a bond; funding and withdrawal are still separate gates.

Each client can show a read-only median at the selected comparison amount.
The host compares one lowest supported offer per verified, current bonded maker.
It normalizes relative and fixed fees to sats and excludes mining contributions.
The comparison amount is independent of maker settings, including while the maker
runs. The comparison shows the maker count and fetch time. Stale, missing or malformed
snapshots cannot become a zero median. A refresh does not alter the user's fee.
This is a comparison of advertised fees, not an earnings forecast. The live
packaged watcher and maker have not been exercised in this pass.

The owner desktop UI and independently authorized mobile connections can discard
an unsent Jam review after confirmation. The companion still rejects cancellation
past the durable submission boundary. Restricted management pairings remain
unable to discard reviews and direct the user to the host. Unknown submissions
remain visible; a timeout never automatically repeats a request. Desktop maker
confirmation also rejects a review after the wallet session ends.

Local validation: 115 shared Swift tests; 91 Android JVM tests with four opt-in
live cases skipped; 11 targeted REST tests; 52 Jam companion tests with one
container-only test skipped; native Apple ARM64 simulator compilation; repository
prechecks and type checks. Phone/desktop browser coverage includes percentage
conversion, market states, unchanged fee selection and discard recovery. Synthetic
screenshots were inspected. Five Android API 35 Jars UI cases pass, including
market display and fee preservation. Two regular iPhone simulator cases verify the percentage example, expandable
checks, comparison controls and portrait/landscape bond guidance with network
actions disabled. These checks do not replace live host, physical signer, settlement,
fold transitions or signed-release acceptance.
Bundled Jam CI run `43987338446` at source `dc6b9e4` passes all 53 tests on both
Linux architectures, including the new order book reader in the pinned container.
Backend and full browser CI also pass at `dc6b9e4`; Android CI remains in progress
at this checkpoint. These runs precede the task-screen redesign.

The task-screen redesign passes three regular iPhone simulator UI cases and all
five Android API 35 Jars cases. Checks cover separate destinations, retained fee
drafts, canceled reviews and portrait/landscape bond guidance. Browser Jars tests
pass at 390/1280/1440px, interrupted setup/backup tests at 390/1280px, and the shared
web contract suite passes. Native screenshots were inspected. These are synthetic
checks, not live maker, payment or installed-host acceptance. No physical device,
funded host or published candidate was changed.

### Reviewed direct jar payments

The owner desktop UI and independently authorized mobile Jam connections now have
fixed-amount direct sends from the selected jar. Preparation returns an exact
recipient amount, fee, total debit, expiry and approval before the separate Send
button. All adapters bind the wallet identity, jar, destination, amount and fee
limit, check the saved approval again, and never automatically repeat a commit.
An interrupted response directs the user to saved payment activity. Node acceptance
is displayed as submitted, not confirmed. Unsent reviews can be discarded.

The jar send form now supports both direct and CoinJoin payments. The selected
mode is immutable through review and commit; unsupported servers are rejected
before preparation, and failed CoinJoins never fall back to direct sending.
Existing management-only phone pairings remain unable to prepare, commit or cancel
payments. Explicit spending grants are described below.

### Reviewed CoinJoin jar payments

Companion capability version 2 negotiates a fixed-amount CoinJoin using the pinned
Jam taker. Its final callback captures the signed transaction and always declines
automatic broadcast. The private journal saves those exact bytes; only a separate,
durable commit can broadcast them through the owner's Jam node. The install step
also verifies the taker source hash before enabling this integration.

Each client binds the mode, recipient, jar, amount, wallet identity and total fee
limit. Review shows maker fees, the owner's mining share, maker count and total
debit. CoinJoin transactions are non-RBF. Cancellation retains upstream input
safety reservations; it does not promise immediate reuse. Commit rechecks every
participant's unspent input and renews only the original wallet input leases.
Unknown submissions survive restart and cannot be sent again by another commit.
Preparation has a bounded three-minute window, with client timeouts long enough
to receive the result. Signed transaction bytes never leave the companion.

Validation: 118 Swift tests; 95 Android JVM tests passed with four live cases
skipped; 12 targeted REST tests; six synthetic Android Jars UI cases, including
CoinJoin review and lost-response recovery; regular iPhone toggle/preview test.
Browser direct and CoinJoin send tests pass at 390/1280px. The pinned local Jam
suite passes 64 tests with one container-only case skipped, including the actual
taker final-confirmation method, real XBT-signed fixture transactions, successful
single commit, interrupted commit/reopen and cancellation. Repository checks pass.
Visual inspection caught a retained Android keyboard covering review controls;
review now clears focus and closes the keyboard, and the test uses the actual
bottom-sheet container. Android initially lacked the SDK environment; rerunning with the existing SDK
resolved it. A REST compatibility assertion initially caught an added field in
legacy recovery records; preserving their original shape fixed it.

These are synthetic and local checks. Live CoinJoin/direct settlement, mobile
spending pairing, bond payment flows, installed-host acceptance and signed
packaging remain release gates. No payment, funded-device
installation, production service change or publication occurred in this pass.

Both Linux architectures subsequently passed all 65 companion cases in bundled
Jam CI run `43997362986` at `9031c81`, including the pinned taker source guard.
The follow-up client polish shows explicit preparation/submission progress and
resets the review to its top after leaving a scrolled form. These visual changes
do not alter the tested companion or submission contract.

## Source and artifacts

### Native desktop distribution gate: 2026-11-16

The owner added signed Linux/macOS/Windows releases to the coordinated release.
Reuse the shared StartOS/Umbrel frontend and wallet backend, including Jars,
CLN/LND, Bridge, recovery and QR signing. Do not introduce a reduced desktop fork.
Packaging must preserve private data and expose the local service only on loopback;
local authentication, browser-origin protections and secure launcher handoff remain
required. Bundled Jam must have an explicitly supported lifecycle on each OS;
a Docker prerequisite alone is not accepted as equivalent native packaging.

Required before release:
- Define and build the supported OS/architecture matrix from the frozen revision.
- macOS: Developer ID signed and notarized app/installer, stapled ticket, Gatekeeper
  acceptance on a clean supported Mac and verified in-place upgrades.
- Windows: signed executable and installer using the release publisher identity,
  signature-chain/timestamp verification, clean installation and in-place upgrades.
- Linux: distributable packages for the documented supported systems, release-key
  signatures over artifacts/checksums, and clean-install/upgrade validation.
- Verify daemon startup/shutdown, private file permissions, Tor/TLS, bundled Jam,
  full backup/restore and offline recovery on each OS. Never leave a second maker
  running after an upgrade, restore or launcher restart.
- Verify that uninstall/update preserves wallet data by default, existing keys and
  connection settings are retained, and failed updates can recover safely.
- Include immutable downloads, checksums, source/license notices and signing
  provenance alongside mobile and host-package artifacts. Do not publish until
  these gates and the existing payment/security gates pass.

Signing identities and actual supported OS versions remain to be verified. A
read-only local code-signing inventory on November 17 found Apple Distribution
and Apple Development identities, but no valid Developer ID Application identity.
The existing App Store identity does not satisfy the macOS direct-distribution
gate; see [Apple's certificate types](https://developer.apple.com/help/account/certificates/certificates-overview/).
Identities held elsewhere and installer/notarization credentials remain
unverified; no certificates were created or revoked. No native desktop candidate
has been accepted merely because the shared UI builds.

### Current release blockers and Jars scope: 2026-11-16

The owner requested bundled JoinBlaket hosting in Paperclip's StartOS and Umbrel
packages. A separate Kilombino app must not be required. Desktop Paperclip must
manage all five jars, receiving, fidelity bonds and maker activity itself; mobile
Paperclip pairs with that same hosted wallet. JoinBlaket retains separate keys,
wallet files and backup state from Paperclip's hot wallet. The older remote-Jam
client and proxy are useful foundations, not completion of this requirement.

Before a coordinated release, complete and accept:

- Bundled, pinned JoinBlaket runtime on both server architectures, restricted
  node RPC access, TLS, complete-volume backups, and authenticated mobile pairing.
- Consistent desktop/mobile Jars setup, bond review and funding, maker controls
  and uncertain-action recovery. Creating a bond address must never fund it.
  Bond setup must identify the wallet, amount, unlock date and fees explicitly.
- Payments from Jam, including exact-cost direct-send review, bond withdrawal,
  CoinJoin payment limits and durable recovery, are required before release.
  Bundled hosting, mobile pairing and bond management have priority over optional
  polish. Remote-Jam support alone does not satisfy these requirements.
- Each jar send has a Direct/CoinJoin slider on every platform. Its choice is
  bound to the reviewed intent, fees and recovery record. A failed/unavailable
  CoinJoin must never fall back to a direct transaction without a new review.
- QR signing targets both privkeyio's XBT SeedSigner and Paperclip's XBT Krux.
  It must overlap safely with Jars: deposits from selected hardware
  wallets, all five account paths, and separately verified bond registration,
  certificate and matured-withdrawal support. Never import a cold seed into Jam
  to make a missing hardware flow appear supported. Automated makers still need
  online signing for their active jar coins; cold bonds have a separate role.
- Portable mobile pending-payment and Bridge recovery records; migration,
  interrupted-restore and full backup/restore acceptance on both host platforms.
- Remaining desktop multiple-hot-wallet and hardware/QR-funded Ark workflows;
  physical Krux signing, device accessibility and foldable/Duo acceptance.
- Live CLN/LND, BOLT12, Ark and both Bridge directions, including failed/unknown
  outcome reconciliation. Read-only node probes do not establish settlement.
- One frozen source revision and matching wrappers, final security/regression
  checks, Android APK signing identity, Apple eligibility and signed
  candidates, clean installs and in-place upgrades. Passing builds are insufficient.

Build 73 is a locally installed iPhone test candidate. The StartOS test package
has not been installed; its complete backup is awaiting local authentication.
The latest UI source adds Jars as the fifth primary destination, after Lightning,
and retains Kilojoin recovery under Experimental on mobile. The server bundling,
bond wizard and mobile pairing requirements above remain open.

Desktop Jars remains accessible when a hot, QR or watch-only account is selected.
It identifies the separately authorized Jam wallet and preserves its session when
the main account changes. Only the two fixed JoinBlaket routes bypass the public
account's hot-wallet restriction; hot-wallet sends remain blocked. Browser
fixtures verify receiving into every jar for all three account types, maker
eligibility and uncertain-action handling. These checks do not establish live
Jam connectivity, bond funding or bundled-service acceptance.

The next Jars increment implements reviewed bond-address registration on iOS,
Android and the shared desktop UI. Users select an unlock month, review the Jam
wallet and first-of-month UTC lock date, then generate/share the address. The
operation registers an address only; it cannot fund a bond, start a maker or
broadcast a payment. All adapters reject past/unsupported months, check the
active Jam wallet and avoid automatic replay. Editing the date clears the old
address. Amount/fee review and funding remain in the sending wallet; guided
in-app funding, confirmed bond eligibility and live maker acceptance remain open.

Validation: eight Swift adapter tests, eight Kotlin adapter tests, the Rust UTC
month-boundary test, browser review/cancel/timeout checks at phone and desktop
widths, native iOS portrait/landscape UI tests and Android APK/test-APK compilation
passed. The Android bond layout test has since passed on the emulator, including
the review/cancel/date checks. No live bond was registered or funded.

The Kilombino runtime index was independently fetched from GHCR on 2026-11-16:
`ghcr.io/kilombino/jam-xbt:0.43.0-xbt7@sha256:f6f4a194a6f20ac56949b02f2a92032bad29dc5e466a4938838951a2960a217d`.
Its content hash matches and it contains linux/amd64 and linux/arm64 manifests.
This closes image identification only. The host package still needs separate
Jam data/backups, a restricted RPC filter, verified internal TLS trust, runtime
health, mobile pairing, licensing/source distribution and installation tests.

The unshipped companion now has a hash-guarded extension for reviewed direct sends
and bond funding/withdrawal. Twenty-five tests pass locally and in both AMD64 and
ARM64 Linux containers ([run 43924197397](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43924197397)),
including real pinned Jam signing and HTTP routes against a synthetic chain,
wrong-wallet/session rejection, stale/frozen coins, mutation exclusion and
uncertain-broadcast lookup. The journal records the submission boundary durably
and never replays it. The optional Umbrel generator isolates Jam data, filtered
node credentials and public TLS trust; its three package tests pass. StartOS
bundling, installed host backup/restore, pairing, client flows and live acceptance
remain open. No real funds or production services were touched for these tests.

QR Signer setup and payment instructions name both privkeyio XBT SeedSigner and
Paperclip XBT Krux across the mobile and shared desktop clients. Actual signer
source generates the public test vectors for all five jar paths and bond funding;
seven shared verification tests pass. The verifier also checks Jam's exact CLTV
bond witness, including dates after 2038. On November 28 an isolated XBT Knots
regtest node rejected two Krux-signed withdrawals before maturity and confirmed
both after chain time passed their 2030 and 2040 unlock dates. Paperclip finalized
each signed PSBT. SeedSigner's pinned review parser rejects that script, and
Krux's complete descriptor/review workflow remains unaccepted. Physical camera
round trips and cold-bond registration/certificate delegation remain release gates.

- Freeze one source commit in `connorslab/paperclip-wallet-app`. Record the commit,
  dependency lockfiles, native toolchain versions and CI runs for every artifact.
- Build the Apple archive with the native Apple toolchain and existing signing
  identity. Preserve the production bundle ID, Keychain groups and wallet data.
- Build the release APK with both ARM64 and x86-64 native libraries. Verify its
  page alignment, production application ID and signing certificate. Publish
  its SHA-256 checksum with the signed release manifest.
- On an unfunded device, verify a clean install and an in-place upgrade from a
  lower version code signed with the same production app key. Confirm wallet
  data survives. The development preview uses a separate application ID and
  signing identity. Verify backup and restore for users migrating from preview.
- Build and test Linux AMD64 and ARM64 images. Both platform wrappers must pin the
  same reviewed multi-architecture image digest. Record wrapper commits separately.
  StartOS 0.4 uses `paperclip-wallet-startos`, not the legacy 0.3.5 generator here.
- Publish checksums, immutable image digests and the existing Paperclip release
  signature described in `RELEASE-SIGNING.md`. Native signatures remain required.

## Latest verification: 2026-11-16

The Jars recovery layout now emphasizes the amount, separates mining fee and total
debit, uses compact status badges and groups long references behind labelled
details. Mobile status checks use a full-width primary button; Android has a
stable-height navy sheet with an explicit Done action. Status transitions respect
system motion preferences. The shorter Submitted badge retains the explicit
"Confirmation has not been checked" explanation. Native UI and browser regression
checks preserve unknown outcomes after lookup failures and never resend payments.


Jars now has a separate payment-recovery view in iOS, Android and the shared
StartOS/Umbrel browser UI. It loads this Jam wallet's saved Paperclip payment
records and checks the exact transaction after an uncertain submission. These
operations cannot prepare, commit, cancel or replay a payment. Node observation
is labelled separately from confirmation; a lookup failure retains the saved
unknown outcome. All clients validate wallet, payment ID, known states, jar,
purpose, destination, transaction reference and exact integer amounts. The browser
proxy strips approval digests, inputs and private wallet-identity fields.

This closes the read-only recovery-view increment, not the Jam payment release
gate. Direct/CoinJoin send review, cancellation of unused reviews, bond funding
and withdrawal flows, scoped pairing, host install/backup/restore and live
settlement remain unaccepted. The history requires the Paperclip Jam companion;
a missing companion is an error, never an empty history or a legacy-send fallback.

Validation: ten Swift and ten Kotlin adapter tests, shared Rust contract cases,
three Android Jars emulator tests, iOS simulator recovery and compact-grid tests,
and browser Jars/navigation fixtures passed. The pinned runtime's 25 synthetic
signer/journal/HTTP tests passed. These do not establish live settlement or an
installed StartOS/Umbrel package. No funds or production services were touched.

The shared UI pass extends the amount-first review to mobile Lightning and QR
signer payments, preserves invoice/fee drafts when editing, and keeps confirmation
guards intact. Android receive/signing QR display is capped on wide screens.
Shared card spacing, menu feedback, and server Settings columns are consistent;
server recovery guidance now follows the selected hot or QR account correctly.
Native simulator/emulator checks and mocked browser workflows passed. These are
presentation checks, not installed-host, physical-signer or live-payment acceptance.


- Android CI [43864731284](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43864731284)
  at `76abe02` passed both native architectures and API 35/36 emulator jobs,
  including the selection-metadata and profile-removal regressions. The preceding
  `4882d13` and `768a98e` runs also passed. The earlier intermittent system ANR did not
  recur; its cause remains unconfirmed.
- iOS CI [43859699438](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43859699438)
  at `2c75741` passed Swift/native tests, device and simulator builds, bundle checks
  and UI tests, including the wallet-switch regression.
- Android CI [43872328985](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43872328985)
  at `40a855a` passed both native architectures and the complete API 36 job. The
  corrected storage fixture also passed API 35. That job later failed onboarding
  because a system ANR dialog covered the app. The dialog did not match the app
  label, the app had no recorded process exit, and its main thread was idle. The
  affected system component and root cause remain unknown. Bounded diagnostics
  now classify known system component labels without printing dialog contents.
  Assertions and timeouts are unchanged.
- Android CI [43873204870](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43873204870)
  at `046dcf7` passed native builds and API 36 storage/profile tests, then hit the
  same system ANR obstruction at the first onboarding capture. The complete API 35
  job passed. This API 36 recurrence remains unresolved. These checks do not
  close live, physical-device or distribution gates.
- Android CI [43878107381](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43878107381)
  at `6c4a1d0` passed both native architectures and the complete API 35/36 jobs,
  including deletion failures and alert reset/retry. The system ANR did not recur;
  the new diagnostic categories have not identified its source.
- Shared desktop receive UI now discards an invoice QR when its amount or description
  changes, including edits during a delayed response. The issued invoice remains
  available for status lookup; creating a replacement requires an explicit action.
  All 16 browser workflow suites passed. Focused delayed-response regressions pass
  at StartOS phone width (390) and Umbrel desktop width (1280); neither overflows.
- iOS receive amount/description fields are disabled while a request is running.
  Native Xcode simulator receive/persistence navigation and bundle verification
  passed. That existing test does not exercise a live Lightning invoice.
- Android now invalidates queued or late receive results when leaving the page,
  changing the receive method or editing the invoice amount. The amount field is
  disabled during request creation. A real regtest model regression reproduced
  the queued result returning after navigation; it passes after the fix and
  verifies an explicit new request succeeds. All 19 local API 36 native/model/
  storage/Settings cases pass, plus 81 unit tests (3 opt-in skips). This does not
  establish live Lightning or physical-device acceptance.
- Repository `just checks` passed with the existing local Boost MultiIndex
  compatibility-header configuration. A fresh native cache without that setting
  failed in unchanged `libbitcoinkernel-sys` against Homebrew Boost 1.92. Native
  dependency configuration still needs a reproducible release-toolchain definition;
  the local workaround is not evidence of a clean-machine release build.
- Android CI [43885819059](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43885819059)
  at `95626fa` passed both native architectures and complete API 35/36 emulator
  jobs, including the queued-receive regression. Browser CI
  [43885818832](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43885818832)
  passed for that revision. iOS CI `43885819065` remains queued.
- A fresh read-only inspection of `start.local` found Paperclip `0.10.0:0`, CLN
  and LND running. The installed wallet loads activity and reports the Ark server
  reachable, but its XBT node connection check fails. That installed package still
  exposes the older Ark-only Lightning page. This is not acceptance of the newer
  direct-node candidate, and the backend failure has not been diagnosed anew.
- Current Android and native iOS simulator adapters passed authenticated CLN/LND
  identity, three balance reads, deliberate wrong-pin rejection and reconnection
  against StartOS LAN endpoints. Credentials remained private; no payments or
  service changes were made. The iOS UI test runner initially crashed while
  preparing tests (`XCTWaiter` stalled). A subsequent native Xcode run passed the
  actual connection screens for both nodes: verify, connected indicator and
  balance refresh. The original runner stall remains unexplained; no UI assertion
  or timeout was weakened.
- The current Rust server adapter also passed fresh authenticated CLN/LND LAN
  identity, repeated balances, wrong-pin rejection and reconnection. A separate
  native iOS embedded-Tor probe returned promptly after cancellation, authenticated
  its control connection and reached 30% bootstrap, then failed before contacting
  LND. An independent local controller timed out; the Tor thread remained in its
  event loop. The precise failure remains under investigation. Subsequent cached
  and fresh-cache native simulator runs passed authenticated LND onion identity,
  three balance reads, wrong-pin rejection and reconnection. First reads took
  21 and 107 seconds respectively. A separate injected startup failure recovered
  in the same process and verified HTTPS traffic through Tor; that does not
  reproduce or resolve the original spontaneous timeout.
- Android's native API 36 emulator also passed three authenticated LND onion
  reads, balances, wrong-pin rejection and recovery through embedded Tor. Startup
  took about 7 seconds and the first node read about 8 seconds. This read-only
  opt-in test never opened a wallet session or created an invoice. It does not
  establish physical-device, funded-payment or package acceptance.
- Both CLN and LND passed the Android emulator's LAN adapter checks with a
  test-only DNS address supplied for `start.local`, preserving the HTTPS authority
  and verified certificate pins. Automatic resolution failed with UnknownHost;
  a bare-IP endpoint failed the TLS handshake. Those failures remain recorded.
  The passing fixture is not evidence of automatic LAN discovery on Android.
- All 33 deployment Python unit tests passed using Python 3.13. The separate Linux
  daemon smoke script requires its built container and was not accepted on macOS.
  Linux CI [43891347530](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43891347530)
  at `b00ee675` subsequently passed both AMD64 and ARM64 builds and authenticated
  container/daemon smoke checks with `publish=false`. No image or manifest was
  published. This does not establish an installed StartOS/Umbrel upgrade.
- All 106 Swift policy tests and 70 server adapter/recovery tests passed locally.
  The server's opt-in live test was ignored in that default suite and passed in
  the separate authenticated StartOS run described above.
- Manual desktop balance refresh now reports partial failures instead of claiming
  success. Invalid/negative balances display as unavailable, including the recovery
  summary. A late refresh cannot overwrite the locked status. Browser regressions
  cover failure, explicit recovery, and lock races at phone/tablet/desktop widths.
  All 16 browser workflow suites passed with these changes.

## Acceptance matrix

### Native key binding follow-up: 2026-11-16

Two deterministic, unfunded regtest wallets with the same four-byte Ark fingerprint
reproduced a native mobile session-binding failure. The dispatcher accepted the
other seed for operations on an already-open session, and backup verification
reported the other wallet's valid archive as matching the active wallet.
[BIP32](https://bips.dev/32/#key-identifiers) defines this fingerprint as a short
identifier and explicitly requires implementations to handle collisions.

The shared iOS/Android dispatcher now checks a 256-bit seed commitment retained
only in memory. Backup matching also uses that binding plus the network and wallet
kind. Displayed fingerprints, stored files, backups and ABI contracts are unchanged;
the commitment is never returned by the API. Both collision regressions failed
before the change and pass afterward. Full on-chain descriptor validation still
rejects a backup supplied with the wrong colliding seed. All 31 active native
mobile unit tests pass; one opt-in live Electrum test remains ignored.

This is a local session identity check, not evidence of a remote unauthenticated
attack. It does not complete portable payment/Bridge recovery archives or prove
funded upgrade acceptance. The Android ARM64 native library, app and test APKs
built successfully. Five JNI/native/profile tests passed on the isolated API 36
emulator, including the same collision and preservation of the original session.
The native Apple simulator library and app built successfully, bundle verification
passed, and all five native XCTest cases passed in the isolated test host,
including the collision through FFI. No funded physical device was changed.
`just checks` passed. Device-signing and x86-64 release acceptance remain separate.

### Release gates

A feature is complete only when users can perform the same task with equivalent
validation, recovery and error handling. A shared library or visible menu alone
does not establish parity. Native UI and background scheduling can differ.

| Area | Mobile candidate | Desktop / Umbrel / StartOS candidate | Remaining acceptance |
| --- | --- | --- | --- |
| Ark payments and recovery | Shared engine, durable payment status, cost review | Shared engine, cost review, status UI | Deploy cookie-rotation fix, verify failed receive recovery and both-direction settlement |
| Lightning through Ark | Shared BOLT11/BOLT12 engine and enforced reviewed debit | Same engine, fixed-amount review and debit capability | Verify live against corrected service; keep unknown outcomes from being resent |
| Remote CLN and XBT LND | Both adapters, Tor, TLS, BOLT12, balances and status | Direct-node adapters, private credential storage, reviewed sends and durable status implemented | Live node, container Tor and platform package acceptance pending; see REMOTE-LIGHTNING.md |
| Multiple / hardware / watch-only wallets | Implemented in mobile candidate, visible wallet switcher | Hot/public-account switcher, QR and watch-only pairing, public export/removal, verified signing and durable broadcast journal | Physical Krux round trips, desktop multiple hot profiles, QR-funded Ark boarding and full recovery |
| Paperclip Bridge | Both mobile directions implemented, with separate availability and payment status | Outgoing Ark/CLN/LND funding, incoming node receipt, quote review and recovery history implemented | Live swaps and funded recovery/upgrade acceptance remain |
| JoinBlaket / Jam | Five jars, remote session, receive, reviewed maker controls | Same tasks through authenticated fixed-upstream proxy | Actual Kilombino XBT Jam endpoint, live validation, bond setup and taker flows |
| Existing Kilojoin funds | Recovery UI retained; new rounds rejected before database access | No new Kilojoin entry point | Verify existing-round completion and withdrawal on upgraded wallets |
| Backups / upgrades | Encrypted seed/database backups and scoped mobile wallet state | Complete volume backups | Preserve separate mobile payment/Bridge recovery records, restore tests, update migrations and desktop backup UX |
| UI and accessibility | Phone / Duo / foldable adaptive layout, nested tab histories | Four primary menus, browser history/focus, responsive account switcher | Physical-device and screen-reader checks; see UI-UX-VALIDATION.md for local simulator/emulator/browser evidence |
| Distribution | Apple build 70 remains existing release; Android development builds | Existing packages predate current fixes | Signed candidates, store eligibility, clean-install and update tests |

## Feature audit: 2026-11-15

This audit inspected candidate `8d2fdfc2648ee407c750d3a11689e4436206f810`.
Implementation, local tests and published delivery are separate states. Neither
matching menus nor a passing build establishes live feature parity.

### Source and package alignment

| Surface | Inspected revision | Result |
| --- | --- | --- |
| Shared candidate and Android branch | `8d2fdfc` on both branches | Aligned candidate source |
| Default `main` branch | `69eb582` | 107 commits behind the inspected candidate; no mobile tree |
| Remote iOS release branch | `2dea92b` | 31 commits behind the candidate; local build 70 changes were imported separately into the candidate |
| StartOS 0.4 wrapper | `a396d8cf9dd3150cd42f02d56d0f3737628769cf` | Pins the November 11 image below |
| Umbrel wrapper | `80a91ad5acd3abc764f82d92758b6b7d40e1cd65` | Pins the same image |

Both wrapper manifests pin
`beta-42930294633@sha256:94df29f5c78a4e9319c0d2695831ce35ac0cb9e528092a898a1fc46028d2613b`.
They do not yet deliver the current candidate. This is a manifest inspection,
not a fresh inspection of the running services or App Store/TestFlight state.
The original iOS worktree and its uncommitted changes remain untouched.

### Task-level comparison

“Implemented” below describes the candidate source, not production acceptance.
Standalone desktop, Umbrel and StartOS use the shared browser/server implementation;
the wrappers still require platform-specific configuration and upgrade tests.

| User task | iOS candidate | Android candidate | Shared browser/server candidate |
| --- | --- | --- | --- |
| Send/receive Ark, BOLT11 and BOLT12 through Ark | Implemented | Implemented | Implemented; live receive/recovery still needs verification |
| Review Ark/Lightning total debit | Enforced shared-engine cap | Enforced shared-engine cap | Enforced cap for these two paths |
| Review a hot-wallet on-chain send | Exact PSBT, fee/total, expiry and input checks | Same shared transaction review | Amount-only confirmation; miner fee is additional, without matching reviewed-total enforcement |
| Review boarding cost | Prepared transaction and reviewed breakdown | Same shared review | Generic amount confirmation; detailed fee/recovery review is missing |
| Recover an uncertain send after closing the client | Durable mobile intent/status | Durable mobile intent/status | Hot-wallet warning is tab-scoped; QR broadcast journal is durable |
| Use Send Max | Implemented for supported Ark/on-chain routes | Implemented | REST has drain operations, but the browser has no equivalent reviewed Send Max flow |
| Connect directly to CLN/XBT LND, including BOLT12 | Implemented | Implemented | Direct-node adapters, credential storage and UI missing; existing Lightning UI uses Ark |
| Use Paperclip Bridge in both directions | Implemented | Implemented | Missing browser/server flows |
| Switch multiple hot wallets | Implemented | Implemented | One hot wallet per server |
| Pair/switch/sign with multiple Krux wallets | Implemented | Implemented | Public QR accounts and shared verifier implemented; physical signer round trip pending everywhere |
| Import a watch-only wallet | Implemented | Implemented | Separate watch-only account kind missing |
| Rename/remove/export a public wallet | Implemented | Implemented | Rename implemented; remove/public-export management missing |
| Fund Ark from a QR signer | Implemented | Implemented | Missing browser flow |
| Use five JoinBlaket jars and maker controls | Implemented adapter/UI | Implemented adapter/UI | Implemented adapter/UI; actual service connection unverified |
| Set up fidelity bonds, taker mixing and full Jam jar management | Incomplete | Incomplete | Incomplete |
| Recover previous Kilojoin funds | Recovery paths retained | Recovery paths retained | No equivalent browser recovery workflow; never enable new Kilojoin rounds |
| Create/import and back up wallets | Seed creation/import and encrypted complete backup/restore | Same major tasks | Creation and platform volume backups; matching encrypted import/export/restore UI missing |
| View normal on-chain transaction history | Implemented | Implemented | Hot-wallet records are fetched into technical details, while the normal Activity list renders Ark movements only; QR accounts have their own history |
| Select XBT/sats, hide balances, see cached fiat estimates | Implemented | Implemented | Browser uses sats and lacks matching privacy/display controls |
| Sign/verify address ownership messages | Implemented | Implemented | Implemented for the hot wallet |
| Maintain Ark funds and progress emergency exits | Implemented, subject to mobile scheduling | Implemented, subject to mobile scheduling | Service-side maintenance and exit actions implemented; funded upgrade/recovery acceptance pending |
| Navigate on phone, wide and foldable screens | Simulator-tested adaptive layouts | Open/cover emulator tests, including larger text | Browser tests at phone/tablet/desktop widths; physical accessibility checks pending |

### Newly confirmed release gaps

1. **Exact debit review:** `web/app.js` sends hot on-chain payments directly to
   `onchain/send`. `bark-rest/src/api/v1/onchain.rs` selects a fee rate at execution.
   In contrast, `mobile/rust/src/session.rs` retains the reviewed PSBT and checks
   its amount, total, expiry and inputs before signing. Boarding has a similar
   browser/mobile review gap. Extend the server contracts before adding a visual
   fee estimate; a display-only estimate does not establish parity.
2. **Durable uncertain outcomes:** browser `mutate()` stores its warning in
   `sessionStorage`. A new tab does not inherit that warning. Core payment records
   may survive, but the browser does not reconstruct the same wallet-scoped intent
   and reconciliation gate as mobile. The newer QR broadcast journal does not
   close this gap for hot-wallet operations.
3. **Activity completeness — closed in the candidate follow-up:** normal deposits
   and on-chain sends now have readable Activity cards, alongside Ark movements.
   All / On-chain / Ark filters, confirmation state, honest unknown fees, partial
   failure notices and bounded rendering also cover QR account history. The old
   comparison table above describes the original audit revision. This follow-up
   does not change the versions currently delivered by either platform wrapper.
4. **Packaged JoinBlaket configuration:** the server proxy requires
   `BARKD_JOINBLAKET_URL` and optional Tor/CA settings. Neither inspected wrapper
   supplies those settings. A working jar screen in local fixtures does not mean
   users of either package can connect Kilombino's service through platform setup.
5. **Default-server documentation:** `deployment/PLATFORMS.md` and the legacy
   package generator name `ark.paperclip-xbt.xyz`; the active wrappers inject
   `ark.paperclippool.xyz`. Confirm the intended service and align release docs
   and packaging without overwriting saved connections.

The audit also found and fixed a browser receipt navigation regression:
**View activity** referenced the removed `showView()` function. It now uses
`PaperclipNavigation.show()`. The browser regression verifies the receipt closes,
Activity opens, and the selected menu updates at 390, 800 and 1280 pixels, without
submitting a wallet action.

### Implementation order

First close exact-review and durable-status gaps. Then complete direct
CLN/LND and Bridge on the shared server/browser, followed by multi-wallet,
watch-only, backup and QR boarding workflows. Complete Jam service configuration
and remaining maker/taker tasks before treating that feature as finished. Finally
validate one frozen revision in signed mobile candidates and both platform
packages, including upgrade/restore tests. Do not merge or deploy merely to make
branch names match while these acceptance gaps remain.

## Production-readiness follow-up: 2026-11-15

The requested finish line is production readiness on all four platforms, not
just matching source branches. The original comparison above remains an audit of
its named revision. The following candidate changes supersede specific gaps:

- Exact hot-wallet on-chain review now uses prepare/commit with a retained PSBT,
  wallet binding, expiry, cost and input checks.
- Server boarding now has the same review categories as mobile: net Ark funds,
  recovery reserve, included boarding fee, network fee and total debit. It retains
  and consumes the exact funding transaction. Live funded acceptance is pending.
- Ordinary-send fee replacement, owned-wallet destinations, mobile restore checks,
  health and allowlisted support reports are implemented. See PAYMENT-ASSISTANCE.md
  for the limits; RBF is not a generic retry or a protocol-funding fee bump.
- Android targets API 36 for the candidate. Google requires API 36 or higher for
  phone app submissions from August 31, 2026. Edge-to-edge, supported BackHandler
  navigation and foldable layouts must remain verified after this change.
  [Target requirements](https://developer.android.com/google/play/requirements/target-sdk)
  and [Android 16 behavior changes](https://developer.android.com/about/versions/16/behavior-changes-16).

The direct CLN/LND server and browser candidate now includes TLS/Tor transport,
BOLT11/BOLT12, reviewed sends and durable unknown-payment reconciliation. Local
synthetic-node tests cover both adapters; live node and installed-package acceptance
remain pending. See REMOTE-LIGHTNING.md.

The server hot-wallet candidate now includes durable submission receipts and exact
status recovery across browser restarts, including interrupted on-chain, Ark,
Lightning, withdrawal and recovery operations. Older-server financial submission
fails closed. See PAYMENT-ASSISTANCE.md for the remaining crash-window, archival
and installed-package acceptance limits.

Invoice receipts on iOS, Android and the shared server now require the original
invoice, payment hash and amount to agree. LND settlement also requires its
settled flag, and CLN must return exactly one matching invoice. Android Bridge
checks the receiving node independently of bridge-service availability, and
requires a matching, unpaid node invoice before quoting a receive. An outgoing
bridge status alone cannot establish settlement without valid payment proof.
Synthetic regression checks passed: 40 REST tests, 9 Swift bridge tests and 75
Android unit tests (3 skipped). These checks do not establish live bridge or
installed-package acceptance.

The browser/server public-wallet candidate now supports watch-only accounts,
public descriptor exports and removal from the wallet list. Signing and broadcast
are rejected by the server for watch-only accounts. Removal requires the exact
wallet name and backup acknowledgement, and is blocked while the saved broadcast
has not confirmed. It archives the account instead of deleting the database:
importing the same public account restores address indexes and history. A missing
database is an error, never an invitation to create a fresh address history.
Existing QR accounts retain their signing type when loading the older schema.
Public exports contain no spending keys, but reveal wallet addresses and activity;
the export review explains that privacy consequence.

Synthetic tests cover archive/restore index continuity, missing-database refusal,
watch-only signing refusal, public export, active-account removal and uncertain
broadcast blocking. Browser flows pass at 390 and 1280 pixels. The Android compact
menu smoke test and separate settings test pass on an unfunded API 35 emulator;
the CI test now follows the nested menu routes introduced by the compact layout.

The hot on-chain browser send now offers Send Max. It prepares a single-recipient
drain to an external account, shows the exact recipient amount after miner fees,
and uses the existing retained-transaction approval and durable submission journal.
An amount cannot be combined with Send Max; older servers that do not confirm that
mode are refused. Editing the destination or mode invalidates review, and locking
or switching accounts clears the mode. QR signing wallets use the same unsigned
transaction preparation, with signature
verification and the saved broadcast journal still required. Watch-only accounts
remain unable to prepare or send. Ark Send Max uses the shared mobile engine's
eligible-input calculation, displays recovery reserves and the remaining balance,
and submits the exact reviewed recipient amount with a maximum debit. Changes in
available inputs or cost require a new review; newly arrived funds are not silently
included. Synthetic server tests verify a public-wallet drain creates no signature
or spend, while browser tests cover exact amounts, old-server refusal, altered
quotes, edited forms and cleanup at phone, foldable and desktop widths.

Current native read-only acceptance covers CLN and LND with the Android Kotlin
adapter, the shared server adapter, and the newly built iOS simulator app. Each
passed repeated identity/balance reads, deliberate wrong-pin rejection and recovery.
The iOS connection UI also passed its live CLN/LND verify-and-refresh test after an
initial test-runner crash before execution. No payment was made. Android CI passed
both native architectures and API 35/36 emulator checks. The Linux image
workflow now defaults to build-only validation; publishing beta images requires
its explicit `publish` option.

The broader gaps remain open: Bridge browser flows, full server wallet management and recovery,
Jam service acceptance, payment requests, portable contacts/labels and restricted
receive-only credentials. Public signing identities, coherent release versions,
physical signer tests, funded recovery and both host upgrade paths remain release
gates. Existing uploaded build 70 is not replaced by these source changes.

## Live verification and budget

Use the existing authenticated LND and CLN on StartOS. Preserve TLS verification
and imported credentials. Record identity, network, balances, invoice/offer chain,
amount, fee cap, payment hash and terminal status without secrets or preimages in
logs. Test network interruption, retry after a failed connection, foreground /
background transitions and recovery of an uncertain payment.

The authorized total is **25,000 sats**, including routing fees and Ark recovery
costs. The private ledger currently conservatively reserves **10,110 sats**. A
100-sat CLN-to-LND BOLT12 transfer settled. LND has no spendable funds after channel
reserves. The 10,000-sat CLN-to-Ark attempt failed at the sender, with no receiver
settlement; Ark fee accounting remains unresolved. Do not release its reservation
or submit a replacement based on a timeout or missing receive record alone.

No production service is restarted by this checklist. Deployment timing and any
required service interruption must respect the existing no-restart constraint.

## Release sequence

1. Complete the acceptance matrix and record actual evidence, including physical
   device and both server-platform update tests. Choose the public version.
2. Build immutable candidates from the source freeze; validate signatures,
   checksums, wallet preservation and restore procedures. Do not downgrade a wallet
   database that a newer build has migrated.
3. Submit Apple for review with manual release.
4. Stage the signed APK, both server wrapper updates and the desktop installers
   with matching release notes, checksums and provenance. Publish after all
   seven platforms pass acceptance.
5. Release the approved versions within the coordinated window. Verify each store
   listing/download, package digest and post-upgrade health. If a platform fails,
   report that clearly instead of declaring full parity or a completed release.

## Bridge service status and build evidence: 2026-11-15

The mobile candidate adds a compact bridge-service indicator to the Ark and node
entry points, outgoing and incoming bridge forms, and their activity/connection
screens. Availability is checked separately for XBT-to-BTC and BTC-to-XBT. Live
requires a valid `open: true` response; `open: false` is Paused. A combined entry
shows Limited when only one direction is open. Transport, TLS, malformed-response
and authentication errors are Status unknown, not proof of an outage or settlement.
Visible foreground screens refresh at most once per direction per 30 seconds;
observations older than 90 seconds cannot remain Live. Changing bridge access
clears observations. Checks use the existing fixed HTTPS service and never create
quotes, invoices or payment attempts. Payment recovery remains independent.

Both public availability endpoints returned HTTP 200 and `open: true` during the
read-only check. The iOS simulator showed Live on both direction screens, and the
entry/send/receive navigation test passed. Swift bridge tests passed (10 tests),
and Android unit tests passed (77 executed, three live opt-in tests skipped).
The Android status-label layout test also passed at 2× text size on an unfunded
API 35 emulator, and release lint completed without errors. The bridge headers
now use a short explanation instead of repeating the page title in a large banner.
Browser Bridge flows remain a parity gap; add the same directional status contract
when those flows are implemented rather than showing an unsupported bridge menu.

Linux build-only run `43807411593` passed AMD64 and ARM64 container checks at
`2fa221e`; publication was skipped. This verifies that revision, not the subsequent
Send Max changes or a deployed Umbrel/StartOS upgrade. Android run `43806295576`
passed ARM64/x86-64 builds and API 35/36 emulator checks at `c3c9738`. Re-run the
candidate matrix after the final source freeze.

## Server Bridge foundation: 2026-11-15

The authenticated server API now retains public-service quotes for both Bridge
directions. It verifies signed mainnet BOLT11 invoices, required XBT identity,
the shared payment hash, exact recipient and funding amounts, conversion fields,
and both invoice deadlines. Quote files use the full wallet identity and private,
atomic storage. A repeated request returns the original saved quote, including
after expiry or restart; it cannot silently replace a possibly funded invoice.
Status tokens and settlement preimages are not returned to the browser. A remote
`settled` string alone is insufficient: a matching preimage must verify first.

The client permits only the fixed HTTPS bridge origin, system TLS validation,
bounded responses and deadlines, and no redirects or automatic retries. Public
proof-of-work is bounded and yields to cancellation. These endpoints create no
wallet payments or node invoices. Browser funding/review, receiving-node receipt
reconciliation and the complete browser UI remain required before claiming
Bridge parity. No unsupported Bridge menu has been exposed.

Synthetic REST tests passed: 54 executed and one live opt-in test ignored. Ten
Bridge checks cover quote tampering, networks, expiry, settlement proof,
availability decoding, bounded responses, private persistence, symlinks,
authentication, and duplicate quote recovery. These tests made no live payments
and do not establish successful production swaps.

## Android Bridge navigation: 2026-11-15

Android now separates Bridge entry, conversion review, payment detail, activity
and connection settings. All saved records are accessible in pages of ten.
Selecting history clears in-memory funding approvals; a historical quote cannot
restore authorization to send. Incoming or expired quotes do not offer a funding
action, and expired incoming invoices are not presented as payable QR codes.
Wide screens place direction choices side by side; large text uses stacked rows.
The live-service indicator remains separate from the payment result on each page.

Two UI-only navigation tests passed on API 35, and the final layout and the
Android unit suite passed on API 36 with 16 KB memory pages. The final wide-screen
and 2× text screenshots were inspected. The tests use synthetic callbacks and
never fund a payment. Release lint passed with no errors, and all 77 executed
Android unit tests passed (three live opt-in tests skipped). The full native wallet screen flow also passed on the local
API 36 emulator after an initial startup wait timed out.

Linux build-only run `43812021957` passed AMD64 and ARM64 at `4dde5dd`, with
publication skipped. Server regression run `43813156807` passed at `87ccf5d`.
Android run `43811981065` passed both native architectures and API 35; its first
API 36 run timed out while identifying the onboarding screenshot window. The
failed job was rerun without weakening the capture check. Its final result and
the next candidate's complete matrix must be checked before release.


## Browser Bridge receive and exact node receipt: 2026-11-15

The shared StartOS/Umbrel browser app now receives XBT into a saved CLN or LND
node through the Bridge. The entry, conversion review and activity pages show
a compact BTC-to-XBT availability indicator. A fresh availability check precedes
node invoice creation. Users review the XBT receive amount and BTC funding amount
before they reveal the BTC invoice. Expired invoices cannot be shared. History
uses pages of ten, and an interrupted quote can resume from the saved node invoice.
No browser route in this change sends or automatically retries a payment.

The server binds an incoming quote to the saved receiving node, signed invoice,
payment hash and exact amount. Bridge settlement proof alone cannot mark a receive
successful. Status checks read the receiving node independently of Bridge status;
an exact settled node receipt can succeed during a Bridge outage. That receipt
survives restart. Older records with Bridge proof need a verified node receipt
before they can claim receipt. The browser clears invoice and amount details on
lock or wallet change and ignores delayed responses from an old session.

Synthetic REST tests passed: 57 executed and one live opt-in test ignored. Browser
checks passed for both hosts and both node adapters at 390, 840 and 1280 pixels.
They cover conversion mismatch, explicit BTC sharing, stale/malformed availability,
a paused service, Bridge proof without node receipt, receipt during a Bridge outage,
history reload, expiry, interrupted quote recovery and locking during a request.
Existing navigation, wallet-race, CLN/LND, setup, QR and transport checks also passed.
The compact and desktop review screenshots were inspected. These tests use no
live payments and do not establish a successful production swap. Outgoing browser
Bridge funding and live service acceptance remain release gates.

The API specification/client generation and `just checks` passed. The earlier
Android run `43811981065` now passes both native architectures and API 35/36;
the API 36 rerun used the unchanged onboarding check. This does not verify later
candidate revisions or a physical-device upgrade.

## Mobile Bridge review lifetime: 2026-11-16

The iOS and Android candidates now invalidate unsubmitted Bridge reviews when
the app locks or the Bridge screen closes. A delayed network response cannot
restore funding approval. Android captures the review session before it waits
for the shared payment gate, and publishes fee approval only after it saves the
quote. Both implementations recheck that session immediately before they record
submission intent. Once an attempt is journaled, locking does not discard its
result or automatically submit another payment. iOS also rejects a review whose
wall-clock age is negative.

Matching asynchronous tests cover delayed responses, a lock during the final
node check, queued reviews and reviews from another screen. The 14 selected Swift
tests passed. Android unit tests passed: 81 executed, three live opt-in tests
skipped. The Android ARM64 debug build and release lint passed, with no lint
errors. `just checks` passed. No live payment was made for these tests.

Repeated iPhone simulator navigation exposed a long SwiftUI destination-update
stall in the existing Bridge entry flow. The Bridge menu now owns its nested
navigation state independently of the node dashboard. Two consecutive tests pass
through send, Back, receive and rotation, including a 30-second navigation limit.
The opened Duo simulator also passed Bridge navigation and the strengthened
Lightning layout check. These are synthetic UI checks, not physical-device or
funded payment acceptance; capture details are in `UI-UX-VALIDATION.md`.

Previous candidate CI is complete: browser run `43818026894` and Lightning
regression run `43818026844` passed at `a7439f1`. Android run `43815916922` passed
both native architectures and API 35/36 at `fd966a6`. Linux build-only run
`43815931641` passed AMD64 and ARM64 at that revision; publication was skipped.
These results are not production upgrades or acceptance of later source changes.

Linux build-only run `43825088026` passed AMD64 and ARM64 at `a7439f1`, including
the latest server Bridge receive changes. The publishing job was skipped.

## Browser Bridge outgoing node payments: 2026-11-16

The shared desktop/StartOS/Umbrel candidate now has an outgoing conversion flow
for BTC BOLT11 invoices funded by the saved XBT CLN or LND node. Separate entry,
review and paginated activity pages show direction-specific live availability.
The review distinguishes the BTC recipient amount, XBT funding, routing fee cap
and maximum XBT total. Node funding alone never displays BTC settlement success.

The backend reuses the node's durable send journal and consumes an exact review
once. Quote expiry is rechecked after the final asynchronous node preflight.
Interrupted funding stays visible after reload/restart and cannot be replayed.
Only a journal check proving that preflight never submitted can permit a fresh
review. Delayed browser responses cannot restore approval after lock, navigation
or a visibility change. Waiting `offered` quotes remain reviewable, matching the
existing mobile Bridge state mapping.

Validation passed: 63 REST unit tests (one live opt-in test skipped), all 19
browser regression scripts, API/client regeneration and `just checks`. New browser
checks cover both hosts and both node adapters at 390, 840 and 1280 pixels,
including expiry during review, lost responses, restart recovery, changed amounts,
lock/navigation cancellation and the distinction between funding and settlement.
Synthetic TLS node tests cover exact fee enforcement, changed quote terms, a
failed durable write, expiry during node preflight and no replay after restart.
Compact and wide screenshots were inspected. This implementation is not a live
swap, deployment or funded upgrade acceptance. Outgoing **Ark** funding in the browser, live Bridge tests,
container/platform acceptance, device recovery, signing and the other open matrix
gates remain unfinished. No live funds were used for this change.

Android CI run `43829075539` passed both native architectures and API 35/36 at
`47ec7dc`. This verifies the preceding mobile review-lifetime/navigation revision,
not a physical-device upgrade or the newer browser Bridge changes.


## Browser Bridge Ark funding: 2026-11-16

The shared browser/server candidate now funds outgoing BTC conversions from Ark,
as well as the existing CLN/LND node sources. Users choose the source explicitly.
Ark works without a saved node when the server supports Lightning and enforced
debit limits. Review includes whole-satoshi funding, fees and recovery reserves,
and the maximum total debit. Both conversion directions are presented as separate
choices with direction-specific availability indicators.

The server retains the quote and a single-use, wallet-bound review. It checks
expiry before dispatch and again in the shared engine's final submission callback,
after asynchronous input and fee preflight. The engine enforces the reviewed debit
cap. The existing wallet submission journal prevents duplicate dispatch and blocks
another wallet action while a result is uncertain. A status check closes an unseen
submission ID before reporting it unsubmitted, so a delayed request cannot spend
later. An initiated payment with no current engine checkpoint remains unknown;
it is never treated as safe to repeat. Recovery phases stay visible, and Ark
funding proof remains separate from verified BTC settlement.

Local validation passed: 70 REST unit tests (one live opt-in test skipped), 27
wallet Lightning tests, 27 mobile-engine tests (one opt-in test skipped), and all
19 browser regression scripts. `just checks` also passed. The outgoing
browser tests cover both funding sources, both platform skins, phone/desktop
widths, Ark without a saved node, changed totals, expiration, cancellation, lost
responses, reload recovery and session/navigation changes. The compact and wide
screenshots were inspected. Public API/client regeneration was completed; these
Bridge routes remain internal web-ui routes. No live funds were used.

This closes the browser Ark-funding implementation gap, not live swap acceptance.
Funded failure recovery, both-direction live settlement, actual package upgrades,
physical device/signer tests, full backups, the remaining wallet/Jam tasks and
release identity/signing gates are still open. Previous revision `26ce04d` passed
browser CI `43832426585` and Lightning regression `43832426691`. Its Linux build-only
run `43832451307` passed AMD64 and ARM64, with manifest publication skipped.


The shared engine also now compares the signed invoice and any explicitly supplied
amount against an existing Lightning checkpoint before a caller can resume it.
The regression uses a different signed invoice with the same payment hash, then a
changed amount. Both are rejected before the submission callback or drive; the
original checkpoint and locked funds remain available for recovery. This shared
Rust guard applies to mobile and server builds without changing the FFI contract.
New mobile artifacts must include it before release; existing installed builds
have not been changed.

At `f8bcbb0`, the local native Apple simulator Rust build, Xcode app link and bundle
verification passed, including Tor framework metadata and signatures. Browser CI
`43837023562` passed. Android run `43837023567`, Lightning regression run
`43837023612`, Linux build-only run `43837079138` and iOS run `43837081855` were
still running when recorded. Linux publication is disabled. These are candidate
checks, not physical-device installs or release acceptance.

## Mobile restore retry: 2026-11-16

The shared iOS/Android engine now removes staging files when restore rejects an
archive. Previously, a rejected database left a fixed staging directory that
blocked a corrected retry. Restore now uses a unique private sibling directory
with automatic cleanup. Older interrupted staging data is preserved, and an
existing wallet destination still cannot be restored over.

A new regression first reproduced the failure, then passed for damaged databases,
wrong keys, wrong networks, a corrected retry and preservation of older staging
data. All 28 mobile-engine tests passed (one live opt-in test skipped), and
`just checks` passed. No production wallet or physical device was changed. This
fix does not close funded backup/restore or platform-upgrade acceptance.

The local iPhone simulator build at `a18742b` also passed native Rust compilation,
Xcode linking and bundle verification. Its unfunded persistence UI test verified
seed import, wallet switching, receive-address continuity after relaunch and the
wallet security page. The first run exposed an outdated test route after Settings
was condensed; the test now enters Security & recovery before Wallet security.
The corrected test passed. Server Lightning CI `43837023612` passed at `f8bcbb0`.
Later CI builds remain separate evidence and must be checked before release.

## Mobile export retry: 2026-11-16

The shared iOS/Android backup exporter now uses a unique private directory for
each SQLite snapshot. An older interrupted `snapshot.sqlite` no longer blocks
all later exports, and remains untouched for recovery. Temporary files from the
current attempt are cleaned on success or error.

The regression reproduced the old export refusal, then verified export with a
leftover snapshot, preservation of that file, cleanup of the new snapshot and
receive-address continuity after restoring the new archive. All 29 mobile-engine
tests passed (one live opt-in test skipped), and `just checks` passed.

Android CI `43837023567` passed both native architectures and API 35/36 at
`f8bcbb0`. This confirms the Ark Bridge/shared invoice guard revision, not the
later restore/export changes or a physical-device upgrade.

### Backup scope still needs completion

The current mobile archive contains the seed, network and native SQLite snapshot.
It does not include separate app recovery records. Android keeps its wallet-scoped
pending-payment warning in `wallet-pending` in SecureStore; both mobile apps keep
Bridge quote/history state outside the native database. The iOS archive exporter
and Android exporter currently serialize only the native snapshot and seed data.
A successful SQLite restore therefore does not establish complete recovery of an
uncertain app submission or Bridge conversion.

Before release, define and test a versioned, cross-platform recovery envelope for
these records, bound to the restored wallet's identity. Preserve unknown outcomes
and original payment references without turning saved reviews into new spending
approval. Import must never automatically repeat a payment. Test old archives,
wrong-wallet records, interrupted import and status recovery after restoration.
Node credentials intentionally stored only on-device require a separate policy;
do not silently add them to portable backups. This gap remains open alongside
funded recovery and platform upgrade/restore acceptance.

## Restore validation before wallet changes: 2026-11-16

Android now decrypts and validates an archive before closing the active wallet.
Both mobile adapters run the shared temporary database restore validator before
profile installation. A bad key, unsupported archive, duplicate wallet or damaged
database therefore cannot discard Android's current native session as part of
preflight. Later storage/installation failures still require separate recovery
handling; this does not make import atomic across every storage failure.

Validation passed: 81 Android unit tests (three opt-in tests skipped), native ARM64
build, APK/test APK assembly, and two AssistanceNativeTest cases on an unfunded
API 35 emulator. The new case calls JNI directly after rejected restores, so an
automatic reopen cannot conceal a closed session. It covers wrong keys, duplicate
wallets and damaged databases, while preserving wallet selection. The native iOS
simulator app compiles and its bundle verifies; the new Swift preflight path has
not yet been exercised through Files on a physical device. `just checks` passed.

Linux build-only CI `43837079138` passed AMD64 and ARM64 at `f8bcbb0`; the manifest
publishing job was skipped. iOS CI `43837081855` failed in the Lightning screen's
SwiftUI type checking during the unsigned device build. Its Rust device/simulator
and Swift unit-test jobs passed. The compiler failure remains a release gate until
the smaller-view follow-up passes that CI toolchain.

The Lightning dashboard and action sections are now separate SwiftUI view
properties, reducing the expression the compiler must infer. The native local
simulator build and bundle verification pass. Both the Lightning layout test and
Bridge entry/send/receive status-navigation test pass on the unfunded iPhone
simulator. The older CI compiler still needs to validate this follow-up; local
Xcode success alone does not close that failure.

Android run `43837871210` at `a18742b` passed both native builds but failed the
onboarding screenshot's active-window check on both API 35 and API 36. Compose
found the onboarding control; the accessibility root did not match the app within
ten seconds. The full wallet-navigation test passed locally on an unfunded API 35
ARM64 emulator. This is not enough to dismiss the CI failures. One API 35 job rerun
was requested, and capture failures now report only the observed package name,
without logging wallet text. The same active-window assertion and timeout remain.
CI emulator acceptance is still open; investigate repeated failures before release.


## Mobile backup navigation and CI follow-up: 2026-11-16

The mobile backup center now separates Save, Check and Restore into task pages.
The hub shows local backup/check dates and reflows into two columns on wider
screens. Copy describes the archive as wallet keys and native Ark recovery data;
it no longer promises complete app recovery. App payment warnings, Bridge history
and node connections remain outside the archive. The portable recovery-envelope
and funded restore gates above are still open.

Android unit tests and ARM64 APK/test APK assembly pass. The Settings navigation
regression passes on the opened foldable and its compact cover display, including
all three backup tasks, Back navigation and disabled import controls without a
key. Screenshots were inspected. A forced size/density override on the opened
foldable caused a Compose layout-idle timeout before reaching Settings; the actual
fold states pass with unchanged assertions. No real wallet was used.

Android CI `43841741884` passes both native architectures and API 35/36 at
`c2f6ce9`, which includes the earlier restore preflight fixes. This is separate
from validation of these newer UI changes. iOS CI `43841772329` still failed
SwiftUI type checking in `LightningView.body`. The next change separates the
navigation destination and dashboard from lifecycle modifiers; its older-CI
compiler validation is still pending. No release has been published.

Android CI `43842873294` also passes both native architectures and API 35/36 at
`9dee1c0`, with the unchanged active-window assertion and added package-only
failure diagnostics. This provides later CI passes without proving the cause of
the earlier two-platform capture failure. The new backup UI still needs its own
CI run. Local Android unit results are 81 passed and three opt-in skipped.

The native Apple simulator build, Tor/bundle/signature verification and three
selected UI tests pass locally: compact/landscape assistance and backup navigation,
Bridge entry and both directions, and Lightning layout. Backup screenshots were
inspected in compact and landscape layouts. `just checks` passes. This validates
the smaller Lightning view expressions with local Xcode, while a fresh iOS CI run
must still verify the compiler that failed previously. No physical device, live
payment, production service or store submission was changed.


## Android restore registration failure: 2026-11-16

Android now opens a restored database before committing its profile and selection,
matching iOS's installation order. If installation fails, it closes the attempted
session, confirms that registration did not commit, removes only that attempt's
new directory, and reopens the previously open wallet. An uncertain close or
unreadable registry preserves data and asks the user to restart. Restoring does
not automatically reconnect the node or chain backend.

A real AtomicFile write failure reproduced the previous bug: selection remained
unchanged while the native session was closed. The regression now passes, checking
JNI directly, profile/selection preservation, directory cleanup and successful
retry with receive-address continuity. All three AssistanceNativeTest cases pass
on an unfunded Android API 35 emulator, as do 81 unit tests (three opt-in skipped),
ARM64 APK/test APK assembly and `just checks`. Existing iOS code already reopens
the previous profile; no Swift/backend contract changed in this follow-up.

This covers a synchronous registration-write failure. It does not prove process-
death atomicity, cleanup when storage remains unreadable, iOS orphan cleanup, or
funded restore acceptance. Portable app payment/Bridge recovery records remain
missing from archives. No live funds or physical device was used.


## Backup preparation lifetime: 2026-11-16

Android now discards an export that finishes after lock, wallet change or backup
page cancellation. Discarded encrypted bytes are cleared; a late result cannot
restore its recovery key into UI state. Explicit navigation away from Save clears
the prepared export. A completed encrypted export still survives lock for Android's
document picker, while its displayed key is cleared. iOS now also checks an export
session token, so backgrounding and returning before an export finishes cannot
revive an invalidated key. Stale failures cannot clear a later preparation.

The delayed-export regression fails without Android's session check, then passes
for lock, cancellation, a fresh retry and the document-picker retention policy.
It uses an unfunded local profile and an injected exporter, with no payment or
file sharing. All four backup/assistance instrumentation cases and the Settings
navigation test pass on the unfunded API 35 emulator. Android unit tests, APK/test
APK assembly, the native iOS simulator build/bundle verification and `just checks`
pass. The Swift lifecycle race itself has not been driven through a UI test or a
physical device; native compilation is not evidence of that acceptance.

Android CI `43846778476` at `5d838fc` passes both native builds and API 35, but API
36 again fails the first onboarding capture. The new diagnostic reports active
accessibility package `android`, identifying a system window instead of a missing
root. It does not yet identify the dialog or its cause. Capture diagnostics now
classify known system dialogs and report only process-exit reason codes; no dialog
text, wallet content or traces are logged. The same assertion and timeout remain.
This failure remains unresolved. iOS CI `43846799937` is still running its native
build prerequisites; the older compiler follow-up is not yet verified.


## Native installation cleanup and current CI: 2026-11-16

A real filesystem failure reproduced orphaned iOS Keychain records after profile
installation failed. The adapter now confirms that the native session closed and
that the persistent catalog did not register the profile before cleanup. It removes
only records inserted by that attempt and a directory that did not exist before
it. Existing records and files remain intact. An unreadable catalog or uncertain
close preserves data and reports the need to restart. Connection insertion no
longer replaces an existing record. Validation occurs before the previous session
closes.

Three native XCTest cases pass in a minimal, isolated simulator host with real
Keychain access. The filesystem regression failed before the fix, then passed
cleanup, same-profile retry and a regtest receive address. The other case verifies
both key and connection collisions. A third case checks the previously open
native session directly and confirms its receive-address history survives. The
test host does not start the app, Tor or
network activity. An earlier standalone test target lacked Keychain entitlements;
its permission failure was not evidence of the application bug. Android stores
profile secrets and settings together in its registry; its corresponding restore
cleanup/reopen behavior was implemented in `646eaf3` and remains regression-tested.
Process death, persistent storage failure and funded recovery remain acceptance
gates. No shared Rust or REST contract changed in this follow-up.

At `861acae`, all 15 instrumentation cases across the ten CI test classes passed
locally on an
isolated ARM64 API 36 emulator. Its page size was verified as 16,384 bytes. This
includes native persistence, public wallets, restore failure/retry, backup
lifecycle, Bridge flows, adaptive layouts and actual wallet/settings screens.
This does not establish physical-device update acceptance or resolve intermittent
x86-64 CI failures.

Android CI `43849249118` passed both native architectures and both emulator jobs.
The later run `43850267919` at `861acae` passed API 35 and both native builds, but
API 36 failed with a confirmed system “not responding” dialog. The affected
process and cause are not yet known. The next diagnostic checks whether the dialog
mentions the app and records at most 16 main-thread method names and line numbers.
It does not log dialog text, arguments, local values or full system traces. The
active-window assertion and timeout remain unchanged. The diagnostic test APK
compiles; the failure branch has not been forced locally.

The old-compiler iOS follow-up is now verified by CI `43846799937` at `5d838fc`:
Swift tests, both Rust targets, device and simulator app builds, and bundle checks
passed. The workflow failed only because a Bridge UI test queried a Back-button
identifier absent from that runtime. The captured hierarchy shows the native
button with the preceding page label. The test now supports that observed label
and retains its hittability and return-navigation assertions. Verification on the
older CI runtime is still required. Passing local tests does not close live,
physical-device, signing, package-upgrade or coordinated release gates.


## New-profile registration parity: 2026-11-16

The follow-up also found Android creation/import paths that closed the previous
native wallet before a registry write, without recovery if that write failed.
Hot-wallet creation and public hardware/watch-only import now open the new database
before committing the profile, as iOS does. A failed operation closes the attempt,
confirms that registration did not commit, removes only its new directory, and
reopens the previous active session. An uncertain close or unreadable registry
preserves the attempted data. Legacy registered provisioning records still retain
their existing completion path.

A real AtomicFile failure reproduces the old bug with a direct JNI check. After
the fix, the same test passes for hot-wallet creation and hardware-wallet import,
including profile/selection preservation, directory cleanup and successful retry.
All six native assistance, public-wallet and backup-lifecycle cases pass on the
isolated API 36/16 KB emulator. Android unit tests pass (81 run, three opt-in
skipped), both APK targets build, and `just checks` passes. The iOS native tests
also pass all three cases, including a direct FFI check of the previous session.
An initial address-continuity test incorrectly requested a new address; the final
test checks persisted address history instead. It was a test error, not a wallet
identity regression.

No live payment, production service change, funded physical-device installation,
TLS policy change, release publication or additional usage reset occurred. Process
termination during installation and funded backup/upgrade tests remain open.

The complete native onboarding/navigation UI test also passes on a separate fresh
API 36/16 KB emulator after the creation change. An earlier run on the already-used
QA emulator could not find onboarding because its prior test wallet still existed.
That data was preserved. The UI test now checks that its QA app is empty and gives
a clear precondition error otherwise. No existing wallet is deleted to make the
test pass. Logs: `/tmp/android-create-after-runtime.log` and
`/tmp/android-create-fresh-ui.log`.


## Wallet-switch failure parity: 2026-11-16

Android now opens the selected wallet and reads its on-chain overview before it
commits the new selection. A missing database or failed registry write preserves
the prior selection and reopens its native session. No wallet directory is removed
by this recovery. Legacy provisioning completion commits with the successful
selection. iOS already opens before commit; its failure path now checks native
close and persistent selection, and reports prior-wallet reopen failures instead
of ignoring them. Both adapters preserve data and request a restart if the
selection commit or close is uncertain.

The Android regression reproduced the old bug: selection changed to a wallet with
an unavailable database. After the fix it passes both missing-database and real
AtomicFile write failures, verifies the previous session directly through JNI,
and successfully retries with the target address history intact. All seven
assistance/public-wallet/backup-lifecycle cases pass on the isolated API 36/16 KB
emulator. Android unit tests pass (81 run, three opt-in skipped); debug and test
APK assembly and `just checks` pass.

The iOS native suite passes all four cases. Its new switch regression temporarily
moves only its own unfunded fixture database, confirms both saved selection and
the already-open native session remain the original wallet, restores the file,
and verifies retry and target address history. Bundle verification passes. These
tests do not simulate process termination, an unreadable persistent catalog during
commit, a native close failure, or a funded physical-device upgrade. They do not
establish production readiness.


## Android committed-storage recovery: 2026-11-16

SecureStore no longer treats an absent base file as proof that a record is absent.
It first lets AtomicFile read and recover a committed legacy backup. This matters
for interrupted writes on supported older Android releases and for their upgrade
path. File-not-found returns no record only when neither the base nor backup
exists. Authentication failures and damaged storage still propagate as errors.
The encryption format, key policy and authenticated record names are unchanged.

The [Android 9 AtomicFile implementation](https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/android-9.0.0_r1/core/java/android/util/AtomicFile.java)
uses the backup during write recovery. The
[current implementation](https://raw.githubusercontent.com/aosp-mirror/platform_frameworks_base/master/core/java/android/util/AtomicFile.java)
also handles that legacy backup. The prior base-file check bypassed this behavior.
A non-secret encrypted fixture reproduced the bug: its committed backup returned
no record. After the fix, recovery and a repeated read succeed; a modified GCM tag
still fails authentication. Both cases now run in the Android CI sequence.

All nine secure-storage, assistance, public-wallet and backup-lifecycle cases pass
on the isolated ARM64 API 36/16 KB emulator. Unit tests pass (81 run, three opt-in
skipped), debug and test APK assembly passes, and `just checks` passes. This is a
real AtomicFile/Keystore test with a simulated legacy interrupted-file state, not
an Android 9 runtime or physical power-loss test. iOS uses Keychain for these app
records and does not use this Android wrapper. Both development branches receive
the Android fix; no shared Rust/REST or iOS storage format changes are needed.
The separate uncertain-commit, process-death and funded-upgrade gates remain open.


## Wallet selection and saved payment status: 2026-11-16

Android previously committed a wallet switch, then read its payment journal and
connection settings through separate calls. A failed journal read could leave the
screen on the previous wallet while the native session used the target wallet.
Selection now prepares balance, network, connection and pending-payment state
before commit and returns them together. The screen applies that snapshot in one
state update. Invalid journal entries, including explicit nulls, are errors rather
than evidence that no payment exists. Invalid connection record types also stop
selection. Wallet-specific fee-review and recovery display state clears on a
successful switch.

The model regression reproduces the previous UI/native identity mismatch using
only unfunded profiles and encrypted test metadata. After the fix, malformed JSON,
invalid/null payment entries and an invalid connection record leave the original
wallet selected in both layers. Restoring the fixture metadata permits retry and
preserves the target wallet's unknown-payment warning. All 11 storage, native
assistance, profile removal, public-wallet, selection and backup-lifecycle cases
pass on the isolated ARM64 API 36/16 KB emulator. The existing interrupted-removal
test and the new selection test are now in the CI class list.

Both Settings UI tests pass, including switching between two owned fixtures and
returning to the correct dashboard with Send and Receive visible. The captured
screen was inspected. Android unit tests pass (81 run, three opt-in skipped), debug
and test APK assembly passes, and `just checks` passes. Logs:
`/tmp/selection-state-before-runtime.log`, `/tmp/selection-state-after-runtime.log`
and `/tmp/selection-state-ui-runtime.log`.

This change is specific to Android's combined screen/payment-journal loading path.
iOS publishes the selected profile before loading its balance and does not use
this Android journal. No shared Rust, JNI, REST or encrypted-record format changed.
The fix is mirrored to both development branches. Portable payment/Bridge recovery
archives and process-death/uncertain-commit acceptance remain separate open gates.


## Android failed storage commits: 2026-11-16

SecureStore now explicitly syncs staged data and verifies the committed ciphertext
before reporting a successful write. AtomicFile can log sync or replacement errors
without throwing. A nonempty fixture directory at the destination reproduced a
false success in the previous implementation. The updated code reports the failed
replacement, preserves the directory's unrelated contents, and permits a successful
retry after the test removes its blocker. Normal replacement also passes.

The process-wide storage lock covers reads, writes, deletes and key creation across
separate model instances. AtomicFile provides no locking itself; concurrent reads
can otherwise remove a staged write. Three concurrent test callers complete 36
replacements and reads without observing incomplete or unauthenticated records.
This serializes individual storage calls, not multi-call application transactions.
It does not provide cross-process locking; the app currently has one process.

All 13 storage, assistance, public-wallet, profile-removal, selection and backup
lifecycle cases pass on the isolated ARM64 API 36/16 KB emulator. Both Settings UI
cases pass. Unit tests pass (81 passed, three opt-in skipped), debug/test APK builds
and `just checks` pass. Before/after fault evidence is in
`/tmp/secure-commit-before-runtime.log` and `/tmp/secure-commit-after-runtime.log`.

This does not prove crash or power-loss durability. A failed confirmation can still
have an uncertain outcome; callers must preserve data and reconcile it. No automatic
payment retry was added. iOS already checks Keychain return codes and does not use
AtomicFile. The Android fix is mirrored to both development branches; encryption,
key policy, native engine and backup formats are unchanged. Actual Android 9,
process-death, storage exhaustion and funded-upgrade acceptance remain open.

The clean-install storage regression uses a new isolated AVD with no existing app
or device key. The corrected fixture provisions its key with a normal encrypted
write before creating the replacement blocker. All four cases pass in 0.416s
(`/tmp/clean-storage-runtime.log`). This changes test setup only; lost-key
protection remains enforced. API 35 and 36 CI artifacts confirmed the same setup
failure, rather than a sync/rename regression.


## Profile connection inheritance: 2026-11-16

Android hot-wallet creation, public-account import and encrypted restore now copy
and validate the selected profile's connection settings before changing sessions.
Previously a new profile fell back to the last global connection, which could
belong to a different wallet. The screen retained the selected profile's settings,
so its displayed server could differ from the backend's saved server. iOS already
copies the selected connection during profile installation. Existing Android
profiles and their settings are not rewritten.

Successful add/import/restore also clears the previous receive address, fee-review
issue and exit/expiry display state. Public import and full restore clear any
previously displayed recovery phrase. Connection credentials remain in encrypted
device storage; the archive format is unchanged and does not gain credentials.
No connection, sync or payment is initiated by copying these settings.

The model/native regression reproduced the old mismatch using distinct reserved
`.example` endpoints for the selected and legacy connections. With the fix, hot
creation, encrypted restore and public signer import agree with the screen,
retain the copied settings after native close/reopen, and clear the old receive
address. Switching back preserves the source settings. The public signer case
uses a testnet serialization of the existing public fixture and does not sign or
broadcast. The regression is included in the existing CI selection-test class.

All 14 storage/native/model/recovery cases pass locally. Fresh-install onboarding
and both Settings UI tests also pass. Android unit tests pass (81 passed, three
opt-in skipped), debug/test APK builds and `just checks` pass. Evidence:
`/tmp/profile-connection-before-runtime.log`,
`/tmp/profile-connection-final-runtime.log`,
`/tmp/profile-connection-ui-runtime.log` and
`/tmp/profile-connection-final-all-runtime.log`.

The Android change is mirrored to both development branches. iOS behavior was
checked in source and its existing native/UI CI passed at `2c75741`; there is no
new iOS inheritance-specific runtime test in this change. This does not resolve
portable payment/Bridge archives, cross-network server setup, post-commit metadata
read failures, uncertain commits or funded device acceptance. Those gates stay open.


## Failed storage deletion and alert settings: 2026-11-16

Android SecureStore now reports failed deletion instead of accepting AtomicFile's
silent failure. It removes backup and staging paths before the base record, so a
failed backup deletion cannot restore a supposedly removed record. Missing paths
are an idempotent success; nonempty directories and unrelated contents are never
removed recursively. Failures propagate to wallet-removal recovery instead of
reporting completed cleanup. This does not provide secure erasure or prove
power-loss durability. iOS already checks Keychain deletion return codes.

A real filesystem fault reproduced the old false success. Tests now block each
of the base, backup and staging paths in turn, check that failure is reported,
preserve marker contents and the base record when a sidecar cannot be removed,
then remove only the fixture blocker and verify successful, idempotent retry.

Payment alert settings also handle reset failure: the stored preference and toggle
remain unchanged, a short error appears, and retry can succeed after the storage
fault is resolved. A Compose test exercises this with a real blocked staging path,
restores prior alert preferences/state, and never requests notification permission.
The new test is included in CI. No payment, network or wallet-signing operation is
part of these tests.

All 18 storage, native, model and Settings UI cases pass on the isolated ARM64
API 36/16 KB emulator, including interrupted wallet removal and the new alert
reset/retry case. Unit tests pass (81 passed, three opt-in skipped), debug/test APK
builds and `just checks` pass. Evidence: `/tmp/storage-delete-before-runtime.log`
and `/tmp/storage-delete-final-runtime.log`. Both development branches receive the
fix. Broader process-death, uncertain-commit and funded-upgrade gates remain open.

The local release lint check first failed with unresolved references to unchanged
Kotlin declarations. A full non-incremental compile passed without source changes;
the normal `lintRelease` command then passed too. The lint report has zero errors,
41 warnings and two hints; this is not a clean-warning or release acceptance claim.
Logs: `/tmp/storage-delete-lint.log`, `/tmp/storage-delete-lint-full-compile.log`
and `/tmp/storage-delete-lint-recheck.log`. Build settings were not changed to
permanently disable incremental compilation.


## Shared payment and page styling: 2026-11-16

Jars recovery now reuses the native payment amount headers and fee rows already
used for hot-wallet, Lightning and QR-signer reviews. Its caption is “Payment
amount”, not a claim that the recipient received funds. Unknown and submitted
states retain their recovery warnings and never display a confirmed receipt.
The shared server UI uses the same visual hierarchy and review/receipt surfaces.

Common cards use consistent corners, lighter shadows and tighter insets across
iOS, Android and the shared StartOS/Umbrel frontend. iOS primary buttons use a
deeper orange behind white labels. Desktop grid children no longer add their own
vertical margins on top of the grid gap. Existing native text scaling, touch
targets, keyboard navigation and reduced-motion behavior are preserved.

This is presentation work, not acceptance of bundled hosting, payments or signed
release packages. The release blockers above remain open. Runtime evidence and
synthetic preview provenance are recorded with the working-state artifacts.

The follow-up alignment pass also uses the shared wrapping fee rows for main
wallet sends, groups Android Lightning review details consistently, centers its
edit action, and gives iOS receive Copy/Share equal-width actions that stack at
accessibility text sizes. The receive preview is simulator-only and synthetic.

Validation: 14 Android UI cases passed, followed by all three payment-flow cases
after the final review alignment. iOS initially passed 14 cases and skipped the
opt-in live-node case; two onboarding cases could not find the creation page on
the retained QA simulator. Both onboarding cases passed on a fresh simulator,
along with three review/recovery cases. The final two review cases passed again
after fee alignment. Receive actions were visually checked at standard and
accessibility XXXL sizes. Browser navigation, Jars, CLN/LND, Bridge receive and
between-wallet transfer fixture suites passed; `just checks` passed. This is
simulator/emulator/browser evidence, not physical-device or live-node acceptance.


## Bundled Jars host isolation increment: 2026-11-16

The Umbrel candidate now keeps the wallet as the network-namespace owner. Jam
joins that namespace; the wallet and its app proxy no longer depend on Jam's
container. Failed Jam startup leaves wallet recovery/settings reachable.

The StartOS RPC supervisor copies the dependency's rotating credential into a
private filter-only directory. The HTTP listener drops to uid/gid1001 with no
new privileges and no Linux capabilities; Jam receives only the separate filter
client cookie. The listener is loopback-only and enforces the pinned RPC allowlist.
Read/rotation failures stop the listener rather than keeping stale credentials
in use. Public TLS certificate handoff and separate runtime data remain intact.

The native StartOS wrapper is being updated to include the companion with its
own data, filter-cookie and public-certificate volumes, a disabled-by-default
setup action, and complete-volume backups. This does not close installed-host,
mobile pairing, backup/restore, Jam send/bond or live payment acceptance gates.


## Activity receipts and bundled-runtime checks: 2026-11-16

Activity details now share the payment-review amount hierarchy and wrapping
detail rows on iOS and Android. Android replaces its plain-text receipt dialog
with a scrollable receipt sheet; Done remains fixed, sharing stays available,
and explorer links require a valid on-chain transaction ID. The server Activity
cards use the same surfaces and spacing. Amounts are labeled Balance change;
unknown and pending records retain recovery guidance and never imply settlement.

Validation: three selected native iOS UI cases passed (assistance/health/backup,
send review and Jam recovery). Seven Android receipt/payment/Jars cases passed,
then the four payment-flow cases passed after adding a synthetic receipt capture.
The receipt case checks a maximum-sized amount, doubled text size and reachable
Share/Done controls. Browser Activity fixtures passed at 390, 800 and 1280px.
Native builds, visual review and just checks passed. This is isolated UI evidence.

The pinned Jam container suite now passes all 30 cases on AMD64 and ARM64:
[run 43950368119](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43950368119).
It includes the real restricted RPC listener, atomic dependency-cookie rotation,
uid/capability isolation and child shutdown. A first test run failed because it
tried to read the protected child environment; the corrected test requires that
access to be denied. No runtime security restriction was relaxed. Installed
StartOS/Umbrel acceptance and the other release gates remain open.


## Scoped Jars phone pairing: 2026-11-16

The shared desktop UI can issue, list and revoke wallet-bound phone pairings.
iOS and Android review the server, wallet and scope before verifying and storing
the private code in Keychain/device-bound encrypted storage. QR codes stay local,
are hidden on navigation/background/lock, and are never put into a URL. The
separate Jam-server connection remains available. Restoring onto another phone
requires a new pairing; these grants are deliberately not portable seed backups.

The host stores only hashes of phone bearer tokens plus its private upstream
credential in a 0600 file. Each grant binds the configured upstream and the Jam
wallet's full public-key/chain-code commitment, expires within 30 days, and is
checked on every dispatch. Revocation prevents new requests; it cannot undo an
action already accepted upstream. A phone grant is not a main-wallet credential.

The first draft reused Jam's ordinary access JWT. Inspection of the pinned runtime
showed a 30-minute expiry, so it was replaced before committing. The companion
now issues a separate memory-only host delegation with an explicit route allowlist.
It mints an ordinary short JWT only inside an allowed request; original JWT
lifetimes stay unchanged. Wallet lock, generation/key change, daemon restart and
expiry invalidate delegation. The opaque host credential never reaches a phone.

This scope permits balances, receiving, bond-address registration, reviewed maker
controls and saved-payment observation. It cannot create/unlock/export wallets,
prepare/commit/cancel payments, or acquire another delegation. Paired payments
and bond funding/withdrawal still require their own reviewed integration before
release. Bundled first-run wallet creation and installed-host pairing/Tor/TLS,
revocation, restart and backup/restore acceptance remain open.

Umbrel keeps app login enabled and exempts only `/api/v1/paired-jars/request`
from its additional browser-cookie login; that route enforces the scoped bearer
itself. The setting was checked against the official
[app gateway source](https://github.com/getumbrel/umbrel/blob/master/packages/umbreld/source/modules/app-gateway/app-gateway.ts).
Owner APIs and raw Jam endpoints are not exempted. Actual Umbrel proxy acceptance
remains required. Native StartOS exposes no new Jam interface.

Validation so far: the complete shared REST suite passed 76 cases with one live
case ignored. Swift passed 12 Jam adapter cases; Kotlin adapter tests and APK
builds passed. Four Android Jars UI cases and native iOS pairing review/cancel
and recovery cases passed. Browser fixtures passed at 390/1280/1440px, including
HTTP rejection, private QR hiding and grant revocation. The pinned runtime suite
passed 32 cases locally with one Linux-only case skipped; it covers delegation
expiry/lock, denied export/unlock/send routes and independent ordinary JWT expiry.
Three package-generator cases passed. Container CI and installed-host acceptance
are separate checks, not implied by these results.

The scoped pairing container suite subsequently passed all 33 cases on AMD64 and
ARM64 ([run 43956779853](https://github.com/connorslab/paperclip-wallet-app/actions/runs/43956779853)),
and browser CI passed at source `c70ab3061cf1d64ee6fe894489a897062f0a72f2`.
The StartOS test wrapper `09b86708f2caa412f40a024d4536c270035db4ef` pins that
source as candidate `0.10.0:3`. Its package workflow and installed-host acceptance
are not covered by the container-suite result.

## Bundled Jars first-run setup: 2026-11-16

The shared owner UI can create a separate Jam wallet, then guide password-verified
recovery-word backup and confirmation. No creation or backup action sends funds.
Normal creation/unlock replies strip recovery words and refresh tokens. The
explicit backup operation checks the Jam password again and projects only the
selected wallet's validated phrase and authorization. Responses are not cached.
Phone grants continue to deny creation, unlock and backup; no new mobile privilege
was silently added.

After interrupted creation, the browser retains only the filename, checks whether
that wallet exists, and requires a fresh review with the same filename before
retrying. The pinned daemon refuses overwrites. Recovery words stay in memory and
are removed on close, navigation, tab hiding and lock; late hidden-page responses
are discarded. The pending filename is a session reminder, not a server-side
backup record. Full-volume backup/restore and installed-host acceptance remain
required. Sending from paired Jars and CoinJoin payment reviews remain open.

The real pinned-runtime suite passes 34 cases locally with one Linux-only case
skipped, including encrypted creation, 0600 wallet files, password checks, backup
during a pending payment, denied delegated `/getseed` and preservation of existing
wallet files. No live wallets or payments were used. Browser fixtures pass at
390/1280px for interrupted creation, same-name retry, backup verification and
secret clearing. Existing Jars and CLN/LND browser cases also pass. The broader
web suite covers navigation, hardware wallets, payment review, RBF, Bridge and
uncertain-send recovery. Swift's 12 Jars adapter tests and Kotlin adapter tests pass.

The complete REST suite passes 77 cases with one live case ignored. Its first run
exposed a wall-clock-sensitive Bridge-expiry fixture; a test-only thread-local
clock now expires the quote during the actual TLS preflight. The test asserts both
preflights occurred and no payment intent/send was created. Production clock and
expiry behavior are unchanged. Container CI and installed-platform acceptance
must still verify this source revision before release.

## Native desktop prerequisites: 2026-11-16

The shared daemon builds natively on this Apple Silicon Mac with the current web
UI embedded. A fresh, unfunded native smoke test verifies owner authentication,
denied unauthenticated access and cross-origin preflights, 0700/0600 files,
graceful shutdown and authentication preservation across restart. It creates no
wallet keys or payments. The reusable check is in
`deployment/desktop/test_native_daemon.py` and is included in the Linux candidate
image workflow with networking disabled. This is daemon evidence, not a signed
macOS app, installer, launcher or upgrade/restore acceptance.

Windows Jam portability remains an explicit blocker: the pinned runtime and
companion use POSIX fcntl locks. Windows needs reviewed equivalent locking or a
managed bundled runtime; removing locking is not an acceptable substitute.
Linux/macOS/Windows signing, native packaging and the other desktop gates above
remain open. A separate regression test also prevents the bundled host's loopback
Jam API address from becoming a broken browser handoff link.

## Regression and source-provenance checkpoint: 2026-11-16

At shared source `69c0cd8ae058dd1684139579ba888d305f53f8aa`, the complete REST
suite passes 78 cases with one live case excluded; the mobile Rust suite passes
31 with one excluded. Shared Swift tests pass all 112 cases. Android JVM tests
pass 88 cases with four explicitly opt-in live node/payment/reconciliation cases excluded.
Android CI at `f217f63` passed both emulator API levels and native architectures;
Jam CI at `168a247` passed both Linux architectures. These results do not replace
live settlement, physical signer, host restore or signed desktop acceptance.

A StartOS provenance defect was found before installation: candidate `0.10.0:4`
named a newer source in its manifest while the test workflow still checked out an
older revision. Its run was cancelled; do not accept its artifacts. Wrapper
`4126111c70b8954888be18c639550430b99f0f6a` derives the checkout directly from the
manifest, rejects mismatched or modified source, checks the compiled daemon's
revision and retains provenance beside the package. Candidate `0.10.0:5` pins
`69c0cd8`; its packaging and installed-host gates remain pending.

Local desktop builds also now watch Git refs, including linked-worktree refs, so
cached Cargo builds do not report an earlier commit. Rebuilding after a commit
without another source edit was verified to update the binary's reported hash.

Duo UI tests exposed incorrect single-display and bottom-tab-bar assumptions in
the test harness. Corrected checks target the active viewport, content scrolling,
side-rail controls and native Back controls. Previously failing health/backup,
large-text recovery, bond, dashboard and tab-navigation checks pass in targeted
reruns. A fresh iPhone 15 Pro Max simulator subsequently passed all 17 safe UI
cases. Its first XCTest run aborted while loading accessibility before Paperclip
launched; an isolated reboot, app launch check and retry resolved the runner issue.
The failure record is retained. Physical-device and fold-transition acceptance
remain separate from these UI tests.

The current Android and shared server adapters also passed authenticated CLN/LND
identity and repeated balance reads against the authorized StartOS fixtures,
including rejection of wrong certificate pins and successful recovery afterward.
The Android live harness now rejects fixtures missing either LAN node; an empty
fixture was verified to fail before network access. These are read-only checks,
not settlement acceptance. No live payments, physical-device updates or funded
service changes were made.

A synthetic node endpoint draft survived open → closed → partially open → open
transitions on the Duo simulator. The closed form remained scrollable to its
confirmation control. No verification or payment was submitted. QR/camera,
keyboard, locking and live pending-payment transitions still require acceptance.
Read-only reconciliation of the saved Ark attempt found a failed sender and an
unavailable receiver record (HTTP 404). This does not establish settlement or
fee recovery; the existing budget reservation remains unchanged.

The pinned Jam runtime now has six real-signer bond cases: exact registered
funding output, wrong date/destination and ordinary-send rejection, date expiry
between review and commit, chain-time maturity, actual CLTV witness, and post-review
maturity/freeze revalidation. Three additional recovery cases cover task
cancellation on either side of submission and disk failure after broadcast,
including reopen of the durable journal and proof of no second broadcast.
The local companion suite passes 43 tests with one container-only test skipped.
Both Linux architectures passed all 44 cases at `336a24e` in CI run
`43971866514`; live bonds, client payment flows and physical signer acceptance
remain open.

## Device UI and candidate evidence: 2026-11-16

- A complete open-Duo run passed all 17 safe UI cases; the regular-phone run
  separately passed all 17. Android API 35 passed four payment UI cases and all
  twelve additional Jars, CLN/LND editor, health, Bridge and adaptive-layout cases.
  These used isolated/synthetic fixtures and do not replace live or physical-device
  acceptance.
- Android's multi-class Gradle invocation executed only its first requested class
  despite reporting success. The remaining classes were run explicitly and all
  passed. CI already runs one class at a time; it now also rejects missing, stale,
  skipped-only, failed or wrong-class XML evidence and includes the CLN/LND editor.
- All 291 shared wallet unit tests passed, including RBF recipient preservation,
  authority scoping, restart, stale input and receipt-persistence failure cases.
  Jars setup/recovery, fee replacement, durable submissions and wallet-race browser
  suites passed at phone and desktop widths with the installed Chrome channel.
- StartOS run `43965162919` produced both candidate `0.10.0:5` architectures.
  Downloaded checksums and source records match wallet `69c0cd8` and wrapper
  `4126111`. Neither artifact has been installed or accepted for release. They
  precede the test-only additions at `336a24e`; final frozen-source rebuild,
  installed backup/restore and payment acceptance remain required.
- Local Apple signing inventory contains Apple Development and Apple Distribution
  identities, but no Developer ID identity for the new macOS distribution gate.
  This inventory does not establish signing or store eligibility on other systems.

The broader `just unit` run reproduced the already documented upstream Ark harness
limitation in `docs/upgrade-0.10.0.md`: 134 pass, 36 fail, one ignored. Its Bitcoin
kernel/fixtures cannot serve as XBT consensus acceptance; no signature check was
disabled and the result remains failed. Current frozen-source XBT Knots acceptance
and migration of the upstream fixtures remain required. Native compilation needed
the existing Boost.MultiIndex 1.85 compatibility headers; neither a forced header
nor the Homebrew 1.92 MPL option alone worked. This reinforces the open reproducible
native toolchain gate rather than closing it with a local workaround.

### Explicit payment-enabled phone pairing

The host now offers Manage only (default) or Manage and send when creating a new
Jars pairing. Existing stored grants retain management-only access. Both mobile
apps explain spending permission before saving the code. A payment grant allows
spending from that Jars wallet; it has no per-device amount limit. It cannot export
keys, unlock wallets, access the main wallet or invoke legacy immediate-send APIs.
The host and Jam independently enforce the permission with separate credentials.
Changing the code's scope does not change the saved host grant.

Paired direct and CoinJoin sends use the same immutable terms, saved-review
preflight and explicit commit. A lost reply enters recovery; it never triggers
an automatic retry. Revocation prevents new dispatches, while an already accepted
request may finish. Wallet changes, Jam restart and expiry invalidate delegation.
This completes the client/proxy implementation; installed-host TLS/Tor, revocation,
backup/restore and live settlement acceptance remain open.

Validation for payment pairing: 119 Swift tests; 96 Android JVM tests with four
opt-in live cases skipped; 13 targeted REST tests; 66 local companion tests with
one container-only case skipped; shared web contracts; Jars browser flows at
390/1280/1440px; direct and CoinJoin browser flows at 390/1280px. Two regular iPhone
simulator tests verify management/payment permission wording and canceled pairing.
All seven Android API 35 Jars UI cases pass, including both permission reviews,
CoinJoin selection, recovery, maker fees and bond guidance. Native device testing
here uses synthetic fixtures and makes no payments.

### Bond and CoinJoin recovery details

Saved bond payments now retain their unlock date through the host proxy and
display it in UTC on iOS, Android and the shared desktop UI. Older saved records
without a date remain readable and explicitly direct the user to the Jam host.
Malformed dates and a bond date attached to an ordinary send are rejected. The
calendar display does not establish chain maturity or enable withdrawal.

CoinJoin history now labels the combined fee as Total fees and separates maker
fees from the owner's mining fee in payment details. The browser validates these
components before display, matching native and host validation. Shared fixtures
cover date preservation, legacy records, incorrect types/ranges and inconsistent
CoinJoin fees. The same 119 Swift, 96 Android JVM and 13 targeted REST cases pass
with the expanded fixtures; native ARM64 Apple and Android debug builds pass.
The expanded browser history checks pass at 390/1280/1440px; screenshots were
inspected. Bond funding and withdrawal client workflows remain open.

### Reviewed bond funding from jars

After creating a registered bond address, iOS, Android and the shared desktop UI
can fund it from the selected jar. The funding sheet fixes the registered address
and UTC unlock date, accepts a fixed amount and fee limit, and shows a separate
review before Fund bond. Bond funding cannot use CoinJoin. Existing ordinary jar
sends retain their CoinJoin toggle. The UI explains that the coins become locked,
funding is public and earnings are not guaranteed.

The draft, host proxy, native adapters and saved review bind the funding purpose
and unlock date. Old companions without the funding capability are refused before
preparation. The pinned Jam signer independently checks the wallet's registered
address and date, rechecks the future lock date before commit, and retains the
existing one-shot submission journal. Payment-enabled pairings support this flow;
management-only pairings remain unable to spend. A timeout opens payment recovery,
not an automatic retry. Bond withdrawal and live funding acceptance remain open.

Validation: 119 Swift tests, 96 Android JVM tests (four opt-in live cases skipped),
13 targeted REST tests, and 67 local pinned-Jam tests (one container-only case
skipped) pass. Shared fixtures reject a changed or missing bond date, changed
purpose and CoinJoin funding. The delegated signer test checks lost-response
recovery with one broadcast. Browser direct, CoinJoin and bond flows pass at
390/1280px; general Jars flows pass at 390/1280/1440px. Web contracts and native
Apple/Android builds pass. These use synthetic payments, not live settlement.

The regular iPhone simulator passed both funding entry and ordinary CoinJoin
selection checks with a finalized successful Xcode result. This caught and fixed
an initial sheet-state bug that opened an ordinary send form for bond funding.
All nine local Android API 35 Jars cases passed. Screenshot inspection then found
a Digital Wellbeing error dialog in a separate capture; Jars captures now require
the app to own the active accessibility window. Android CI at `e855ad7` remains
failed on API 36 because a System UI not-responding dialog covered onboarding;
the app thread was idle and no app exit was recorded. This does not establish
current Android 16 acceptance; a complete clean run is still required.
After rebooting only the isolated local emulator, all nine Jars tests passed
again with the active-window capture guard. The clean bond review was inspected.

### QR signer consistency across clients

The iOS, Android and shared desktop collectors now deliver a completed scan only
once and bind a scan to either public-account import or signed-transaction input.
Switching that purpose requires a fresh collector. All three reject malformed
BBQr headers, base64 disguised as hexadecimal, lowercase hexadecimal and partial
hexadecimal bytes. Desktop decodes each BBQr fragment at its byte boundary, as
the native clients do, and applies the same 4096-byte frame limit. Empty binary
input is rejected on iOS as well. These checks do not replace PSBT validation.

Fourteen shared transport fixtures exercise valid, compressed, mixed, malformed
and conflicting inputs. The source-generated Krux and SeedSigner vectors now
also exercise each client's transport for all five Jars paths and bond funding.
The shared Rust verifier continues to enforce the reviewed transaction, change
and unified signatures. Physical camera/signing acceptance and hardware bond
withdrawal remain open; a supported QR encoding alone does not establish signer
support for a bond script. Jam's server wallet and a selected Krux wallet retain
separate keys, balances and authorization.

Validation passes: 121 Swift tests plus the final eight QR cases after adding the
unpadded-base64 rejection; 98 Android JVM tests with four live cases skipped;
seven shared Rust signer checks; and the hardware browser suite at 390/840/1280px.
The browser suite includes 22 source-generated signer/transport vectors and the
shared malformed-input cases. This pass made no physical-device or live-payment
claim. `just checks` also passes.

## Reviewed bond withdrawals — 2026-11-16

The client implementation gate is closed for the server-owned Jam wallet. iOS,
Android and the shared desktop/StartOS/Umbrel UI can read a bounded bond inventory,
select one eligible bond, enter a destination and review the net recipient amount
and exact mining fee. The selected outpoint, whole input value and UTC unlock date
remain bound through pairing, preparation, approval, commit and recovery. A
withdrawal is a single-input sweep, with no change and no CoinJoin fallback.

Maturity comes from node median-time-past, not the phone or desktop clock. Frozen,
unconfirmed, immature and unsignable coins remain unavailable. The companion
rechecks ownership, maturity, confirmation, freeze state and the node's unspent
output before broadcast. Management-only pairings can inspect bonds but cannot
prepare or commit payments. A lost submission stays unresolved and is observed
through payment activity; a second commit cannot broadcast again.

Validation in this pass:

- 123 Swift tests and 100 Android JVM tests passed; four live Android cases were
  excluded. Eighteen shared inventory cases and forty payment-review cases cover
  eligibility, malformed data and changed review terms across native clients,
  Rust and browser validation.
- Fourteen REST tests passed, including exact withdrawal request mapping and
  pairing permissions. The pinned Jam suite passed 70 tests with one container-only
  test skipped. It exercises real CLTV signing against a synthetic chain, the
  exact maturity boundary, changed value/confirmation/freeze/spent state and a
  lost delegated submission with one broadcast.
- The browser payment suite passed direct, CoinJoin, bond funding and withdrawal
  flows at 390 and 1280 pixels, plus the broader Jars browser regression suite.
  Native iPhone and Duo active-display entry checks, plus Android funding/withdrawal
  review checks, cover fixed
  bond values, no CoinJoin switch and interrupted submission handling where the
  test supplies a transport. iOS entry previews deliberately cannot send. The Duo capture shows its compact
  display with the second display black; this run does not establish unfolded
  or hinge-transition visual acceptance.
- Native iOS/Android builds, three package-generator checks and `just checks`
  passed. Initial native UI assertions were corrected to select the merged iOS
  accessibility value and the Android button rather than its matching title;
  the screenshots did not show a payment-state or value defect.

This is not live withdrawal acceptance or production readiness. Installed-host
pairing, a live matured-bond withdrawal and confirmation/recovery acceptance remain
open. No production wallet was changed and no test payment was made. Krux and
SeedSigner remain separate signing wallets: this flow neither imports their keys
nor claims support for their unresolved CLTV withdrawal review/signing gates.


## Native daemon lifecycle prerequisite — 2026-11-16

The current native Apple Silicon binary was rebuilt with the shared embedded web
UI and bundled SQLite. Its unfunded acceptance harness now rejects a competing
instance on a different port, verifies that the live instance's discovery address
and owner authentication remain intact, kills only the test child, and restarts
without deleting stale lock files. A malformed saved credential fails closed and
is not silently regenerated. The expanded checks passed, together with shared UI
asset/entropy checks and `just checks`. No wallet keys or payments were created.

The Linux backend workflow now builds and runs this same prerequisite; run
`44013947112` passed at `ab609bc`, including the new native daemon smoke test. This does not close native launcher, bundled
Jam/Tor lifecycle, Windows ACL/runtime, signing, installer, upgrade or funded
backup/recovery gates. The earlier bond-withdrawal revision b1a92db also passed
bundled Jam CI on AMD64 and ARM64, the full browser workflow and backend CI.
Android API 35 passed, while API 36 failed as detailed below.


## Android API 36 visibility evidence — 2026-11-16

Android run `44013095502` at `b1a92db` passed native builds for both architectures
and the API 35 app job. API 36 failed nine Jars cases at the active-window check,
after their Compose assertions. The available artifacts do not establish which
window covered the fixture. This is an unresolved failed gate, not evidence of
successful visible UI or a confirmed app crash.

The Jars screenshot helper previously wrote to app-specific storage, which the
Gradle runner removes and the CI artifact collector does not retrieve. Fixture
screenshots now use the existing public test-image directory. A blocked capture
records the screen plus package/window metadata and fixed system-dialog categories,
then fails with the original timeout as its cause. It does not dismiss dialogs,
retry cases or accept hidden Compose content. A negative-control test covers the
fixture with the launcher and verifies that capture fails and preserves evidence.

The ten existing Jars cases passed on the local ARM64 API 36 emulator; all eleven
cases passed after adding the negative control. The successful Gradle run retained
funding, withdrawal and maker screenshots after app cleanup. This does not replace
the failed x86_64 CI result or physical-device acceptance. No live payment or
production app change occurred.

The complete local API 36 ARM64 class sequence subsequently passed all 46 cases
across 18 classes, including the one negative control. This exercises Jars after
the preceding recovery and bridge cases, matching the CI ordering. The app was
absent after Gradle cleanup and fixture images remained available. The x86_64 CI
run `44017675684` is pending; no failure was retried into a passing result.


## Android launcher failure identified — 2026-11-16

Run `44017675684` at `0cf65d0` completed: native builds for both architectures and
the API 36 app job passed. API 35 failed nine Jars capture checks. The newly retained
screenshots show **Quickstep isn't responding** over the app; privacy-safe metadata
also identifies an Android not-responding dialog. The negative control passed. This
identifies the obstructing process in this run; it does not prove the cause of the
earlier API 36 failure or establish emulator stability.

The workflow inherited `-gpu swiftshader_indirect` from the emulator action while
running emulator 37.2.13. Android's [graphics acceleration documentation](https://developer.android.com/studio/run/emulator-acceleration)
lists that mode as deprecated since 36.4.9. The workflow now explicitly selects
supported `-gpu swiftshader`, keeping the same API matrix, cold boot and test order.
Quickstep is also a named diagnostic category. No ANR dialog is dismissed, test
failure ignored, assertion removed or failed case automatically retried. This is
a renderer compatibility change to validate, not a confirmed launcher-ANR cure.

The supported renderer booted on native macOS with emulator 37.2.13; its log
selected ANGLE/SwiftShader, unlike the earlier legacy GLES path. All eleven Jars
cases passed on the isolated ARM64 API 36 emulator, including the blocked-window
negative control. Kotlin compilation, workflow YAML parsing and `just checks`
passed. The new Linux x86_64 API 35/36 CI run is still required.


## Bond withdrawal confirmation race — 2026-11-16

A new real-signer/API regression reproduced a validation gap: the wallet cache
could retain a confirmed bond while the final node UTXO read reported it as
unconfirmed. Commit checked the cached confirmation count but only compared value
and script in the node result, so the synthetic request was submitted.

Commit now also requires a positive integer confirmation count in that final node
result. Zero, negative and malformed counts reject before the journal's submission
boundary and before broadcast. The review remains prepared; once the node confirms
the input, a separate explicit commit of an otherwise valid review can proceed.
This applies to the shared Jam host used by every client and is mirrored to the
Android branch. It does not enable an automatic payment retry.

The regression failed before the fix and passes afterward. The complete pinned
Jam suite passes 71 tests with one container-only skip (72 total), using synthetic
chain data and the real signer. Live chain reorganization, installed-host withdrawal
and confirmed settlement acceptance remain open; no funds were moved.


## Encrypted Jam volume restore prerequisite — 2026-11-16

A new pinned-runtime test copies a quiescent Jam data directory containing a real
encrypted wallet, registered fidelity bond, TLS files, wallet history and SQLite
payment journal into a fresh directory. The original wallet and journal are closed
before the copy. The restored daemon rejects the original owner token and phone
payment delegation, checks the wallet password, and derives the same wallet
identity by decrypting the saved file rather than injecting a wallet object.

An uncertain bond withdrawal survives the restore with the same reviewed outpoint
and wallet identity. Repeated commit remains observation-only; cancellation and a
replacement preparation are rejected. Observing the exact original transaction
resolves the record to submitted without a second broadcast. The encrypted file
remains unchanged, the bond registry and TLS certificate survive, and private key
and wallet file modes remain restricted. Old pairing credentials remain invalid
after unlocking. No secret values are printed by test assertions.

All 73 Jam cases completed locally: 72 passed and one container-only case was
skipped. `just checks` passed. Chain reads/broadcasts and background sync are
synthetic; wallet encryption, file loading, signer, HTTP authorization and journal
persistence are real. This is a Jam component prerequisite, not full StartOS/Umbrel
four-volume backup, live chain rescan, power-loss or installed-package acceptance.


## CI acceptance follow-up — 2026-11-16

Android run `44020561208` at `98a1116` passed both native architectures and the
complete API 35/36 app jobs with the supported renderer. The earlier Quickstep
failure remains in the evidence; no assertions or failure dialogs were suppressed.
This resolves the outstanding CI run failure, not physical/foldable or sustained
emulator reliability acceptance.

Bundled Jam run `44023055068` at `2d43c43` passed on Linux AMD64 and ARM64,
including the encrypted-volume restore regression. No package was deployed or
published. The live, installed-host, physical signer, backup/rescan and signed
native distribution gates listed above remain open.


## Packaged supervisor shutdown prerequisite — 2026-11-16

The managed-chain supervisor now has unfunded process-level tests for normal
SIGTERM shutdown and unexpected wallet exit. Each starts the real supervisor with
three isolated Python child processes standing in for the wallet, chain adapter
and Tor. No node or network is contacted. The checks verify that all owned children
receive termination, are reaped, and leave no live PIDs; an unexpected wallet exit
preserves its failure status. Failure cleanup is restricted to the test's separate
process group.

Four supervisor tests and three existing Tor policy tests passed on native macOS,
along with `just checks` and workflow YAML parsing. The backend CI now runs these
checks without invoking package publication. This does not establish installed
StartOS/Umbrel upgrade behavior, actual Tor recovery, Jam service lifecycle or
Windows supervisor support; those acceptance gates remain open.

## Native desktop listener discovery prerequisite — 2026-11-16

The daemon now accepts `--port 0` (or `BARKD_BIND_PORT=0`) and reports the actual
OS-assigned listener address. This lets a future native launcher avoid reserving
and releasing a port before starting its child. Fixed ports remain supported.
The local discovery file is published only after binding succeeds; a bind failure
preserves the previous address and authentication. Unix updates replace that file
atomically, so a restarting daemon does not expose partial discovery contents.

The unfunded native harness exercises this through real HTTP requests across
graceful and forced restarts, plus a deliberately occupied fixed port. It retains
authentication, origin and duplicate-instance checks. The native Apple Silicon
harness, five daemon and four connection tests, and 82 REST tests passed (one
existing REST test ignored), along with `just checks`. The connection test fixtures
now distinguish concurrent calls within a clock tick after their previous
timestamp-only names collided during validation. Native launcher/browser
handoff, Windows atomic discovery/ACLs, bundled runtimes and signed OS installers
remain required; this prerequisite does not close those gates.

## Desktop daemon ownership layer — 2026-11-17

The Linux/macOS runner module now owns one daemon process under a private
application root. Its launcher lock lives outside the wallet directory, so wallet
deletion cannot remove it. Startup uses an OS-assigned loopback port, drops
inherited service/proxy/loader overrides, and requires fresh discovery plus the
owned child's PID before sending authenticated readiness requests. It rejects
redirects, shared or symlinked storage and duplicate launchers. Startup failures
and normal close reap only its own child; independently started daemons are left
running. A required forced shutdown returns a recovery warning.

Eight policy and real-child tests pass on native Apple Silicon, along with
`just checks`, workflow parsing and whitespace checks. The tests use empty
temporary storage and no node calls or payments. Linux backend CI now runs them
against its built daemon; the preceding listener-discovery revision passed CI
run `44028126712`. This does not establish Windows support or OS ACL acceptance.

The module is not yet a visible desktop application. Browser authentication,
first-run network/service configuration, packaged interpreter delivery, abrupt
shell-death recovery, bundled Tor/Jam and signed installers remain open. No
installed wallet, production service or funded device was modified.

## Desktop launcher crash cleanup — 2026-11-17

Managed desktop daemons now opt in to `--exit-on-stdin-close`. The launcher keeps
an otherwise unused pipe open; closing the app or killing the launcher closes
that pipe and requests graceful daemon shutdown. A dedicated OS reader avoids
holding Tokio runtime shutdown open while a live launcher still owns its pipe.
Wallet opening can be cancelled, and the main signal listener also responds to
launcher cancellation. Server-package and manual launches retain the default
behavior because the flag has no environment-variable equivalent and is off by
default.

Eleven runner checks pass on native Apple Silicon, including a real launcher
SIGKILL followed by daemon-lock release and authenticated restart, SIGTERM while
the lifetime pipe remains open, and explicit recovery errors for an unresponsive
owned child. Seven daemon unit tests, four connection tests, the existing native
HTTP/authentication smoke test and `just checks` pass. All data was temporary and
unfunded. The previous ownership-layer CI run `44031612614` passed on Linux.

This verifies idle-daemon crash cleanup, not active payment/request draining or
bundled Tor/Jam shutdown. Those checks, the visible desktop shell and browser
handoff, Windows support, signed installers and other platform acceptance gates
remain open. No funded wallet, installed service or payment was changed.

## Desktop browser sign-in handoff — 2026-11-17

The managed daemon now provides an explicit desktop-only browser sign-in path.
The launcher authenticates a local request to issue a random, in-memory code;
the code expires after 60 seconds, replaces any previous pending code and can be
redeemed only once. It is distinct from the saved owner credential. The browser
removes the fragment before loading the rest of the UI and redeems through a
same-origin POST. Exact Host/Origin checks, bounded request bodies and no-store
responses protect the exchange. Automatic sign-in keeps the returned credential
in memory rather than browser storage. Expired or interrupted handoffs require
opening a new link; they do not automatically retry.

The routes require explicit `--desktop-handoff` and the launcher lifetime flag.
Remote binding, disabled authentication and disabled UI are rejected before
wallet opening. Ordinary server launches retain their existing login flow and
have no handoff routes. Shared source and browser behavior are mirrored to the
Android branch; mobile node authentication is unchanged.

Validation passes: 86 REST tests (one existing test ignored), seven daemon and
four connection tests, twelve real-process runner checks, ordinary native daemon
smoke checks, web contracts and existing manual first-run browser flows. Ten new
browser scenarios cover success, expiry, interrupted exchange, malformed codes
and nonlocal pages at phone/desktop widths. A native Apple Silicon daemon and
isolated Chrome window also completed the actual exchange into empty-wallet
setup, with no credential in the final URL, input field or session storage. No
wallet keys were created and no node/payment operations ran. `just checks` passes.

This implements the handoff transport and shared UI entry, not a signed desktop
application. An OS-visible launcher/browser-opening action, installed browser
acceptance, first-run service configuration, bundled Tor/Jam, Windows support,
signing and the remaining funded/hardware/restore gates remain open.

## Native macOS development launcher — 2026-11-17

The AppKit preview now has a visible startup/ready/open/retry flow and uses the
one-time handoff to open the user's default browser. A private stdio helper owns
the daemon, accepts only bounded open/quit commands, and reports unexpected wallet
exit promptly. Its output carries a single-use URL only when requested; owner
credentials are not sent to the shell. UI event processing preserves error/exit
order, and startup/shutdown waits do not block AppKit. Closing the window or
quitting closes the lifetime chain; the preview uses a separate data root.

The native Apple Silicon preview was compiled, ad-hoc signed and signature-checked.
Its real window was visually inspected. Open Wallet launched Brave into unfunded
wallet setup with the fragment removed. Stopping only the isolated QA daemon
produced Try Again; retry returned to Ready. Closing the window exited the app
and daemon, released the lock and left no wallet keys. The test browser tab was
closed without changing existing wallet tabs. Five bridge process tests pass,
including EOF, unknown/oversized messages and unexpected daemon exit; backend
CI now runs them. A separate macOS job compiles the shell with native Apple tools.

This is development packaging, not a release candidate: its configured Python
interpreter is external, signatures are ad-hoc, and Developer ID/notarization,
bundled Tor/Jam, older OS/Intel execution and clean install/upgrade acceptance
remain open. Linux/Windows visible shells, shared desktop multiple hot profiles
and the remaining platform/payment/hardware/restore gates are still required.


## Mobile backup validation parity: 2026-11-17

Android previously used coercing JSON getters for the archive version and other
metadata. A fractional or string version could reach the version-1 restore path;
missing display identity/date fields were also accepted. A dedicated validator
now checks the schema before opening or changing a wallet. iOS and Android share
a public encrypted fixture and 27 malformed-archive cases covering field types,
required metadata, network/version, UTF-8 field bounds, canonical base64, seed
length and empty recovery state. Optional seed words may still be absent in old
version-1 files. Native seed/database ownership validation remains mandatory;
legacy walletID metadata is not ownership proof.

Android reports malformed payloads with a generic error without retaining the
JSON parser exception, which can include the source document. Both writers
account for header, nonce and authentication tag within the 64 MiB wire limit.
iOS retains its existing less-than-32-MiB database export allocation guard. This
validation change did not add app payment records or credentials. The later
native send journal below advances the archive payload to version 2.

Validation: five Swift backup tests and seven Android unit tests passed, including
the common CryptoKit-produced AES-GCM fixture, malformed metadata and parser-error
redaction. An unfunded API 35 ARM64 emulator passed the native rejection test: five
malformed metadata variants were rejected by both check and import, with direct
JNI evidence that the active wallet stayed open and its selection was preserved.
Wrong-key, duplicate-wallet and damaged-database rejection also passed in that
test. Native Xcode simulator build and bundle verification passed; just checks
passed. No physical-device or funded restore was performed.

The portable app-recovery envelope described above remains an open release gate.
It must bind native-wallet and remote-node records separately, preserve uncertain
outcomes and references, and never restore a spending approval or replay a send.
These validation checks do not establish complete cross-platform recovery.


## Mobile send rejection versus uncertain submission: 2026-11-17

An expired or changed Ark/on-chain quote previously surfaced as a generic
send error. Android could persist an unknown outcome for a request that never
reached signing or submission; iOS also told the user to check an uncertain
payment. The shared mobile engine now returns `not_sent` for these side-effect-
free review failures, a disconnected reviewed session, and an on-chain review
whose inputs are no longer available. Rejection consumes the affected approval,
so another send still requires a new review. Existing iOS and Android callers
already handle `not_sent` separately from uncertain outcomes.

A missing or consumed quote remains uncertain: an earlier submission may have
consumed it and lost its reply. Seed/session authorization also remains outside
the conversion. Errors at or after transaction signing, payment submission or
broadcast retain their existing
uncertain/pending behavior. This change does not retry anything, infer failure
from a missing receiver record, or make an earlier uncertain attempt safe to send
again. The native send journal below supersedes the view-local iOS warning for
new ordinary sends. Other payment paths and complete portable app recovery remain
open gates.

Validation: the shared mobile Rust suite passed 32 tests with one existing
ignored case. New unfunded dispatch cases cover expired/changed reviews, disconnected
sessions and wrong-seed rejection, while keeping missing/consumed approvals
uncertain. Rebuilt ARM64 libraries passed one isolated native iOS simulator
bridge case and two Android API 35 JNI boundary/recovery cases, including the
missing-review negative control. Native Xcode compilation, simulator bundle
verification and just checks passed. No physical-device or live payment test was
performed; no funded wallet or production service changed.


## Durable native mobile send attempts: 2026-11-17

Ordinary native on-chain and Ark sends now save an attempt in the wallet SQLite
DB before signing or submission. The record has a random attempt ID, the reviewed
recipient and debit, and the available transaction ID or payment hash. Its owner
binds the network and full public master key, not the short wallet fingerprint.
A missing reply, damaged record or failed status check never authorizes a replay.
The engine rejects another ordinary quote or send while the attempt is unresolved.

Both mobile clients load the saved attempt before another ordinary send. iOS
shows a status action instead of another confirmation. Android retains older independent
warnings: a newer native receipt cannot clear a different payment. Neither client
restores an approval. Status checks read existing Lightning settlement evidence
or query chain transaction status. They do not submit or drive a payment. A missing
transaction is still unknown. Mempool presence is submitted, not completed.

Reviewed on-chain fee replacements add their transaction IDs at the existing
durable RBF commit boundary. The record retains the original and each replacement;
confirmation of any candidate can resolve it. A failed journal write prevents
that replacement from reaching native persistence or broadcast. Original recipient
and replacement validation still apply. Successful Ark replies retain their
existing invoice and movement fields in addition to the new recovery fields.

New encrypted mobile archives use payload version 2 and include this native
journal through the existing SQLite snapshot. Version-1 archives remain readable.
Old app readers reject version 2 rather than silently ignore its replay protection.
The adapters check native recovery support before importing or exporting version 2.
Restore validates the journal owner and shape before installing the database.

This closes only part of the portable-recovery gate. Older Android app warnings,
remote-node records and credentials, and Bridge conversion history remain local.
Board, hardware-signing and exit paths need equivalent end-to-end review. An Ark
attempt that lost its reply before obtaining a reference can remain unresolved;
there is no automatic retry or administrative clear action. Only one ordinary
native payment can be unresolved at a time, including an unconfirmed on-chain
send. Live interruption/settlement and funded device acceptance remain required.

The previous backend CI run `44052331462` passed at `7c00daf`. Android run
`44052331424` passed API 35. Its API 36 retry passed the earlier NDK download stage
but failed when a Quickstep not-responding dialog blocked the UI. That run remains
failed; the visibility guard was not relaxed. Fresh candidate CI is still required.

Validation: 38 shared mobile Rust tests passed with one existing ignored case;
eight RBF safety tests, five Swift backup tests and 106 Android JVM tests passed
(four live cases excluded). Six isolated iOS native profile/session tests passed.
Android API 35 passed two JNI boundary/recovery, three wallet-selection and five
backup/restore assistance cases. Native ARM64 libraries rebuilt for both mobile
platforms; Xcode bundle verification and just checks passed.

The iOS saved-send UI test passed and its screenshot was inspected. Five Android
payment-flow cases passed on a fresh, unfunded API 35 phone emulator, including a
visible saved-payment screen with its amount, latest replacement and status action,
without send/review controls. The new test requires the app to own the active
window and exports its fixture screenshot through MediaStore. Earlier semantic
assertions passed behind a System UI ANR in the older AVD; those captures are not
accepted. The new visibility check correctly rejected that AVD, including after
cold boot and a software-rendering/memory change. A fresh phone AVD passed with
software rendering. This does not resolve the separate failed API 36 CI gate.
No live payment, physical-device change, deployment or publication occurred.


## Exact mobile recovery references: 2026-11-17

Native Ark-funded Lightning sends now use the core's existing pre-submission
observer. It saves the resolved invoice hash before a new action checkpoint or a
resumed payment drive. This covers offers, Lightning addresses and LNURL requests
whose hash is not available when the user first reviews the destination. A lost
send reply can no longer be the only place that carried this reference after
submission. The callback is bound to the saved wallet owner and attempt ID. A
changed hash, failed write or delayed result after a verified outcome is rejected.
The desktop submission flow already uses this observer; its behavior is unchanged.

On-chain recovery now retains the transaction that actually confirmed separately
from the original transaction and proposed RBF replacements. The original can win
that race. Both mobile receipt selectors show the confirmed candidate, rather
than always showing the newest proposal. Confirmation must name an original or
recorded replacement; a different transaction cannot resolve the saved attempt.
Older completed receipts with multiple candidates and no selected confirmation
omit the transaction ID instead of guessing. They remain readable. This reference
fix does not compute the final mined fee: total_sat remains the latest reviewed
debit. iOS completion guidance now also uses a completion icon and message.

The shared desktop replacement UI still distinguishes submitted from confirmed;
its separate submission records retain the exact replacement ID. The mobile
receipt-selection bug does not require a change to that path.

Failed Lightning movements are deliberately not used alone to clear a mobile
attempt. They can also describe HTLCs entering an exit, and an action's payment-
hash index can outlive an earlier attempt. A timeout, missing checkpoint or old
failed movement is not proof that the current attempt can be repeated. Direct Ark
and offboard correlation, failures before the observer, complete portable node/
Bridge recovery and live settlement acceptance remain open.

At da1dd97, Android CI `44060825841` completed both native ABI jobs, but API35 failed
before app tests because Gradle could not resolve the pinned Compose plugin 2.2.10.
API36 and backend CI `44060826258` were still running when this change was checked.
This is separate from the earlier emulator ANR failure. Dependency pins and test
visibility guards remain unchanged; a passing current-source CI run is required.

Validation: 40 shared mobile Rust tests passed with one existing ignored case.
The core observer-failure and changed-invoice/amount tests both passed. Four Swift
receipt tests and 107 Android JVM tests passed (four live cases excluded). Tests
cover either RBF candidate confirming, foreign/changed references, reopen/legacy
records, reference-write failure and delayed callbacks after a paid result. Two
iOS fixture UI tests passed for unresolved and completed recovery screens, with
no send/review controls. Native ARM64 builds, the Android debug package, native
Xcode build, iOS bundle verification and just checks passed. Android receipt
selection was unit-tested and compiled in this pass; its screen was not rerun on
an emulator. No live invoice, transaction confirmation, funded device operation,
service restart or publication was performed.

## Direct-Ark mobile send recovery: 2026-11-17

Ordinary mobile sends to an Ark address now save the exact native action ID before
the core creates its checkpoint or submits the payment. The shared Rust path
retains the reviewed maximum debit. iOS and Android can look up that action's
movement after an interrupted reply or backup restore without finding a payment
by recipient/amount or submitting another send. This uses the same tracked core
API already used by desktop submissions.

A returned movement ID alone no longer produces a completed mobile receipt.
Both the immediate reply and recovery check require the exact action's successful
direct-Ark send movement, with the expected subsystem, direction and amount.
Pending remains pending; missing, failed or canceled movements remain unresolved.
These outcomes do not establish that funds can safely be sent again. Status
checks read existing evidence and do not drive the action. iOS also distinguishes
an uncertain receipt from a submitted payment, matching Android's existing policy.

Validation: 42 mobile Rust tests passed, with one existing live test ignored.
Coverage includes immutable action references, failed storage before submission,
abrupt process exit, backup/restore without restoring approval, incorrect movement
types and failed/canceled outcomes. Four Swift receipt tests passed. Native ARM64
iOS and Android libraries rebuilt; the native Xcode simulator build, two iOS
recovery UI tests, two Android JNI tests and two Android settings/wallet-switch
tests passed. iOS bundle verification and repository checks passed. Android UI
testing used an unfunded API 35 emulator, with foreground-window checks before
accepting screen captures. No new live payment or physical-device test occurred.

Backend CI at the preceding revision passed. Both API 35 and API 36 Android CI
jobs at that revision reached a stale backup-screen copy assertion after the
earlier dependency/emulator failures. The assertion now checks both saved native
sends and the recovery data still excluded from the backup; the revised test
passed locally. Fresh CI must pass before this gate is accepted.

This does not close direct-Ark live-delivery acceptance, Ark-to-onchain withdrawal
action correlation, pre-callback failure recovery, portable remote-node/Bridge
recovery, or the installed-host, hardware, consensus and signed-distribution
gates. No release candidate was published or deployed.


## Ark withdrawal recovery and review boundary: 2026-11-17

Backend CI and both API 35/36 Android jobs passed at `46e938e`, including the
updated backup-screen assertion. These passes precede the withdrawal changes
below; current-source CI remains required.

The shared mobile engine now retains an exact offboard action before the native
checkpoint can lock or spend inputs. New tracked core entry points preserve
explicit Send Max inputs or the requested fixed amount. Immediately before
checkpoint creation, the mobile observer rechecks the constructed action's
recipient, receive amount, total fee including recovery reserves, and saved
attempt. An increased debit, changed recipient/amount, overflow or failed receipt
write rejects submission. The existing untracked public APIs retain their behavior.

A lost reply can now be reconciled through the exact action's movement and its
recorded signed/adopted transaction. The transaction reference is saved before a
chain lookup, so an unavailable chain source cannot erase it. A movement ID,
failed/canceled movement or missing transaction does not prove confirmation or
permit a new send. Confirmation still requires chain evidence. Backup/restore
retains this action reference without restoring approval. Status checks never
submit or drive a payment.

The shared core also retains transaction metadata when adopting an offboard found
on-chain after a lost finish reply. Previously this path could remove the final
checkpoint without leaving the transaction reference in movement history. Adoption
now rejects a chain response with a different transaction ID and persists the
reference before advancing; this applies to every platform using the core.

Validation: 44 mobile Rust tests passed with one existing live test ignored;
291 existing shared wallet tests and one new submission-boundary test passed.
The new boundary test proves a failed observer leaves no withdrawal checkpoint or
movement, releases its lock and preserves another action. Mobile tests cover review
changes, storage failure, immutable references, conservative reconciliation and
backup restore. Native ARM64 Apple/Android libraries and app builds passed, as did
six iOS native tests, two Android JNI tests, bundle verification and repository
checks. The first Android attempt ran before the emulator completed booting and
failed fixture creation with permission errors; it is retained as failed evidence.
After boot completion and an unlocked user-storage check, both cases passed.
iOS reported thread-priority inversion warnings during native fixtures; there was
no test failure, but this is not performance acceptance.

Still open: live withdrawal settlement, recovery for failures before the action
observer or after a rejected review, and desktop withdrawal review parity. The
shared desktop UI currently confirms "Fees apply" for withdraw-all, without an
exact receive amount/fee approval; it needs a bound quote and commit flow using
the selected inputs. Do not treat the mobile guard as fixing that desktop flow.
Portable node/Bridge recovery, installed-host/Jam lifecycle, physical signers,
current-source consensus and signed installers remain required. No funded device,
production service or release candidate was changed in this pass.


## Desktop withdrawal approval and recovery: 2026-11-17

The desktop withdrawal review gap identified above is fixed in source. The shared
StartOS, Umbrel and desktop web UI now obtains a 60-second quote with an exact
receive amount, withdrawal fee, total Ark debit, selected input count and its own
on-chain destination. A structured review keeps these details and confirmation
controls visible at the tested phone, foldable and desktop viewport sizes. An
older host cannot fall back to the unreviewed withdraw-all endpoint.

The new authenticated prepare/commit contract binds approval to one loaded wallet,
one quote and the exact selected VTXOs. Approval is consumed once. Immediately
before the initial checkpoint, it rechecks expiry, destination, amount, fee,
recovery reserve and input identity against the constructed action. A weak wallet
reference prevents a pending quote from retaining an unloaded wallet. Browser
commits use the durable submission journal, saving the action ID before the
checkpoint. A lost reply retains an unresolved receipt and cannot automatically
repeat the withdrawal. Submission is explicitly shown as pending confirmation.
Legacy offboard APIs retain compatibility; they are not used by this new UI.

Validation: 89 REST tests passed with one existing ignored test. The new browser
suite passed at 390 x 844, 840 x 1000 and 1280 x 1000, covering review contents,
cancellation, malformed quotes, old hosts, wallet locking, submitted-versus-
confirmed status and lost replies without replay. Screenshots were visually
inspected at compact and desktop sizes. Existing boarding and saved-submission
browser regressions passed. The OpenAPI contract and Rust client were regenerated;
repository checks passed. These tests use unfunded fixtures, not installed hosts
or live settlement. Backend and both Android API 35/36 CI jobs passed at the
preceding revision `27e0296`; this patch still needs current-revision CI.

Live withdrawal settlement and installed-host acceptance remain open, along with
pre-observer/rejected-review recovery, portable node/Bridge recovery, Jam lifecycle
and pairing, physical signers/foldables, current-source consensus and signed
installers. No production service, funded device or release candidate was changed.


## Mobile withdrawal rejection recovery: 2026-11-17

Backend and browser CI passed at `d7bd937`, validating the preceding desktop
withdrawal changes. The shared iOS/Android engine now also resolves a withdrawal
rejected before its submission observer returns successfully. Previously a final
fee-review rejection or preparation error could leave an unresolved payment that
blocked a fresh review even though no checkpoint had been created.

The new outcome uses evidence from the original completed call. It records
`not_sent` only after that call returns an error before authorization and the
same saved attempt has no payment/action/transaction references. The resolution
must commit to durable storage before another send is allowed. A failed write,
a changed attempt, any recorded reference or an error after authorization keeps
the attempt unresolved. Restored receipts cannot combine `not_sent` with a
payment reference. Successful withdrawals remain submitted until chain evidence
establishes confirmation. Both mobile interfaces already handle `not_sent` and
require a fresh review; no automatic resend was added.

Validation: 47 shared mobile Rust tests passed with one existing live test ignored.
New cases cover review rejection, failed resolution storage, a fresh subsequent
attempt, stale completion, reference conflicts, restored contradictory state and
submitted-versus-confirmed status. The existing core boundary test passed: observer
failure prevents checkpoint creation and releases the action lock. Final native
ARM64 Apple/Android libraries built, six iOS native tests and two Android JNI tests
passed, and iOS bundle verification and repository checks passed. The native tests
are regression checks, not live withdrawal acceptance. Apple still reports the
previously observed thread-priority inversion warnings; performance acceptance is
not implied. No funded device, production service or candidate was changed.

This closes completed pre-submission withdrawal errors in source. A terminated or
canceled call lacks that completion evidence and stays unresolved, including after
backup/restore. Interrupted-call recovery, other payment types, live settlement,
installed hosts, physical signers and signed release acceptance remain open.


## Desktop shutdown with interrupted uploads: 2026-11-17

Backend and Android API 35/36 CI passed at `5f6a599`, validating the preceding
mobile withdrawal rejection change. A new real-daemon test reproduced a separate
desktop problem: an unfinished HTTP upload prevented graceful shutdown until the
launcher forcibly killed its child. The reproduction used a fresh empty data
directory and never created a wallet or contacted a node.

Shared REST request-body reads now observe the server shutdown token. An
interrupted upload returns a body error instead of EOF, so a valid JSON prefix
cannot be misinterpreted as a completed request. The change does not cancel
handlers that already consumed their requests, alter payment receipts or bypass
request-size limits. This applies to the same REST server used by desktop and
host packages; the source is mirrored to the Android branch.

Validation: 92 REST tests passed with one existing ignored test, including
incomplete valid JSON rejection before handler dispatch, completion of an already
running handler and unchanged size limits. The native Apple-built daemon passed
all 13 managed lifecycle checks, five launcher bridge checks and the native daemon
acceptance harness. The new real-child case keeps the incomplete socket open while
the daemon closes cleanly, then verifies restart preserves authentication and no
wallet was created. The failure before the fix is retained as evidence. Repository
checks passed. No production service, funded wallet or installed candidate changed.

This is interrupted-upload acceptance on an isolated Apple Silicon daemon, not
active-payment or long-running-handler shutdown acceptance. Linux CI, installed
StartOS/Umbrel behavior, Windows ownership/runtime support, full backup/restore,
physical signers, live settlement and signed installers remain release gates.


## Desktop unclean-session recovery notice: 2026-11-17

Linux backend CI passed at `01945d3`, including the interrupted-upload shutdown
regression. The desktop launcher now preserves an advisory recovery notice across
unclean sessions. Previously a forced-shutdown warning could disappear while the
macOS window was closing, leaving no notice on the next launch.

A private, synced session marker is created under the application root before
starting the owned daemon. Only an observed clean close of a ready child clears
it. Unexpected exit, launcher death and forced shutdown retain it. Startup rejects
malformed, linked or shared marker files; a competing launcher cannot modify the
record. The stdio helper reports only a recovery boolean. The native macOS preview
shows Review Wallet and asks users to check Activity before another payment.
This marker is advisory: clearing it never clears payment receipts, changes a
payment's outcome or permits an uncertain payment to be repeated.

Validation: 15 managed-daemon tests and six stdio bridge tests passed with an
isolated native daemon. Cases cover crash/restart, forced shutdown, clean close,
authentication preservation and hostile marker files. The native Apple-built,
ad-hoc-signed macOS preview compiled and its recovery screen was visually inspected.
Closing that window stopped its QA daemon, cleared the advisory marker and created
no wallet. Repository checks passed. The first preview build attempt selected an
unavailable local Python path; rebuilding with the installed Xcode interpreter
passed. This remains a development preview with an external interpreter, not a
standalone signed distribution candidate.

Linux CI for this change, installed-host acceptance, active-payment shutdown,
Windows lifecycle/runtime support, bundled desktop Jam/Tor, live settlement,
physical signers and signed installers remain open. No production service,
funded device, payment or published candidate changed.


## Linux desktop shell implementation: 2026-11-17

Backend and native macOS CI passed at `b5a0a75`. A Linux development shell now uses
the same managed daemon, private storage, authenticated one-use browser handoff
and persistent unclean-session notice. Startup, daemon requests, browser opening
and shutdown run outside the UI thread. Explicit actions open the browser or retry
a stopped service; neither recovery nor startup automatically opens or repeats a
request. The browser accepts only the exact local handoff URL format.

The development packager embeds the native daemon and launcher modules, refuses
existing output directories, preserves paths containing spaces and invokes an
explicit external Python/Tk interpreter in isolated mode. It is unsigned and does
not establish standalone runtime delivery or installer acceptance.

Local controller tests passed with the native Apple-built daemon: valid/invalid
handoff URLs, open/close, crash/restart, preserved authentication and recovery
warning, and closing before startup without creating storage. Python syntax
checks passed. Linux graphical acceptance is newly wired into backend CI: build
the preview, execute its wrapper, exercise its packaged daemon/modules under Xvfb,
inspect compact-screen bounds and save screenshots. At `b74e959`, the Linux
controller and packaged GUI steps passed. Both screenshots were inspected: the
ready and 420px recovery layouts are legible and do not clip. The next change
shortens the heading to avoid an awkward wrap and keeps late browser callbacks
from replacing daemon failure messages. Its deterministic regression fails in
nine cases against the old code and passes with the fix; four local controller
tests and repository checks pass. At final implementation revision `7c38e61`,
Linux CI repeats the four controller tests and packaged GUI acceptance
successfully. Both final screenshots were inspected: the heading now fits on
one line, the recovery notice remains legible at 420px, and no controls clip.
This GUI test captures the browser handoff rather than opening a real browser.

The Linux installed default-browser, Wayland/accessibility and clean-machine
runtime checks remain open, as do Windows shell/runtime support, bundled desktop
Jam/Tor, installed StartOS/Umbrel acceptance, live settlements, physical signers and
signed distribution. No production service or funded device changed.

## Combined native browser acceptance: 2026-11-17

The desktop handoff now has a repeatable combined acceptance check using an
owned native daemon and isolated Chromium profiles. It verifies authenticated
empty-wallet setup at 390px and 1280px, removal of the handoff fragment, no saved
tab credential, refresh locking, real-server rejection of a consumed grant, no
automatic retry and successful use of a fresh grant. The runner also verifies
preserved authentication, clean shutdown and no wallet creation. Private handoff
codes travel only through stdin; failures report a fixed stage without credentials.

The combined check, existing ten browser fixtures, web contracts and repository
checks pass on the native Apple environment. Linux CI now runs the same combined
check against the packaged preview daemon and triggers on shared UI changes.
At `22c00ed`, the Linux combined check passed, as did the separate full browser
workflow. This does not establish installed default-browser integration, full
backup/restore, active-payment shutdown, bundled native Jam/Tor, signed
installation or any live settlement gate.

## Direct-Ark pre-submission rejection recovery: 2026-11-17

A direct-Ark send could fail during final planning or receipt storage and leave
the mobile wallet blocked by an unknown payment, even when that completed call
never authorized a submission. Both mobile platforms now record `not_sent` only
after the original direct-Ark call returns an error before its observer succeeds.
The durable update must still match the current wallet and attempt, contain no
payment reference and remain in an eligible state. Storage failure, a later state,
an existing reference, interruption or an error after authorization preserves the
recovery barrier. The user must review a new quote; no send is repeated.

This rule is specific to fresh direct-Ark actions. Lightning can resume an older
checkpoint and retains its conservative behavior. Previously interrupted or
restored unknown attempts are not cleared by the absence of an action reference.
The core submission boundary now has a regression that rejects the observer and
checks that no checkpoint or movement was created, an unrelated checkpoint is
preserved and the action lock is released.

Local validation: 50 mobile Rust tests passed (one existing ignored test), all
293 wallet tests passed, and repository checks passed. Native ARM64 libraries
built for iOS Simulator and Android. Six isolated native iOS tests and two JNI
tests on the unfunded API 35 emulator passed; the iOS bundle verifier passed.
These tests do not establish live settlement. Linux CI now includes the mobile
Rust suite and the direct-Ark boundary regression. Backend run `44106015465`
and Android API 35/36 run `44106015546` passed at `cf6214d`.
No funded device, production service or payment changed.

## Lightning receipt recovery on shared hosts: 2026-11-17

The shared desktop/StartOS/Umbrel submission wrapper already handles a fresh
Ark rejection before submission. Its equivalent rule was too broad for Lightning:
a resumed or previously paid invoice can fail before the current request's
observer runs. The host could then label the payment unsent and unblock a new
review. Lightning errors now remain unconfirmed until exact saved payment status
resolves them, both immediately and when checking a receipt after restart.
The original hash is retained; neither the original request nor a new send is
executed while unresolved. Mobile already preserves this uncertainty.

The regression fails with the original policy and passes with the fix, covering
receipts with and without an initial invoice hash and rejection of replay/new
requests. All 93 REST tests pass (one existing ignored test), along with repository
checks. Existing core tests exercise changed terms before the observer while
preserving the original checkpoint. These are offline checks, not live settlement.
A Lightning error without an exact hash can still require manual recovery; typed
proof of a fresh rejection and recovery of older receipts remain release work.
Previously stored `rejected` receipts are not retroactively reclassified.


## Active read shutdown acceptance: 2026-11-17

Backend CI run `44107194048` passed at `339e465`, including the shared-host
Lightning receipt correction above. The native Apple-built daemon now also passes
three real-process checks with an isolated HTTPS Jam fixture: graceful shutdown
allows an already-dispatched read to finish, while a forced shutdown preserves
the recovery warning. A launcher crash also lets the read finish, releases the
orphaned daemon's lock and preserves the warning. All restart paths preserve
authentication, create no wallet and do not replay the request. The normal case observes the listener
closing while the handler remains active, rather than relying on an arbitrary
sleep. The forced case uses a shortened test-only deadline.

The first test attempt used an invalid TLS fixture (a CA certificate as the server
leaf) and failed before the request reached its handler. A server leaf certificate
with an explicit temporary trust anchor fixes the fixture without weakening TLS.
The corrected native tests pass. Linux CI run `44110674308` passed at `38c05b6`,
including all three shutdown cases. This closes part of the long-running read acceptance, not active payment,
shutdown during settlement, launcher death during a funded operation, installed
Jam hosting or signed-distribution acceptance. Those release gates remain open.


## Mobile journal recovery after forced termination: 2026-11-17

A native subprocess test now terminates the payment-journal writer without cleanup
at six committed boundaries: before a submission observer, direct Ark, resolved
Lightning hash, offboard action, on-chain transaction and RBF candidate. Each case
runs with SQLite rollback journaling and WAL. The WAL cases retain an open
connection and verify that committed WAL records exist before termination.

All twelve cases recover the exact saved attempt and references, preserve the
reviewed amount and replacement fee, reject a different wallet owner and block a
new send while the outcome is unknown. SQLite integrity checks pass after reopen.
The full shared mobile suite passes 51 tests, with one existing ignored test, on
the native Apple host. Repository checks pass. The cases use synthetic records
and never submit a payment. This verifies process-crash persistence, not storage
power loss, physical iOS/Android termination or live settlement. Device and
portable remote-node/Bridge recovery acceptance remain open.


## Android emulator acceptance reliability: 2026-11-17

Backend run `44116104738` passed at `9d0cae9`, including the forced-termination
journal cases. Android run `44116105323` built both native architectures and the
app formats, but both API 35/36 UI jobs failed nine Jars captures. Saved screenshots
and visibility metadata identify a Quickstep ANR covering the app. Those failures
remain recorded; they are not passing UI acceptance.

The emulator runner now installs prebuilt APKs once and invokes each test class
directly, clearing only preview-package data between classes. This removes repeated
Gradle processes and package installation/removal from the UI run. It retains the
same classes, ordering, synthetic data isolation and visibility assertions.
A strict result parser checks class/name identity, start/finish pairing, totals,
unique cases and final completion; partial, failed, crashed or skipped-only runs
fail. Each run gets fresh reports. There are no automatic retries or dialog dismissal.

ANR event checks before and after every class reject an unhealthy emulator even
when semantic assertions pass. Failure artifacts include instrumentation output,
ANR events, last-ANR details, memory information and a screenshot. An initial local
run encountered a System UI startup ANR; its evidence is preserved. The new health
check rejected that same boot before dispatching any instrumentation. After a fresh
isolated boot with the build already complete, all 47 cases across 18 classes passed
on API 35 ARM64, including the Jars visibility negative control. Nine Python runner
checks and repository checks pass. This does not prove the root cause of the cloud
Quickstep ANR or permanent emulator stability. Android run `44123423227` at
`4454086` subsequently passed both native architectures and API 35/36 jobs, with
all 47 instrumentation cases across 18 classes passing in each emulator job.
The earlier failures remain recorded. No production service or funded device
was changed.

## Remote-node wallet isolation: 2026-11-17

The desktop/StartOS/Umbrel CLN/LND adapter stored node credentials, payment records
and review scopes under a four-byte wallet fingerprint. Distinct wallets sharing
that value selected the same storage; it also lacked a separate network binding.
New storage uses a domain-bound hash of the full public mailbox identity and
network. Reopening the same wallet preserves unknown receipts, while different
wallets or networks cannot inherit its connection or history. Bridge node funding
and status use the same storage check.

Old short-fingerprint directories lack ownership proof. The adapter refuses all
node operations when one exists for the current fingerprint, even if a new store
also exists. It leaves the older records intact rather than hiding unknown payments
behind empty history or automatically adopting credentials. Dangling legacy links
also block access. A reviewed legacy migration and installed-host upgrade test
are explicit release blockers; users must not delete or rename records to bypass
this check. This change must not be deployed to existing hosts yet.

Both the isolation and legacy-adoption regressions fail with the previous storage
rule. The corrected shared REST suite passes 96 tests with one opt-in live test
ignored; repository checks pass on the native Apple host. These synthetic storage
checks do not demonstrate a remote unauthenticated attack, live settlement,
portable backup recovery or a completed upgrade. Mobile node adapters and their
ABI are unchanged; this shared server fix is mirrored to the Android branch.

## Explicit recovery of older node records: 2026-11-17

Backend run `44127844822` passed at `b74ad9b`. The shared host UI now provides an
explicit owner-assignment flow for older node connections. Its review shows the
current wallet/network, saved node identity, payment count and unresolved sends.
Confirmation remains disabled until the user affirms both original-wallet
ownership and a complete host backup. These affirmations do not cryptographically
prove historical ownership or verify a backup archive; uncertain users must cancel.

The authenticated backend binds a single-use, expiring review to the full wallet
identity and digest of the exact original files. It rechecks under the node lock
and atomically publishes a private owner manifest without overwriting another
binding. Credentials, offers and payment records stay in place and unchanged.
The adapter thereafter requires that full identity even though the original
directory name is retained. Distinct wallets/networks, competing or expired
reviews, changed credentials/history, incomplete or linked records and separate
histories are rejected. Recovery never contacts a node or sends a payment.

Local REST validation passes 101 tests with one opt-in live test ignored. New
cases cover ownership/backup confirmation, changed files, a competing owner,
restart/lost reply, retained unknown receipts and linked/invalid data. Protected
route checks cover both recovery endpoints. Browser checks at 390/840/1280px
cover cancellation, disabled confirmation, lost response followed by read-only
reopening, preserved unknown status, no automatic retry and a late response after
locking. The compact phone review was visually inspected.

This supplies the explicit assignment flow, not complete installed migration
acceptance. Abrupt interruption before manifest publication may leave unexpected
temporary files; those require backup recovery rather than automatic deletion.
Older binaries ignore the owner manifest, so installed upgrade/downgrade policy,
full host backup/restore and interrupted-write acceptance remain release blockers.
No funded host was upgraded or assigned in this test pass.

## Node-owner assignment after process termination: 2026-11-17

Backend run `44135005990` and browser run `44135005997` passed at `6f23374`.
A new process-kill regression then reproduced a recovery defect at that revision:
termination before owner publication left a temporary file among node records,
which blocked a fresh recovery review as an unrecognized history file.

Owner records are now staged in a separate private directory outside payment
history. Interrupted staging never grants ownership; its files remain untouched
and a fresh explicit review can proceed. Linux and Apple publication requires
native atomic no-replace rename, with no hard-link fallback. Existing owner
records cannot be overwritten, and unsupported filesystems fail safely. The file
and affected directories are synced before successful completion. The direct
`rustix` dependency uses the already-locked version; no package version changed.

All 104 shared REST tests pass on the native Apple host, including four child
processes terminated without cleanup: after staging creation, after the staged
file is synced, after publication and after directory sync. Before publication,
ownership stays unset until a fresh explicit review is confirmed. After publication,
the same owner can reopen while reassignment is refused. Every case preserves the
original credential and unknown-payment bytes; another owner cannot access them.
Separate regressions reject existing publication targets and linked staging or
target paths. The old staging behavior fails the process-kill regression.

This is process-termination acceptance, not storage power-loss or installed-host
backup/restore acceptance. Unexpected files already in payment history still need
manual backup recovery. Windows ACL/durability acceptance, upgrade/downgrade policy
and the other coordinated release gates remain open. No funded host, physical
device, live payment or published package changed.

## Android emulator boot readiness: 2026-11-17

Backend run `44138984831` passed at `8166215`. Android run `44138985273`
passed both native builds and all 47 API 36 instrumentation cases, but API 35
failed before dispatching a test. Its retained ANR reports Quickstep had no focused
window. The home activity started at 17:52:30; the former emulator action injected
MENU immediately after the boot flag, and the ANR appeared at 17:52:35, before
Paperclip APK installation at 17:52:39. This sequence identifies a boot-readiness
gap; it does not prove that input timing explains every emulator ANR.

CI now owns its disposable emulator process and waits for an unlocked user and
three consecutive focused-home observations. It injects no boot-time input. Any
recorded ANR still fails the boot immediately, without log clearing, dismissal or
automatic retry. Existing named-test, completion, screenshot and ANR checks remain
unchanged. Cleanup terminates only the owned process group; occupied emulator
serials are refused. SDK/AVD creation uses a private per-job directory.

All 17 Python runner checks pass. A local cold boot on the isolated API 35 ARM64
fixture passed all 47 instrumentation cases across 18 classes, including Jars
visibility checks, with no recorded ANR and no emulator left attached after
cleanup. Repository checks pass. An initial local launch exposed an unsupported
user-state command; it was stopped before app tests, corrected and covered by a
regression. Both launch records are retained. The local image differs from CI's
default x86_64 images; API 35/36 cloud acceptance for this launcher remains pending.
No runtime wallet code, funded device, production service or payment changed.

## Relocated Lightning records: 2026-11-17

Android CI `44145561422` passed at `740d480`: both native architectures and all
47 instrumentation cases on each of API 35 and API 36, using the owned emulator
launcher. Earlier startup failures remain recorded; this pass does not establish
permanent emulator reliability or physical-device acceptance.

A new shared REST regression copies an isolated legacy node store to a fresh
location, both before and after explicit owner assignment. The assigned copy
retains the full owner binding; another wallet or network cannot inherit it. An
unassigned copy stays blocked until a fresh explicit review is confirmed. Approval
from the original path or from the previous process cannot assign the restored
copy. Partial staging is preserved but never adopted. Credentials and unknown
payment receipts remain byte-exact, with unknown outcomes unchanged; recovering
the copy does not alter the original snapshot.

All 105 REST tests pass on the native Apple host, with one opt-in live test ignored.
Repository checks pass. No runtime change was needed for this regression. This
is relocated-storage acceptance only: it does not validate a backup archive,
encryption, completeness, installed host backup/restore, filesystem power loss or
downgrade safety. In particular, a seed-only restore cannot replace the node
credentials and payment records, and an older binary does not enforce the new
owner manifest. Those release gates remain open.

## Native Jam child lifecycle: 2026-11-17

Backend CI `44149049987` passed the relocated-node checks at `70eba7c`.
The native Jars runtime now has an explicit Linux/macOS child entry point with
private-root ownership before initialization, verified loopback TLS, preserved
certificate identity, sanitized inherited configuration and stdin lifetime
shutdown. Readiness exposes only a public endpoint after application startup.
Incomplete TLS state is refused without automatic regeneration.

Seven new real-process tests cover verified HTTPS and untrusted-certificate
rejection, duplicate ownership, restart identity, early parent closure, signal
shutdown with the parent pipe still open, killed-child recovery, abrupt launcher
death and linked/shared storage rejection. The complete native Apple companion
suite ran 80 tests: 79 passed and one container-only test was skipped. No wallet or payment
was created by the new lifecycle checks. Existing signer tests use their synthetic
chain fixtures. Repository checks pass. Linux companion CI is pending.

This establishes a child-process prerequisite, not complete bundled hosting. The
desktop shells do not yet automatically launch this child. Native Python/runtime
delivery, Tor, restricted node RPC wiring, combined shell supervision and recovery,
mobile pairing, installed backup/restore, Windows ownership, signed packages and
live settlement remain open.

## Native desktop owns Jars: 2026-11-17

Companion CI `44153834552` passed on both Linux architectures at `d46cf05`.
The Linux and macOS development shells now optionally start their packaged Jars
entry point, verify its loopback certificate and capability response, and configure
the wallet's existing authenticated Jars proxy. Storage remains separate. Both
children are monitored; normal shutdown drains wallet requests before stopping
Jam. Any child failure preserves the recovery warning through explicit retry.

Seven real ownership/combined-proxy cases pass locally, alongside 15 existing
daemon ownership cases, three active-request shutdown cases, six shell-protocol
cases and four Linux controller cases. A native ad-hoc Mac package reached Ready,
opened its browser, read its empty Jars wallet list through authenticated verified
HTTPS, reported a deliberately killed QA Jam child, and displayed Review Wallet
after explicit retry. Closing its window released both locks and cleared the
warning. No wallet was created and no live node was contacted.

The preview includes the companion scripts but still uses an explicit external
interpreter. Standalone runtime delivery and full installed-host acceptance are
not implied by these results.


## Bundled macOS Jars runtime: 2026-11-17

The native development app now embeds its launcher helper, Jam Python runtime,
companion, crypto library and certificate authorities. Its runtime configuration
contains no external interpreter path. Build inputs record package versions and
crypto hash; Python and secp256k1 notices accompany the package. Native helper
bundles use standard macOS resource/framework layouts and are verified before
assembly.

Packaging tests found two real failures: bytecode writes changed sealed app
resources after launch, and an explicit ad-hoc identity accidentally enabled
hardened library validation without a Team ID. Entry points now suppress bytecode
writes, and preview helper signing uses the tool's ad-hoc mode. This does not
weaken TLS or substitute ad-hoc signing for release signing.

All 13 actual Jars/wallet/helper lifecycle checks pass from a relocated app in a
path with spaces while reads from Homebrew, `/usr/local` and the original app
are denied. Strict deep signature verification passes both before and after
execution. Native AppKit QA also reaches Ready under dependency isolation,
queries its owned Jars service through the authenticated wallet TLS proxy, and
closes with released locks and no recovery marker. No wallet or payment is created.
Repository checks pass. The prior `113b86d` backend, Jam and native-shell CI runs
all passed. These checks establish a bundled Apple Silicon development runtime;
they do not establish Developer ID/notarization, Intel/older-OS installs or live
settlement acceptance.


## Linux launcher runtime packaging: 2026-11-17

The Linux preview builder now accepts a frozen Python/Tk launcher instead of
requiring a user-installed interpreter. Its native build script also emits a
separate frozen QA runner for the same window code. CI builds with pinned
PyInstaller 6.22.3, relocates the package, checks its wrapper, and exercises the
frozen window under Xvfb. The QA runner is excluded from the installed package.
The application restores the system library search path for its explicit
`xdg-open` child without mutating the launcher's environment.

Five local controller checks pass, including the frozen browser environment and
real owned-daemon crash/retry. Script syntax and repository checks pass. Native Linux CI `44159594890` subsequently passed the bundled-runtime build,
relocated wrapper check and frozen Xvfb window test. This verifies the Python/Tk
runtime on Ubuntu 24.04. The complete backend run also passed, including
real Chromium handoff checks. Installed desktop/browser acceptance, Jars/Tor and
signing remain separate work.


## Native Windows storage prerequisite: 2026-11-17

A separate Windows storage module now creates private user/SYSTEM ACLs, verifies
existing ownership and access without rewriting permissions, rejects junctions
and hard-linked files, holds ancestor handles during operations, and takes a
nonblocking kernel file lock. Eight native Windows tests pass in run
`44161030772`, including competing-process rejection and lock release after a
killed child. The module is not yet connected to a wallet launcher.

The Windows daemon build now uses Rust 1.91.0, protoc 36.2.0 and checksum-verified
Boost 1.85.0 headers. An initial runner-image dependency assumption failed before
compilation and was removed. The storage test also caught Windows constant-module
and elevated-fixture ownership mistakes; neither permission validation nor
link rejection was relaxed. Native daemon compilation remains in progress at
this checkpoint. No storage, credentials or accounts outside disposable CI
fixtures were touched.


## Desktop artifact traceability: 2026-11-17

The native preview builders now retain the actual copied daemon version/hash,
helper runtime dependency versions, checkout revision and individual source
fingerprints. Source mutation during helper assembly aborts packaging. The Mac
manifest is sealed by the app signature, and the Swift launcher uses a captured
source copy. The manifest separates helper and daemon provenance instead of
assuming they share a revision. Absolute build-machine source paths are omitted.

The fingerprinted Mac package passes all 13 relocated isolated-runtime cases and
post-run signature verification; its daemon hash matches the manifest. This is
still a development preview with explicitly recorded mixed inputs, not a new
release candidate. Linux CI now checks the same binary/manifest binding.


## Native Windows wallet storage: 2026-11-17

The shared Rust filesystem helpers now use protected current-user/SYSTEM ACLs on
Windows, validate file handles before writing secret bytes, reject linked or
ambiguous storage paths, and replace state through flushed private staging files.
Ancestor handles prevent directory relocation during each operation. Existing
ACLs are checked without repair; explicit hardening remains a separate operation.
Nine native Windows regression cases cover these guarantees. Their runtime result
is pending; Windows cross-compilation and all six macOS filesystem cases pass,
as do repository checks.

The earlier Windows PID-lock correction has now passed native execution in run
`44162895477`: eight lock cases and four daemon-discovery cases pass. The daemon
also builds and starts its version command on Windows. No wallet was funded or
production installation changed.


## Native storage and current-source desktop acceptance: 2026-11-17

Windows run `44166809859` passes nine private-storage helper cases, nine shared
Rust filesystem cases, eight PID-lock cases, four daemon-discovery cases and the
real unfunded daemon lifecycle test. The latter verifies authenticated startup,
private authentication/discovery files, duplicate-instance rejection, invalid
entropy rejection, crash recovery, graceful shutdown and preservation of saved
authentication. The first Rust run exposed three failures: metadata-only ancestor
handles did not prevent renaming, path normalization bypassed ambiguous-name
checks, and legacy replacement failed with an open reader. These were fixed by
requesting directory-list access, validating the original path spelling and
renaming the still-open private staging handle with native POSIX replacement.
The permission checks were not relaxed. All fixes are mirrored to Android.

The Mac daemon, helper runtimes and AppKit shell were rebuilt from `a120889`.
Their recorded revisions agree, and the manifest binds the actual copied daemon
hash. All 13 relocated runtime tests pass with external runtime paths denied;
the native window reaches Ready and closes with released wallet/Jars locks,
cleared recovery state and an intact strict deep signature. This is an ad-hoc
signed development artifact, not a notarized distribution. Hosted Mac run
`44164070480` could not allocate its runner and executed no steps; it is not
counted as passing CI.

Android API 35 run `44162895487` exposed a bond-funding review timeout without an
ANR; ten other Jars cases passed. The failure remains open. The test now retains
its synthetic page and route counts at the timeout boundary, rather than only a
home-screen image after the class has finished. All 11 Jars cases pass on the
local ARM64 emulator with this diagnostic change, but that does not establish a
fix for the CI failure. Run `44168312445` carries the additional diagnostics.

## Bounded desktop pipes and Linux Jars packaging: 2026-11-17

Desktop control/readiness pipes now use bounded reads with deadlines on both
POSIX and Windows. Native Windows run `44170342993` passes all eight pipe cases,
including partial messages, binary bytes, deadlines, buffered EOF and child death.
The rebuilt Mac package from `aad3e8f` passes all 13 relocated isolated-runtime
cases with signature verification. This remains a development artifact.

Linux can now package a frozen Jars runtime beside its frozen launcher. Its build
records source/dependency fingerprints and bundles Python, CA data and the
explicitly supplied crypto library and license. CI builds from the reviewed pinned
JoinBlaket source with hash-checked runtime requirements and tests the relocated
package through verified TLS, authenticated wallet proxy requests and the real
window's crash/retry/close flow. This native Linux result is pending; local Python
syntax and seven source-runtime Mac regression cases pass. No production service,
funded wallet or distribution was changed.

The full Windows run `44170342993` subsequently passed, including native daemon
lifecycle checks. Android diagnostic run `44168312445` also passed all 47
instrumentation cases across 18 classes on each of API 35 and API 36, including
all 11 Jars cases. The earlier intermittent bond-review timeout did not recur;
its cause remains unconfirmed and failure-boundary diagnostics remain enabled.
Native Mac compilation passed in `44170342670`; bundled companion checks passed
on both Linux architectures in `44171458209`. Native Linux run `44171458136` also passed the new frozen Jars package's
acceptance on Ubuntu 24.04 x86_64: seven owned-service/TLS/wallet-proxy cases
and the frozen window's crash/retry/close case after package relocation and
removal of original interpreter, runtime and upstream-source paths. The full
backend workflow, including real Chromium handoff, passed. This is an unsigned
development package, not installed or signed distribution acceptance.

### Android Jars large-text navigation

A new 320dp-wide fixture at 200% text size reproduced a missing Close control on
the bond-funding page. The header now reserves the control's width and allows the
title to wrap, matching the existing maker-settings header behavior. The same
header serves jar sends and bond withdrawals. The original UI failed the new
visibility check; the corrected UI passes all 12 local Jars instrumentation cases,
including rendered text bounds and tapping Close. Normal-size API 36 review and
maker-setting screenshots were also inspected. These fixtures use no live
transport, wallet keys or payments.

## Windows owned launcher and packaged preview: 2026-11-17

The shared runner now has native Windows ownership, checked private-file reads
and a persistent NTFS recovery record. It never adopts an existing daemon. Its
visible development window reuses the Linux Open Wallet, failure and explicit
retry flow. The Windows builder freezes Python/Tk and a separate QA runner,
records input fingerprints and packages the daemon beside the launcher.

Native testing found and corrected two startup failures. PID files created with
Windows defaults could have group ownership under an elevated token; they now use
explicit current-user ownership and protected user/SYSTEM access. Existing files
are validated without truncation or permission repair before taking the kernel
lock. Frozen builds omitted `win32timezone`, which pywin32 loads from native code
while reading file metadata. The builder now includes that dependency explicitly.
Source execution alone did not expose the frozen failure.

Run `44182029312` at `82387db` passes all six owned-daemon cases and all three
frozen-window cases: explicit handoff, child/parent death, competing launch,
crash/retry with preserved authentication and no automatic replay, compact layout,
missing-executable error and native window close. The package is relocated into
a path with spaces and original desktop sources are removed before GUI tests.
The native file suite passes 11 cases; eight Mac PID-lock regressions also pass.
Rebuilt Mac helpers pass all 13 relocated isolation checks and retain valid
signatures after use. The complete Windows run passes: 58 checks plus the authenticated native daemon
lifecycle script, including all eight PID-lock and four discovery cases.

These are development previews. Windows Jars remains explicitly unavailable,
and installed browser behavior, accessibility, signed installation, upgrades and
payment acceptance are not established by these tests. The shared-source manifest
was refreshed for the two changed permission helpers after its checksum gate
caught stale entries; CI now watches those helper and manifest paths directly.

Android run `44175642185` at `568a6e5` passes both distribution-format builds and
all 48 instrumentation cases across 18 classes on each of API 35 and API 36.
That includes all 12 Jars cases with the new 320dp/200% text Close-button check.
The prior intermittent bond-review timeout did not recur; its original cause
remains unconfirmed, and failure-boundary diagnostics remain enabled.

Android run `44180236505` also passes at `a04a3e4`, after the Windows ownership
change: both native ABI builds, both app distribution formats and all 48 cases on
each of API 35 and 36. The Windows backend changes are mirrored to the Android
branch and do not replace Android's own native build and instrumentation checks.

## Native Windows Jars payment journal: 2026-11-17

The reviewed-payment journal now has a Windows storage implementation. It creates
local NTFS database and rollback files with explicit current-user ownership and
protected user/SYSTEM access. Open handles prevent replacement during writes;
SQLite retains responsibility for transaction locks. Existing permissions are
checked without repair, and unexpected WAL sidecars are rejected before opening
SQLite. Windows uses verified PERSIST journal mode and FULL synchronization so
rollback storage can retain its explicit ownership between transactions.

The native journal step in Windows run `44185860309` at `dfab5c0` passes all 15
cases. These cover competing processes claiming the same review, failure before
commit, cold recovery after an interrupted cache spill, restored uncertain
payments remaining non-replayable, changed permissions and storage replacement.
They exercise synthetic records and process death; they do not establish
hardware power-loss behavior or live payment acceptance.

Bundled Jam run `44185860317` passes on AMD64 and ARM64: 82 runtime cases
and four supervisor cases per architecture, with three Windows-only runtime
cases and three daemon-dependent supervisor cases skipped. The Mac source suite
passes 81 cases, with four platform-specific cases skipped. Rebuilt Mac helpers pass all 13 relocated package checks and preserve strict
signature verification before and after use. The bundled daemon is the existing
native development binary, so this is helper regression evidence rather than a
same-revision release candidate. Changes are mirrored to `feature/android-wallet`.
Windows bundled Jars remains disabled until the rest of its runtime and packaging
has equivalent native validation.

## Windows private writes and Jars runtime admission: 2026-11-17

The native storage adapter now creates private files without replacing existing
state and replaces existing files through an open Windows handle. It validates
ownership and access before use, rejects hard links, flushes before replacement
and again afterward, and keeps existing readers on the original file. A flush
failure is reported even if replacement already happened; callers cannot infer
that a failed write left the old state untouched. Failed exclusive creation
leaves partial state for explicit recovery instead of enabling silent overwrite.

Jars runtime admission now uses the native kernel lock on Windows. A competing
instance cannot enter upstream state, and failed startup releases ownership for
an explicit retry. The public-certificate handoff uses checked native storage and
rejects malformed, oversized or private-key-bearing input before changing the
handoff. Desktop certificate access remains limited to the current user/SYSTEM.
POSIX hosting retains its existing certificate permissions and locking behavior.

At `4c70d23`, Windows run `44190107459` passes the 20 private-storage cases and
all 20 journal/runtime-lock/certificate cases. The full desktop run was still in
progress when these step results were recorded. Mac passes 85 source cases with
five platform-specific cases skipped, plus all 13 relocated package checks with
valid signatures before and after use. Bundled Jam run `44190107534` passes on
AMD64 and ARM64: 86 runtime and four supervisor cases per architecture, with four
Windows-only runtime cases and three daemon-dependent supervisor cases skipped.

Both implementation commits are mirrored to `feature/android-wallet`. These
checks use disposable data and certificate identities. They do not enable the
Windows Jam runtime: the pinned upstream wallet/history/metadata storage and
crypto packaging still need their native adapters and acceptance tests. Hardware
power-loss, installed-host and live-payment acceptance are not inferred here.

## Pinned Windows Jars file API and PID test isolation: 2026-11-17

The native adapter now supplies the pinned upstream private-file API for wallet,
config and metadata operations. A build-time patch accepts one reviewed source
checksum and installs Windows-only overrides. The POSIX implementation remains
unchanged. CI reads the pinned Git object directly because checkout newline
conversion changes the working file's bytes; the checksum gate is not relaxed.

Windows run `44194916485` at `710bc5f` passes all six actual upstream-file API
cases: private create/read/replace, protected configuration, exclusive creation,
traversal rejection, junction rejection and refusal of unreviewed upstream code.
Mac source tests pass 85 cases with five platform-specific skips. Rebuilt helpers
pass all 13 relocated isolation cases with source fingerprints and signatures
verified. Bundled Jam run `44194651200` passes on both Linux architectures.

The preceding full Windows run `44190107459` failed in a PID-lock test after its
storage, Jars, native daemon and frozen-window checks passed. Its test directories
were named using PID and clock time, allowing parallel calls to select the same
path. Both PID test fixtures now reserve temporary directories atomically and
keep scoped cleanup. All 13 local PID-lock tests pass. Production locking behavior
is unchanged. Run `44194916485` completes successfully: all 90 native Windows
cases, including eight PID-lock and four discovery cases, plus the authenticated
daemon lifecycle script. Its diagnostic also confirms checkout LF-to-CRLF
conversion; testing the immutable Git bytes fixes that source-verification failure
without accepting a different upstream checksum.

This adapter does not close Windows Jars hosting: wallet-creation locks, history
and metadata storage outside this API, entry-point lifecycle and native crypto
packaging still require integration and acceptance. Changes are mirrored to the
Android branch; no funded wallet or production service was changed.

### Pinned Windows Jars wallet-operation ownership

A hash-gated build adapter now selects native Windows ownership for the pinned
upstream create/recovery reservation, without changing its POSIX function bodies.
It validates private local storage, refuses aliases and existing wallets, and
keeps the kernel lock until the lifecycle exits. Writer cancellation still uses
the upstream shielded worker so an active file writer cannot lose ownership.
Eight native Windows cases cover contention, process death, cancellation, errors,
existing wallets, ACL and junction rejection, and the source checksum gate.
All eight pass in native Windows CI at `fd1b79b`; its complete native
prerequisite workflow `44203598378` also passes. Local macOS
import and POSIX ownership/retry passed with the actual pinned module.
This is not full Windows wallet creation or crypto/runtime acceptance. Jars
remains disabled in Windows preview packages until the complete runtime passes.

### Windows Jars identity metadata adapter

The pinned identity API now uses checked native reads, private atomic writes and
stable sidecar locks on Windows. Recovery reservations remain nonblocking; normal
metadata writers wait for their current owner. Registration keeps the selected
identity, unknown fields and recovery markers. Corrupt or unsafe metadata cannot
be replaced by a new registration. The source patch is checksum-gated and keeps
POSIX behavior. Native tests cover selection, legacy identity adoption, corruption,
ACL rejection and both lock modes; all seven pass in native Windows CI at
`24a2e62`. All 23 upstream metadata unit cases pass on macOS against the patched module. This does not close
the remaining Windows Jars history, crypto or packaged-runtime requirements.

### Windows CoinJoin input ownership

The pinned UTXO metadata store now selects the same checked, private native
sidecar lock on Windows. Its existing owner-token acquisition, renewal and
compare-and-release logic is unchanged. The native cases exercise concurrent
rounds, reopen, stale-owner release/renew rejection, unsafe lock ACL rejection and
source hash gating. All four pass in native Windows CI at `99f2dbb`. All 151 upstream UTXO metadata
unit tests pass on macOS against the patched module; this does not establish
live maker/taker or complete Windows runtime acceptance.

### Windows Jars transaction history

The pinned history API now selects private native file handles, stable reader/
writer ownership and atomic CSV replacement on Windows. It preserves the upstream
entry format, chronological ordering, legacy-name migration and outcome handling.
Native cases cover reopen/rewrite, parallel appends, legacy migration and refusing
unsafe ACLs without modifying the original data. All five pass in native Windows
CI at `bdb9dbc`. All 172 upstream history tests pass on macOS against the patched
module. This is history-storage validation, not live payment acceptance.

### Windows Jars fidelity-bond metadata

The pinned bond registry uses private native reads and atomic replacement on
Windows, retaining its existing per-wallet path, verified ownership migration
and fail-closed parsing rules. All five native cases pass at `32d1908`, covering
independent wallets, idempotent legacy migration, corrupted data and unsafe permissions.
All 58 upstream registry and migration tests pass on macOS against the patched
module. This validates storage compatibility, not live bond funding, withdrawal
or physical signer support.

### Owned Windows Jars entry prerequisites

The native child entry point now imports on Windows, reserves checked private
startup storage, accepts only private TLS files and builds a minimal environment
from the OS Windows directory and its own data root. Inherited node, wallet, TLS,
proxy and Python overrides are excluded. The frozen crypto-library name includes
Windows, but the complete crypto distribution is not yet accepted or enabled.
All three native environment/ownership cases pass at `4b8904e`; all seven real unfunded macOS
child lifecycle/TLS tests pass after the shared entry change. Windows previews
still refuse a Jars runtime until the complete bundle passes acceptance.

### Windows frozen Jars assembly candidate

A separate native CI workflow assembles an isolated Windows Jars environment from
the reviewed upstream commit and dependency hashes, with checksum-gated platform
adapters. Only the POSIX uvloop dependency is platform-marked out; native logging
dependencies have explicit wheel hashes. The crypto DLL is built and tested from
pinned secp256k1 source. PyInstaller includes Python, runtime modules, crypto,
licenses and source/package provenance. Relocated-bundle tests require verified
loopback TLS, duplicate-child rejection, restart identity preservation and crash
recovery with no wallet keys or payments. Assembly and frozen-runtime acceptance
are pending. This candidate is not enabled in Windows previews or published.

### Windows startup sharing-race correction

Native run `44204795646` passed the Jars history cases but failed the profile smoke
when discovery existed before its writer released the Windows handle. The test
now waits for readable, validated discovery and authenticated readiness and cleans
up its owned child on startup failure. The real desktop launcher now retries only
Windows sharing/lock violations within its existing deadline; access-denied and
ownership failures still fail closed. Native regression cases cover both paths.
The unfunded profile smoke and 15 real macOS runner cases pass; native acceptance
of this correction is pending.

### Windows bundled Jars integration validation

The pinned runtime now includes hashed Windows time-zone dependencies and a
checksum-gated TLS writer that gives both new identity files explicit private
ownership. The native crypto signature/import probe and actual certificate/key
ownership test pass at `59afef4`. All four relocated frozen-service tests pass
in native run `44207771846`: verified TLS, trust rejection, duplicate child,
normal shutdown, crash/restart and retained identity.
The supervisor supplies the actual Windows system directory, drops inherited
runtime overrides, verifies loopback TLS and retains crash warnings. Its shared
macOS suite passes seven actual child/proxy cases and 15 daemon ownership cases.
The shared runtime diagnostic test passes seven cases and validates that error
output contains only exception classes and source basenames/line numbers.

Windows packaging can combine the wallet and frozen Jars from the same revision,
checks Jars source fingerprints, and refuses missing configured runtimes. Native
combined wallet/Jars and packaged-window tests must pass before this integration
is accepted. These checks use empty disposable storage; they do not establish
live maker/payment operation, Tor/RPC setup, signing or installed upgrades.

### Fresh Lightning rejection parity

The shared engine now emits a non-serializable proof only after new preparation
fails under the unpaid invoice's action lock and before checkpoint creation.
Busy, paid, resumed, interrupted and submission-observer failures do not produce
that proof. Desktop/server receipts persist rejection for the same exact hash;
the common iOS/Android Rust adapter resolves only the matching unreferenced
attempt as not sent. Storage failure keeps recovery blocked. No existing unknown
record is cleared merely because its submission observer is absent.

Checks: 12 engine Lightning tests, 16 server submission tests and 21 mobile
payment/recovery tests pass, including mismatched hashes, existing attempts,
failed persistence, non-replay and backup without restored approval. Final-device
acceptance remains separate, and older receipts without a reference still need
recovery. No live payment was used to exercise this change.
The broader native-host Rust regression pass also succeeds: 297 wallet tests,
113 REST tests (one existing ignored test), and 53 mobile Rust tests (one existing
ignored test). Workspace checks pass. Existing iOS and Android clients already
handle the `not_sent` outcome; no serialized proof or replayable approval was added.


### Windows bundled Jars and mobile rejection acceptance

Native Windows run `44210294143` at `2d584f6` passes crypto and API imports,
private TLS generation, four frozen-Jars lifecycle cases, seven combined
wallet/Jars ownership and recovery cases, and three frozen/native window cases.
The source-package collision with the installed Jars Windows adapters is fixed;
the executable starts from its packaged imports. The Windows prerequisite run
`44210294129` also passes. This accepts the unfunded runtime/package workflow,
not signing, installed upgrades, Tor/RPC setup or live payments.

The fresh-Lightning change also passes an ARM64 iOS simulator app build and
bundle verification, both ARM64/x86-64 Android native builds and their combined
APK, 14 focused Swift tests and seven Android policy/backup unit tests. No funded
device was changed or candidate published.

The Windows launcher now presents a setup-recovery dialog for damaged or missing
runtime configuration instead of silently exiting a windowed executable. Six
local policy/runtime tests pass. Native run `44211986112` at `a9978a6` passes all
four packaged/window cases, including the damaged-runtime recovery dialog without
wallet initialization, plus the four frozen-Jars and seven combined-runtime cases.
The shared Linux/Windows shell now stops animation and polling callbacks before
window destruction; its five controller/owned-daemon cases pass locally and the
native window suites assert no remaining UI timers after close.


### Host wallet creation matches mobile identity and entropy rules

The main wallet and all desktop/StartOS/Umbrel hot profiles share an identity
reservation during creation and deletion. The same seed on the same network
cannot start a second profile with independent payment journals. Detection uses
a full seed digest, not the short display fingerprint. Startup checks loaded
wallets before starting each daemon. Cancellation retains the reservation;
failed creation or deletion releases it only when the mnemonic is confirmed
absent. A partial or uncertain setup must be inspected after reopening.

New system/dice entropy is now distinguished from restored words through the
creation backend. A generated mnemonic no longer mistakenly requires an RPC
restore birthday. Imported words retain the required birthday/rescan rules.
The internal generation flag cannot be supplied as a CLI option.

Validation: 12 daemon tests and four connection tests pass, including authenticated
main/profile rejection before key/config writes, network separation, duplicate
claims, cancellation and persistence checks. Two entropy tests and the new RPC
birthday boundary test pass. These are isolated fixtures, not funded multi-wallet
or installed-package acceptance.


The host identity increment also passes four profile-routing tests, the existing
profile-preservation cleanup test, a native Apple daemon build and its isolated
profile lifecycle check. Both remote branches contain `ff8e78ef`. No installed
or funded multi-wallet operation is inferred from these checks.


### Container authentication storage checks

The shared container bootstrap now reads its existing owner credential through a
checked directory/file handle. It refuses symbolic links, hard links, non-regular
files, foreign ownership, shared file permissions and oversized or noncanonical
tokens. It no longer changes an existing credential's permissions as a side effect
of reading it. A restored credential with shared permissions requires explicit
owner correction before startup; no wallet keys or existing token are replaced.
New credentials are created exclusively and synced with their parent directory.

Six isolated authentication tests pass, including link/FIFO rejection, unchanged
external files and corrupted-token preservation. Three package-generator tests
and the real daemon/container-entrypoint smoke test pass on the native Apple
host without node access or keys. Linux CI now includes the authentication and
package contracts; these checks do not establish installed-volume restore.
Windows prerequisite run `44212946969` at `ff8e78ef` also passed in full.


Windows bundled-Jars run `44213739813` at `28b9cb59` passed all four frozen
runtime, seven combined-runtime and four window cases. The closing-window timer
assertions passed, and the earlier Tcl progress-animation error is absent from
the native log. This closes that UI cleanup regression; installed-host, live
payment and signed-release acceptance remain separate.


### Native daemon authentication reads

The daemon now applies the private-file checks when it reads an existing owner
credential. Unix opens the file without following a final symbolic link or
blocking on a FIFO, then checks its type, owner, link count and permissions through
the open handle. Windows uses its guarded local path and private ACL checks with
a read-only, existing-file handle. Neither reader creates or repairs a rejected
file. Reads have a 44-byte bound and require the canonical token representation.
Only a missing file permits initial credential generation. Diagnostics do not
include token contents or decoder input.

Ten native Apple filesystem tests, 13 daemon tests and four connection tests pass.
The native Apple daemon smoke test passes authenticated startup, graceful and
crash restart, and rejection of corrupt, oversized, whitespace-suffixed, shared,
linked and FIFO credentials. Rejections preserve the credential and last valid
discovery address. The container-entrypoint smoke test and workspace check pass.
Windows native file and daemon suites include the same applicable cases; their
new run is pending. This does not close installed backup/restore acceptance.

Linux backend runs `44214719945` at `56c57de` and `44213739994` at `28b9cb59`
completed successfully, including the earlier container and window cleanup work.


### Compact shared Jars selection

The shared StartOS/Umbrel/desktop browser interface now uses two jars per row on
phone-width screens, with the fifth jar centered below. It no longer hides jars
in a horizontal carousel. Selection retains keyboard focus, all five buttons
remain reachable, and balances wrap inside their cards on compact screens.

The complete Jars browser suite passes at 320, 390, 840, 1280 and 1440 pixels.
Checks cover layout, keyboard selection, hot/QR/watch account isolation, maker
settings, payment recovery and bond controls. The 320/390 pixel grid captures
were visually inspected. Interrupted setup, password backup, verification and
secret clearing also pass at 320, 360 and 840 pixels. These are synthetic browser
fixtures; no wallet keys, payments or installed-host acceptance are implied.

The earlier authentication increment `8d9558fb` passes Linux backend run
`44219011534`. Windows run `44219011621` passes native filesystem checks but fails
the credential-preservation test: the fixture writes LF in text mode, which
Windows translates to CRLF, then compares raw decoded bytes with LF. `0707aa74`
uses exact fixture bytes and adds a case label to the assertion. Its native Apple
smoke and workspace checks pass; Windows rerun `44221878553` is pending.


### Native Tor ownership and Jars handoff

An explicit native Tor executable can now be supervised with the owned desktop
Jars service. Cookie authentication and controller ownership precede network
activation. SOCKS and control ports are dynamically assigned on loopback. Jam
receives only the explicit private cookie binding; the shared daemon receives
the SOCKS proxy for Lightning. An unexpected Tor exit prevents the shell from
continuing and preserves its recovery warning after child cleanup. No process
attaches to or stops a system Tor.

Ten native Apple tests pass with Tor 0.4.9.16, including bounded control parsing,
private settings handoff, disabled-network startup, dynamic SOCKS negotiation,
competing-owner rejection, control-disconnect shutdown and failed-start retry.
Eight owned Jam/daemon tests pass with the new Tor crash case; five launcher
tests and the workspace check also pass. These tests do not establish complete
Tor bootstrap, live node connectivity or payments. Release Tor bundling, native
Windows Tor file behavior and guided node-RPC configuration remain open.

Windows run `44221878553` at `0707aa74` now passes in full, including actual
daemon authentication rejection and preservation. Linux `44221878548` also
passes. Browser `44222409180` and backend `44222409231` at `105939ee` pass,
including the compact shared Jars grid. The earlier fixture failure is closed.


### Native Tor package handoff

The Linux, macOS and Windows preview builders now accept an explicit reviewed Tor
runtime inventory and wire its copied executable into owned Jars startup. Inputs
are bound to the native OS/architecture, source/version, licenses and exact file
fingerprints. Incomplete, altered, linked or wrong-target packages fail before
wallet services start. Windows keeps compatibility with existing previews that
do not declare Tor; a new package declaring Tor cannot omit Jars or Tor files.

Local package-contract, Windows launcher-policy and shared controller checks
pass. Six real native Apple bridge lifecycle cases pass with Tor and pinned Jars,
including shell EOF, crash/retry and credential preservation. The native AppKit
preview compiles and its deep strict ad-hoc signature verifies. The first layout
failed because code-signing interpreted a license under Helpers as code; the Tor
payload is now sealed under Resources and the build passes.

This development test uses the existing Homebrew Tor 0.4.9.16 and an external
pinned Jam interpreter. It does not establish a self-contained release runtime,
notarization, Windows Tor private-file behavior or live node/bootstrap acceptance.
Selecting and validating portable Tor distributions and guided node-RPC setup
remain required. No candidate was installed or published.

The previous increment at `6b64061` passes native Windows prerequisite run
`44226850971`, Windows bundled Jars `44226851137`, bundled Jam `44226850978`, and
macOS shell `44226851080`. Linux backend `44226851040` is still running at this
record; it is not counted as a pass.


### Portable native Apple Tor and Jars validation

The native ARM64 Mac preview now passes all 14 real Jars/wallet/launcher lifecycle
cases after relocation, with access to Homebrew, `/usr/local` and the original app
blocked. The package includes its Python, Jars, crypto, CA and Tor runtimes. Its
deep strict ad-hoc signature verifies before and after the tests. A separate owned
Tor process, with the same build-host restrictions, reaches 100% bootstrap. No
node request, wallet creation or payment was made.

This test uses Tor Project's macOS ARM64 expert bundle 16.0.1 (Tor 0.4.9.16),
verified against the published Tor Browser Developers primary fingerprint
`EF6E286DDA85EA2A4BA7DE684E2C6E8793298290`. The original archive's SHA-256 is
`0b7d022017c31e3f972d06465bcd7ac50feb66ac825547419a934914fe4bb156`.
Its upstream embedded Mach-O signatures failed Apple's validation and startup.
The original archive was preserved; a separate development copy was ad-hoc signed,
verified and inventoried again before packaging. Included license notices were
preserved. This accepts the tested native component/runtime path, not Developer ID
signing, notarization, installed upgrades or the other OS/CPU combinations.

Source and verification references: [official expert bundles](https://download.torproject.org/tor/)
and [Tor's published signing key and verification instructions](https://support.torproject.org/tor-browser/getting-started/verifying-tor-browser/).
The runtime remains an explicitly supplied build input; no distribution is fetched
or enabled automatically. Guided node-RPC setup and native Windows/Linux Tor
acceptance are still open. Linux backend run `44226851040` at `6b64061` also
completed successfully, closing the previously pending backend check.


### Pinned Tor preparation and native OS checks

Tor expert archive preparation is now scripted and bounded, with reviewed hashes
for macOS ARM64/x86-64, Linux ARM64/x86-64 and Windows x86-64. Every recorded archive
passed upstream OpenPGP signature verification. Preparation checks the hash before
extraction, preserves the source archive and license files, rejects unsafe entries
and records the prepared files. Native macOS development signing is explicit.
Existing runtime directories cannot be overwritten.

Native CI `44233058571` at `1573daf` passes on Windows 2022, Ubuntu 24.04 and
macOS 15. This includes preparation/inventory rejection, relocation, actual Tor
control-cookie authentication, owning-controller disconnect, competing-owner
rejection and failed-start retry. Windows Tor-created metadata passes the existing
private ACL validation without weakening it. Linux confirms that the owned Tor
loads the supplied crypto, TLS and libevent libraries rather than host copies.
These runtime tests keep networking disabled; full packaged Jars/window checks
with the new Tor input are separate. ARM64 Mac preparation also passes locally.
Unrun CPU variants are not accepted merely because their archive signatures pass.

The previous packaging increment `dcfdbb9` now passes Windows prerequisite
`44229967674`, Windows bundled Jars `44229967455`, macOS shell `44229967444` and
Linux backend `44229967503`. New combined Windows/Linux package runs include the
prepared Tor distribution and remain pending; no installation or release has
been performed.


### Native Tor activation and actionable startup errors

The pinned Tor distribution now passes native component checks on Linux x86-64
and ARM64, macOS Intel and ARM64, and Windows x86-64. Run `44234758222` at
`265297f` includes explicit network activation and a SOCKS handshake, private
control authentication, failed-start cleanup and fresh retry. It does not require
a node, create wallet keys or submit payments. Full network bootstrap was
previously verified separately on the ARM64 Mac package.

Damaged Tor package metadata now gives a reinstall instruction before wallet
state or child services are created. Startup failures identify a fixed stage
without exposing exception contents, paths or control data. A simulated
activation timeout verifies child cleanup and a fresh start.

The native ARM64 Mac preview at `3377186` passes 15 frozen/relocated Jars, wallet
and launcher cases with Homebrew, `/usr/local` and the original app path denied.
Its ad-hoc signature verifies after execution. A separate native AppKit smoke
check of the earlier portable preview reached ready state and closed cleanly,
with no keys created and its signature preserved. These are development-package
checks, not Developer ID, notarization or installed-user acceptance.

The combined Windows run `44233346292` at `3fceff4` failed during Tor startup;
its isolated network-disabled component test had passed. The new explicit
activation component run passes, but the combined failure is not considered
resolved until the full Jars/wallet/window rerun passes. The updated combined
Windows and Linux runs remain pending at this record. No candidate was deployed.


The combined Linux backend run `44233346423` at `3fceff4` completed successfully,
including the prepared official Tor input, relocated frozen Jars/wallet lifecycle,
packaged window and real Chromium checks. Native Tor run `44236514500` at
`b587e3f` also passes on Windows 2025 as well as the previous five runner targets;
its Windows tests include the launcher's held ownership/recovery file handles.
This rules out the OS version or those handles alone as the observed cause.

Windows combined run `44234758218` at `265297f` reproduces the earlier failure.
The new diagnostic locates it at reading private control files, before controller
authentication or network activation. A test with the exact Jars interpreter and
original prepared runtime path is now included before the long package build.
It reports only an integer Windows error code when available, never raw private
metadata. The integration failure remains open while that test runs.


### Windows Tor control-file ownership

The Windows package failure is traced to the owner check on newly created Tor
control metadata. An elevated launcher's default object owner can be the
Administrators group rather than the current user. Paperclip correctly refused
the resulting files before authentication. The pinned Jars interpreter test
reproduced the failure without running Jars or the wallet.

Before starting its owned Tor child, Paperclip now sets and verifies its process
token's default object owner as its existing user SID. It does not change token
identity, groups, privileges or default ACL, repair existing files, or accept
foreign-owned metadata. This follows Windows'
[default object owner semantics](https://learn.microsoft.com/en-us/windows/win32/secauthz/owner-of-a-new-object).

At `193ae47`, native run `44238441244` passes on all six runner entries, including
elevated PowerShell and an installed storage adapter on Windows 2022 and 2025.
The 21 Windows storage tests include child-created file ownership, unchanged
existing files and unchanged token permissions; the Tor suite includes private
control authentication, SOCKS activation, failure cleanup and retry. Full frozen
Windows Jars/wallet/window run `44238439520` is pending. Linux backend run
`44234758174` at the earlier shared startup-diagnostic revision also passed.


Windows combined run `44238439520` at `193ae47` completed successfully. The exact
Jars-interpreter Tor check now passes, followed by four frozen-runtime cases,
eight real wallet/Jars ownership and TLS cases, and all four packaged-window
cases. These include the previously failing Tor-crash/recovery path, a damaged
runtime, visible startup errors, handoff, retry and native-window close. The
broader Windows prerequisite run `44238439549` also passed. This closes the
reproduced control-file ownership defect; installed-user, live-payment, signing
and upgrade acceptance remain separate. All tests used disposable unfunded
storage. No production service or funded device was changed.


### Jars RPC batch response binding

At `ff492143`, the shared StartOS/Umbrel companion fixes a reproduced wallet-list
filter bypass. The pinned filter previously matched batch replies by position.
A synthetic node returned the replies in reverse order and exposed a foreign
wallet name. The [JSON-RPC batch contract](https://www.jsonrpc.org/specification#batch)
allows replies in any order.

The adapter assigns unique upstream request IDs, checks the complete reply set,
and applies wallet filtering against each original method. It restores client
IDs, including duplicate client IDs, without changing methods, parameters or
wallet scope. Denied calls are not forwarded. Missing, duplicate, unknown or
malformed replies produce an explicit status-check error without automatic
replay. The installer rejects an upstream source hash other than the reviewed
pinned filter. The separate RPC process uses its adjacent installed adapter.

Local checks pass nine new regressions, 68 pinned upstream compatibility cases,
and `just checks`. Bundled Jam run `44241285410` passes on both x86-64 and ARM64:
95 companion cases pass with four environment-specific skips, followed by four
owned Jars/TLS cases with four combined-wallet cases excluded from that runner.
The companion cases include the actual restricted StartOS supervisor, reordered
authenticated replies, cookie rotation and process ownership. These results use
synthetic nodes and disposable wallets. They do not close guided native RPC setup,
installed-host, live-payment or signed-release acceptance. The source fix is
mirrored to `feature/android-wallet`. No candidate was published or deployed.


### Pruned-node transport authority

At `38691b9`, the shared pruned-node adapter rejects HTTP redirects and ignores
inherited proxy settings. A synthetic two-server test reproduced authorization
being forwarded to a different address before the fix. Node URLs now reject
embedded credentials, fragments and non-HTTP schemes. HTTPS certificate and
hostname verification remain required. Cookie rotation takes effect on the next
request. A disconnect or truncated reply reports an unavailable RPC result; a
broadcast is never repeated automatically. Existing bounded retries apply only
to busy fee queries.

Native macOS Python 3.13 and run `44244024032` on Linux x86-64 and ARM64 each pass
23 adapter tests, four managed-chain tests and three Tor-policy tests. The new
HTTP fixtures cover redirect codes, inherited proxies, cookie rotation and
interrupted broadcasts. TLS fixtures reject untrusted certificates and hostname
mismatches before authorization reaches the server, and accept a trusted matching
certificate. `just checks` passes. The fix is mirrored to `feature/android-wallet`.
These are isolated transport tests, not installed-host or live-payment acceptance.
Guided native Jars RPC setup remains open.

The previously pending full Linux package run `44238439507` at `193ae47` and
Windows bundled Jars run `44241285423` at `ff492143` also completed successfully.
This adds evidence for their recorded revisions, not a frozen simultaneous
release. No candidate was deployed or published.


### Native Jars node preflight

At `8b06179`, the bundled Jars helper implements `--check-node` for the pending
native setup flow. The launcher supplies credentials through a bounded private
pipe. The helper checks activated, synchronized XBT mainnet and its matching tip
header with two read-only RPC calls. It returns a public result and exits without
opening wallet storage, saving configuration, loading a wallet or starting a
rescan. This does not complete the setup screen or restricted RPC runtime.

The check enforces certificate and hostname verification with packaged roots and
an optional explicit public CA. Onion addresses require the launcher's Tor SOCKS
port, with remote name resolution and no direct fallback. Redirects, inherited
proxies/TLS overrides and compressed or oversized replies are rejected. There
are no automatic retries, and the complete check has a 20-second deadline.

Native macOS passes the 11-case preflight suite and all seven existing Jars child
lifecycle cases. The frozen macOS helper also passes the suite's subprocess HTTP,
TLS, onion, error and no-state-write checks. Its source hashes match `8b06179`,
and its strict deep ad-hoc signature remains valid after testing. Container run
`44247857425` passes on both Linux architectures: 106 companion cases with four
scope exclusions, plus four supervisor cases with four combined-wallet exclusions.
Windows frozen preflight passes in run `44248250309`, along with its private
storage, wallet/Jars/Tor integration and packaged-window checks. The corresponding
Linux desktop run `44248250250` and Windows prerequisite run `44248250239` pass.

The native Tor run exposed an existing Windows crash-test timing assumption.
Test-only change `b343197` verifies live exclusion, terminates and waits for the
actual lock owner's process handle, then allows bounded OS cleanup. This follows
[Windows' documented lock-release behavior](https://learn.microsoft.com/windows/win32/api/fileapi/nf-fileapi-lockfileex).
Application locks and permissions are unchanged. Run `44248250338` passes all six
native runner entries, including the installed storage and Tor checks on Windows
2022 and 2025. Final package, installed-host and live-payment acceptance remain
separate. Both source changes are mirrored to `feature/android-wallet`.


### Initial native Jars node configuration

At `10fd150`, the internal `--configure-node` helper saves a verified initial
connection in private versioned storage. It holds the desktop lifetime lock
through admission, verification and durable exclusive creation. Failed
verification saves no credentials. Existing configuration, wallets, recovery
journals and competing files are never replaced. Partial writes stay in place
and require inspection; automatic retries cannot overwrite them.

The acknowledgement contains a random public connection identifier and
`active: false`, with no credentials. At `6aa9f82`, normal startup refuses a pending
connection record so it cannot silently fall back to the default RPC node. This
is an internal, inactive setup component: the guided UI, public saved-state
inspection, reviewed connection changes and owned restricted RPC activation
remain required before installed acceptance.

Native macOS passes all 23 node preflight/storage tests and seven existing child
lifecycle cases. The rebuilt frozen helper also passes the 23-case suite, with
subprocess network, verification, storage and pending-startup checks. Its recorded
source hashes match `6aa9f82`, and its strict deep ad-hoc signature verifies after
testing. Linux container run `44251692870` passes on x86-64 and ARM64: each
companion suite passes 118 cases with four scope exclusions, and each supervisor
suite passes four cases with four combined-wallet exclusions. Windows
run `44251692863` passes in full, including frozen node preflight/private storage,
relocated Jars/TLS, wallet integration and the packaged window. The corresponding
Windows prerequisite run `44251692873` also passes.
The native Tor matrix `44251692912` also passes. Mandatory `just checks` passes. Both implementation commits are mirrored to `feature/android-wallet`.
All tests use synthetic nodes and disposable storage; no live node, funded
wallet, deployment or release-signing acceptance is claimed.


### Native saved-node activation

At `52fe7cd`, a saved Jars node connection starts through a separately owned
restricted RPC helper. The child reads the private connection record and repeats
the read-only XBT check before becoming ready. The Jam client receives an
ephemeral loopback credential over private IPC, not the node's own credential.
An unavailable saved node stops startup; it cannot select the default node.

The adapter uses the unchanged, hash-checked upstream method and wallet policy,
with its license packaged alongside it. Paperclip's shared response correlation
now also protects individual native calls. The transport verifies TLS, uses the
owned SOCKS listener for Tor, rejects redirects and compressed replies, bounds
response size, and never replays a failed request. The listener stops when its
parent pipe closes. Loss of the helper closes Jars. Native children share the
same OS user; this is not the separate-user sandbox used by server containers.

The native macOS source checks pass nine new RPC cases and the existing 23 node
setup/storage cases, plus seven Jars lifecycle cases. The frozen macOS helper
passes the combined 32-case suite, including actual child startup, authenticated
proxy requests, parent shutdown during a synthetic submission and saved-node
activation. Its build records the `52fe7cd` source hashes and upstream license;
the strict deep ad-hoc signature verifies after testing. These checks use
synthetic nodes and disposable roots, with no live wallet or payment acceptance.

The first Linux container run, `44255358537`, exposed a test import collision:
native tests had already imported the source batch adapter before the installed
filter test checked its own adapter path. Test-only fix `ded219e` isolates and
restores that import cache while retaining the exact installed-path assertion.
All 18 combined native/filter cases pass locally after the correction. Linux
container run `44255662395` then passes on both x86-64 and ARM64. Native Tor
run `44255358583` and macOS shell run `44255358547` also pass. Windows package
validation remains in progress in run `44255661989`. Both commits are mirrored to `feature/android-wallet`; guided setup,
reviewed configuration changes and installed-host acceptance remain open.


### Read-only native node status and Windows validation correction

At `bc7e41e`, the internal `--node-status` command distinguishes unconfigured
storage, a valid saved connection, existing wallet state and configuration that
needs attention. It never contacts a node, starts Tor, takes the lifetime lock,
creates a missing directory or changes saved files. Results omit endpoints,
usernames, passwords and certificates. A random public connection identifier and
transport category can identify a saved record, but `live_connection` remains
`not_checked`. Damaged or unsafe records cannot appear as a blank setup form.

Six new status tests cover missing/empty roots, saved credentials, existing
configuration, damaged records, inspection during the service lock and hard-linked
files. The rebuilt macOS helper passes all 38 node preflight/storage/RPC/status
cases; its source hashes match `bc7e41e` and its strict deep ad-hoc signature
verifies after testing. Linux container run `44258480209` passes on both supported
architectures. Native UI integration and reviewed connection changes remain open.

Previous Windows run `44255661989` stopped on a fixture assertion: Windows
startup deliberately creates a private temporary directory before verifying the
saved node. The rejected-node test incorrectly expected no directory. Test-only
correction `4309b79` requires that directory to be private and empty on Windows,
while retaining the no-fallback, unchanged-credentials and no-other-files checks.
The workflow now runs all node cases together so one failure cannot hide the
remaining cases. Final Windows activation/status validation remains pending in
run `44258480321`. No Windows production-runtime fix or final acceptance is
claimed from this fixture correction. The prior Windows prerequisite run
`44255358635` passes. Both changes are mirrored to `feature/android-wallet`.


### Native guided Jars setup

The native Mac window and shared Linux/Windows window now collect node settings
before starting Jars. Credentials use a private helper pipe rather than the wallet
browser. Verification can be cancelled; retry requires an explicit user action.
Saved or existing wallet state never receives a fresh setup form. Deferring Jars
starts the main wallet with its owned Tor process, without initializing a Jars
wallet against a default node. Unexpected Tor exit retains the recovery warning.

Eight setup-controller cases pass with the frozen macOS helper, including an
authentication failure, corrected submission, in-flight cancellation, saved-node startup and clean close
against a synthetic node. The relocated Mac bundle passes ten lifecycle and ten
bridge cases with build-host dependencies blocked; its strict ad-hoc signature
verifies afterwards. Seven shared-shell controller cases pass, including late
progress after closing the setup panel. Native AppKit compilation and an
interactive empty-input/error/deferral/clean-close check pass. These checks create
no wallet seeds or Jars wallet files and do not establish live-node acceptance.
The corresponding Linux and Windows package runs must validate this new change.

The previous full Windows run `44258480321`, prerequisite run `44258480290`,
and full Linux/Lightning run `44255358595` have now completed successfully.
Those results close their earlier pending validation, not the new GUI acceptance.
Reviewed replacement of existing node connections, installed-host acceptance and
distribution signing remain separate release requirements.

Source-runtime previews now copy the RPC batch-validation adapter beside the
Jars entry point on macOS and Linux. The frozen helper already included it; the
development packagers omitted it, which prevented saved-node activation in an
isolated copied runtime. All eight controller cases also pass against the actual
copied Mac runtime. Linux CI now builds and tests that source-preview path. The
Windows native-window test explicitly requires initial setup for Jars packages
and defers it once before asserting that no Jars storage was initialized.


### Reviewed native connection replacement backend

The private helper now replaces a saved node only with explicit confirmation and
the current public connection ID. It holds the Jars lifetime lock, verifies the
replacement using the existing XBT/TLS rules and checks the expected ID again
before atomic replacement. A successful save rotates that ID, so a stale screen
or uncertain earlier save cannot silently submit the same change again. The
controller rejects stale reviews before starting Tor. Initial setup remains
create-only; missing, damaged, linked or legacy records cannot be migrated by
this operation. Wallet and recovery files remain untouched.

Ten replacement cases cover successful save, preserved wallet/journal files,
explicit confirmation, stale IDs, authentication failure, service locking,
missing/legacy/damaged/linked records, a record changed during verification, and
flush failures before and after rename. The final source node suite passes all
48 cases, both from source and with the rebuilt frozen macOS helper; the native
controller suite passes nine cases in both modes. Frozen source hashes match the
implementation and strict deep ad-hoc signatures verify after execution. Native
Windows/Linux acceptance of replacement remains pending. The review/change UI for
existing connections remains open; this backend is not exposed as a browser API.

Previous guided-setup Windows package run `44264493972`, prerequisite
`44264493931`, macOS shell `44264493941` and native Tor `44264494118` pass.
Linux/Lightning `44264493899` is still running its later native package checks.


### Native saved-node review flow and Windows build dependency

The native launchers now expose Jars node settings. They require confirmation
before closing an active owned wallet session and wait for a clean shutdown
before entering the editor. A failed shutdown prevents automatic entry. Saved
credentials are not echoed into the form. Replacement has its own confirmation
with the entered node address, RPC account, Tor selection and certificate status;
the password is omitted. Cancelling review sends nothing. Keeping the saved
connection resumes its runtime without changing the record. Opening the editor
does not contact the node, and legacy state still requires explicit migration.

Eleven controller cases pass from source and with rebuilt Mac helpers, including
initial setup followed by clean close, management, replacement and restart on a
synthetic XBT node. Nine shared-shell checks pass, including cancelled review
and clean-versus-failed shutdown transitions; ten bridge checks pass. Native
AppKit compilation and interactive review/cancel/confirm/Ready/clean-exit checks
pass with a disposable root and synthetic node. No wallet seeds or Jars wallets
were created. Native Linux/Windows and installed-host acceptance remain pending.

Replacement backend validation at `f3de8df` passes Linux/Lightning run
`44267083879`, both-architecture bundled-Jam run `44267083801` and native Tor
`44267084143`. Windows runs `44267083792` and `44267083744` stopped while fetching
Chocolatey's pinned protoc package; the frozen node tests had passed before that
dependency failure. Commit `d900b1e` fetches the same upstream protoc 36.2 directly,
checks its published SHA-256, verifies its executable version and supplies its
compiler/include paths explicitly. The official archive hash and contents were
verified locally. Windows prerequisite rerun `44270566591` passes. Full run
`44270566816` passed the corrected dependency step but was superseded by the UI
revision; it does not establish full-package acceptance. At `2267578f`, native
macOS shell `44271974619` and native Tor `44271974788` pass. Full Windows
`44271974670`, Windows prerequisite `44271974660` and Linux/Lightning
`44271974798` remain in progress.

The node setup controller also treats cancellation, timeout or a lost helper
reply during a save as potentially committed. It no longer promises that the
previous settings were kept. A regression completes the actual initial save and
replacement, discards their replies, and cancels before acknowledgement; each
operation is saved once, its child is reaped, and offline inspection recovers the
new connection identity without another node request. The source and rebuilt
frozen macOS controller suites each pass all 12 cases. Native AppKit uses the same
uncertainty wording for an in-flight cancellation; the rebuilt app compiles and
passes strict deep signature verification. This does not change payment or node
retry policy.

## Mobile backup account validation — 2026-11-18

The shared iOS/Android restore validator now checks the saved on-chain account
selection and the main SegWit account's descriptors, even when Taproot is active.
Previously, checking a backup validated only the Taproot account: an invalid
selection could pass the check and then fail when installing the restored
profile, while a wrong-wallet SegWit account could remain undiscovered until an
account switch. The regression reproduced the invalid-selection acceptance
before the fix. Selected and inactive foreign SegWit fixtures are now rejected
before installation, with a fixed message that excludes descriptor contents.
The open wallet is preserved and rejected staging directories are removed.

The complete mobile Rust suite passes 54 tests; the existing live Electrum test
remains explicitly excluded because it requires its external test endpoint.
The existing valid SegWit balance/restore, old snapshot, wrong-key and pending
payment/replay-protection tests also pass. Android ARM64 native compilation and
the native Apple device release-library build both pass.
This changes validation without changing the encrypted backup format. It does
not complete portable recovery of app warnings, remote-node or Bridge records,
or establish physical-device restoration acceptance.

Desktop validation at `47f2cb77` is complete for the recorded automated runs:
full Windows `44272566190`, Linux/Lightning `44272566221`, macOS shell
`44272566326` and native Tor `44272566121` all pass. Windows prerequisite
`44271974660` also passes. These results do not replace installed-host or signed
release acceptance.


### Mobile pending-node recovery binding — 2026-11-18

iOS now saves the node endpoint and implementation with both ordinary outgoing Lightning attempts and
node-funded Bridge payments, matching Android's existing binding.
Neither app queries an unbound legacy attempt until the user confirms its
original node. The review preserves the invoice, hash and uncertain outcome;
it grants status lookup only. A changed payment or saved connection invalidates
the review, and an already bound attempt cannot be reassigned. Recovery records
do not copy credentials. Android also renders older records without an amount
without crashing.

Validation: all 129 shared Swift tests pass, including three binding cases.
Android has 111 passing JVM cases and four explicit live-test exclusions,
including four binding/review cases, and its ARM64 debug APK builds. Two native
iOS tests pass in the separate simulator host and Keychain group: unbound and
wrong-node attempts issue no request or clear, and a stale review preserves the
changed stored attempt. These use synthetic records and loopback configuration,
not real nodes or a funded wallet. The native simulator app and unsigned ARM64 iOS Release app build; this is
not physical-device, interactive review-dialog or live settlement acceptance.
The wallet-bound portable backup envelope and cross-platform restore acceptance
remain open.


### Stale mobile node-response recovery — 2026-11-18

A native iOS regression reproduced a delayed successful response deleting a
replacement saved record with the same payment hash. Completion now compares
the complete durable record with the cached attempt before clearing it. New
attempts also recheck storage before writing, and status checks reject replaced
records before contacting the node. Changed records remain unresolved rather
than being overwritten by a stale outcome.

Android captures the exact record and connection before send/status RPCs, then
checks both cached and durable state before applying the response. Its existing
payment gate serializes these checks and writes with other payment operations.
No automatic send or retry is added.

The failing iOS case passes after the fix. All six isolated native Keychain
recovery cases pass, including normal completion and stale-record rejection
before network access. Android has 112 passing JVM cases and four live-test
exclusions, with a successful ARM64 debug build. These synthetic tests establish
stale-response handling, not portable backup, live settlement or power-loss
acceptance.


### Mobile Jars session isolation and API 35 investigation — 2026-11-18

Android payment history now belongs to the client and authorization that opened
it. Replacing credentials or locking the session disposes the page and its
lookups instead of silently reloading under another authorization. A new
instrumentation regression failed before the change and passes after it,
including the assertion that a replacement token triggers no history request.
iOS now observes authorization changes as well as wallet/endpoint changes,
closes history and reviews, and cancels the deferred navigation from send to
history. The ordinary iOS unknown-payment/timeout recovery UI test passes;
automated iOS credential-switch interaction is not yet covered.

Android run `44285160644` at `201da5e1` passed both native ABI builds and API 36,
but API 35 timed out waiting for Jars history before any payment check. The
retained screenshot was taken after later cases, so it does not establish the
cause. The fixture now retains its synthetic screen, request counts and UI
semantics at that exact failure. No timeout increase, hidden retry or disabled
assertion was added. A full local API 35 ARM64 run passed all 48 existing cases;
after the separate session fix, all 13 focused Jars cases pass. This does not
prove the intermittent CI failure is fixed. The next run, `44290387352` at
`047dfa57`, passed both native ABIs and API 35/36 with the new diagnostics and
session regression. The earlier failure's cause remains unconfirmed.

The Android debug/test APKs, existing 112 JVM tests (four live exclusions),
native unsigned iOS Release build and repository checks pass. Tests use
synthetic sessions and intercepted requests; no real maker, node or funds are
involved. The shared desktop Jars UI already closes history and invalidates
responses on wallet-session exit; no desktop runtime changed in this increment.

### Native mobile encrypted-backup interoperability — 2026-11-18

The native backup tests now exchange actual platform exports. Android restores
the public synthetic version-2 regtest snapshot through JNI and encrypts its
native re-export with Android AES-GCM. An isolated iOS test host decrypts that
archive with CryptoKit, restores it through the C ABI and exports it again.
Android then decrypts and restores the iOS export. Checked fixtures and explicit
regeneration instructions are in `mobile/Tests/NativeBackupFixtures`; neither
platform includes them in the production app's resources.

Both directions preserve the selected SegWit account, the next address in each
on-chain account, and the exact unresolved payment reference. Wrong seeds and
networks are rejected. The restored unknown payment blocks new quotes and
sends; the archive does not restore spending approval. Two Android native
instrumentation cases pass on the owned API 35 ARM64 emulator, and the iOS
interop case passes on an ARM64 simulator with the current native library.
The full mobile Rust suite passes 55 tests with the existing external Electrum
case excluded. Repository checks and both native test builds pass. The Android
cases are included in the standard API 35/36 CI runner, including changes to
the shared fixture path as a workflow trigger.

This is native database and encrypted-format acceptance using unfunded test
wallets. It does not complete the portable app-state envelope, profile migration,
remote-node/Bridge credential policy, live reconciliation, server restore or
physical-device acceptance. No payment or network connection was made.

### Mobile backup profile installation acceptance — 2026-11-18

Both app adapters now have native tests for restoring the other platform's
encrypted archive alongside an existing hot wallet. A mismatched seed is
rejected without changing the current profile or its receive address. A valid
restore creates a separate selected profile; a second import is rejected without
replacing either wallet. Switching back and forth preserves the original address
and restored uncertain-payment warning. Android also closes/reopens its engine,
and iOS reads the committed selection through a fresh Keychain-backed adapter.

Three focused Android instrumentation cases pass on the disposable API 35 ARM64
emulator, and two native iOS cases pass on an ARM64 simulator. These tests use
synthetic regtest fixtures, without services or payments. They cover profile
installation and selection for the current archive format, not migration of
older app-level warnings or remote-node/Bridge records.

At `11e16701`, CI run `44295322671` passed both native ABI builds and all 51
instrumentation cases in API 36. Its API 35 job failed before compilation because
Gradle could not resolve the unchanged Compose plugin `2.2.10`; no API 35 test
result exists for that run. The failure logs are retained. The same dependency
resolved in API 36, but the underlying repository/network failure is not known.
Lightning regression run `44295322869` passed. Later revisions require their own
CI acceptance; this is not a complete coordinated release result.

### Windows native node review interaction — 2026-11-18

The Windows QA runner now exercises the real Tk/Win32 node replacement dialog,
without mocking the confirmation. It locates only the current test process's
dialog and activates its native Cancel and OK buttons. Cancel retains edits and
does not submit a setup request. Confirm submits exactly one explicitly confirmed
replacement, clears the password input and disables repeated submission. The
review contains the endpoint, username and Tor choice but not the password.
Only the downstream setup RPC is intercepted; this test owns no wallet, node
connection or daemon and uses public synthetic input.

The dedicated native Windows CI step in run `44303445276` passes at `965a3c31`.
The same test is included in the frozen QA runner, whose complete prerequisite
and bundled-Jars runs are still pending. Seven local shared-shell controller
tests pass, with two real-daemon cases explicitly excluded from that narrow run;
repository checks pass. This is dialog interaction acceptance, not a signed
installer, installed node change or combined runtime acceptance.

Android run `44299001483` at `2a299374` now passes both native ABIs and all 52
instrumentation cases on each of API 35 and API 36. The previous API 35 dependency
resolution failure did not recur; no dependency version or retry policy changed.


### Explicit XBT script verification — 2026-11-18

The native Apple Silicon run uses the checksum-verified Knots
29.4.3.knots20260508 consensus library and all published verification flags.
`just unit-xbt "-- --include-ignored"` passes 173 protocol tests and 38 support
tests, including the previously excluded dust-placement fuzz case. Modified
outputs, input amounts, other-input scripts, signature bytes and sighash types
are rejected. StandardV2 forfeits and complete VTXO chains use the same oracle.

Current fixed VTXO signatures are generated with the XBT implementation and
accepted by Knots. Historical Bitcoin v1/v2 encodings still decode and round-trip,
but their signatures and historical forfeit bundle cannot authorize XBT. No
production signature validation or serialization format changes.

The new Linux CI job pins the official archive checksum and runs the same suite.
Both branch runs pass at `1bcf3425` (`44381996081`, `44381996056`).
The separate owned-node harness now also passes on native Apple Silicon Knots:
Taproot and SegWit rejection before activation, acceptance after activation,
tamper/legacy-digest rejection on the same unspent outputs, mining, reorg and
mempool recovery across restart. Its initial remine tried to regenerate an
explicitly invalidated block; the harness now advances mock time to generate a
different header. No product change was required.
The full wallet regression suite also passes all 297 tests after fixture changes.
The new node step is wired into Linux CI; that added step remains pending.
Live settlement, complete Ark lifecycle and final installed artifacts remain
separate gates.
See [the test instructions](../docs/xbt-consensus-tests.md).

## Reusable BOLT12 bridge integration (November 18)
The user explicitly added this capability to the release scope. iOS, Android and
shared server/desktop flows now register, recover and revoke amountless receiving
offers; outgoing BTC offers route into that flow, and issued XBT offers hand off
to existing Ark/CLN/LND reviews. See [BRIDGE-BOLT12.md](BRIDGE-BOLT12.md) for the
verified deployed contract and management-key recovery policy. Synthetic protocol,
recovery, UI and build checks do not close live settlement or signed-package gates.


### Initial release identities and distribution — 2026-11-19

The owner confirmed that Android Play and Windows signing accounts do not exist.
Windows distribution is an MSI or EXE in GitHub Releases only. Do not substitute
Microsoft Store distribution or treat a self-signed certificate as a trusted
publisher certificate.

New RSA-4096 Android app and upload identities and an Ed25519 release-manifest
identity are stored outside the checkout. Public certificates, fingerprints and
the repeatable Android signing tool are in `deployment/signing`. Passwords are in
the macOS Keychain; the signing helper refuses interactive authentication.
An encrypted recovery archive has two local copies. An isolated restore verified
both Android certificates, a signature from the recovered Linux key and the
recovered macOS key against its certificate request. An off-device recovery copy
and separately held recovery key are still required; two copies on one Mac do
not close disaster recovery.

Android release builds now use `xyz.paperclip.wallet.android`, version 0.2.0 (5).
Debug builds retain the preview application ID and label. Release signing is a
separate step and cannot fall back to the debug key. Initial distribution uses the APK signed with the app key.
Verify installation and upgrade of the final downloadable APK. The local macOS Developer ID request is prepared, but Apple issuance
and notarization require account access. No trusted Windows certificate has been
issued, no enrollment has been purchased and no candidate has been published.

The prior Android preview CI `44550405904` initially failed during dependency
download. The exact dependencies were subsequently reachable, and a rerun passed
both API 35/36 app jobs and both native architectures. This is evidence for
`f4332473`, not acceptance of the new release identity or final signed packages.


The local Android 0.2.0 (5) candidate now has a verified app-key APK signature,
a separate upload-key AAB signature and a signed checksum manifest. Rust release
libraries were rebuilt for ARM64 and x86_64. Package checks verify the production
ID and label, non-debuggable state, both ABIs and 16 KB alignment of every native
ELF load segment. Fresh API 36/16 KB emulator installation and authenticated
onboarding launch pass. A same-version in-place reinstall preserves a synthetic
app-data marker, and Android rejects an update signed by an unrelated key.
The release build ignores the debug screenshot/unlock flag. No wallet was
created or funded in these checks. These checks do not establish a Play-delivered
update, migration of a funded wallet, physical-device acceptance or live payments.

Current Android JVM checks pass 114 tests with four explicit live exclusions.
Release lint completes with zero errors, 42 warnings and three hints. Required
`just checks` passes. Candidate binaries and detailed evidence remain private;
no release upload or publication has occurred.

### QR wallet boarding entry — 2026-11-19

The iOS QR wallet dashboard and on-chain account now link directly to Move to Ark.
Users explicitly select a same-network mobile hot wallet, then enter the existing
reviewed QR funding flow with the hardware source preselected. Watch-only and
other-network recipients are excluded. The receiving mobile wallet owns the Ark
keys; the chooser explains this before switching wallets. Opening this route does
not prepare or approve a payment. Native simulator checks cover recipient
selection, source retention and returning to the receiving wallet without replay.

Android has the equivalent dashboard route and destination selection, retains the
source across wallet switching, and offers a connection action before review.
The recipient-address field is now shown only for ordinary hardware payments,
not Ark boarding. Physical signer and funded boarding acceptance remain open.

Verification: Xcode native iOS simulator navigation/back test and unsigned device
Release build passed. Android debug build, 114 unit tests (4 explicit live cases
excluded), and two isolated API 36 screen tests passed. These tests create no
quotes, signatures or payments; they do not close physical signing or live Ark
boarding gates. Repository pre-commit checks passed. No funded device update or
public distribution was performed for this change.

### Integrated Jars defaults and desktop Lightning organization — 2026-11-19

The shared web UI now discovers Jars wallets on entry and opens creation for an
empty host or unlock for existing wallets. External setup/handoff links are gone;
creation still requires review, password verification and recovery-word backup.
An unavailable service offers a retry, not a second wallet creation.

StartOS candidate 0.10.0:7 changes the absent Jars setting to enabled and resolves
its installed Knots dependency independently of the main wallet backend. Explicit
disable choices and existing wallet connection settings remain preserved. The
restricted RPC process, loopback HTTPS, separate volumes and public-certificate
mount remain intact. New Umbrel packages require a pinned tested Jars companion;
the image pipeline builds/tests both architectures and carries both image pins.

Lightning now begins with distinct Ark and CLN/LND wallet cards and a separate
Bridge section. Ark send, receive, reusable offers and payment lookup have
focused task views. Leaving a task invalidates a delayed Ark payment review,
even if the user returns before the quote arrives.

Validation: shared web/transport/QR checks; browser navigation at 390/800/1280px;
Jars creation/interruption/backup, maker/tools and direct/CoinJoin/bond/withdrawal
recovery; CLN/LND and all three Bridge browser suites; delayed-response tests;
46 package/runtime contract tests; StartOS wrapper type check, bundle and executed
fresh/upgrade/disabled/missing-node daemon tests; required `just checks` and
shared-source hashes. Screenshots use synthetic unfunded fixtures. Installed
StartOS default startup/upgrade and actual bundled-host node connectivity still
need candidate acceptance; these tests do not establish live payment settlement.
No production service was restarted or updated by this change.

### Jars QR pairing over Tor — 2026-11-19

All mobile clients and the shared StartOS/Umbrel/native-desktop web UI now expose
Tor pairing explicitly. The host form defaults to Tor, discovers a published
onion hint where supplied, retains a direct HTTPS option, and invalidates a
visible code when its connection or permissions change. StartOS reads its own
published interface addresses; Umbrel passes the platform's hidden-service name.
Neither integration creates a new public listener or changes host Tor settings.
Native desktop shells use the same pairing form; automatically hosting a native
onion service is not implemented by this change.

iOS/Android review shows Built-in Tor and connection progress. Both reject
malformed onion pairing hosts and retain pin validation. iOS onion requests use
a bounded 90-second request timeout, retaining no proxy failover. The Android
local SOCKS test verifies domain-name routing, the scoped endpoint/header and
no credentials in URL/body; existing pin/retry/redirect tests remain passing.
Installed mobile-to-host Tor pairing and revocation must still be accepted on
final packages; these local checks do not establish live reachability.

Validation for this change: six Rust pairing tests, 22 shared Swift Jars tests,
27 Android JVM pairing/transport tests, one native iOS and one Android emulator
Tor review/cancel test, four package contracts, StartOS typecheck/bundle/daemon
contracts, and the Jars browser suite at 320/390/840/1280/1440 pixels pass.
`just checks` and the shared-source checksum manifest pass. The first generic
iOS simulator build requested an unavailable x86_64 Rust library; the native
ARM64 simulator build/test passes. The first Android UI run was before the test
emulator unlocked; software rendering and an unlocked rerun pass. No physical
wallet, production service, live pairing grant or payment was changed.

### Read-only Jars order book — 2026-11-19

The existing market comparison now also returns supported public offers. iOS,
Android and the shared StartOS/Umbrel/Linux/macOS/Windows UI provide fee/capacity
sorting, eligibility filtering, ten-offer pages and explicit snapshot freshness.
The median still uses one cheapest eligible offer per verified bonded maker;
showing an offer is not an approval to trade. No spending or pairing permissions
are expanded, no raw bond proof or wallet data is relayed, and old hosts display
an update message instead of an empty order book. Local verification and final
source revision are recorded in the private readiness log; installed host/mobile
acceptance remains separate from synthetic validation.

Validation: eight watcher/normalization tests, 23 shared Swift Jars tests, 25
Android JVM Jars tests, and native iOS/Android order-book navigation/pagination
checks pass. Browser fixtures exercise sorting, filters, pages, malformed data,
empty/stale/unavailable responses and preserved maker terms across five widths.
The first Android attempt was blocked by the owned emulator’s System UI ANR;
after recovery, the test passes. No live maker was started or payment made.


### Jars pairing certificate setup — 2026-11-20

StartOS now supplies trusted host origins and its public CA for bounded,
credential-free discovery of the actual HTTPS leaf fingerprint. New pairing QR
codes include that fingerprint automatically; iOS and Android retain their
existing TLS validation. Shared Umbrel/Windows/web pairing also gains automatic
published-address selection, advanced manual trust settings and stale-result
rejection. Windows does not publish a new listening service, and Umbrel retains
its existing published onion route. Mobile certificate failures now explain how
to create a fresh code or use Tor instead of displaying only a platform TLS error.
Synthetic CA/hostname/redirect rejection, native mobile tests and wrapper address
fixtures are separate from installed-host pairing acceptance. Existing iPhone
codes do not acquire a missing pin retroactively. Validate a newly generated code
on the updated StartOS package before closing installed phone-pairing acceptance.

Validation: shared REST unit suite 120 passed, one live credential test explicitly
excluded; Swift Jars 24 and TLS challenge 1 passed; Android Jars 26 passed; native
ARM64 iOS simulator build and Android debug APK build passed. Jars browser flows
passed at 320/390/840/1280/1440 pixels, with a final 390-pixel run also checking
HTTPS-only fallback and stale-certificate rejection. Shared web/transport and
package composition checks passed. `just checks` passed. An initial generic iOS
simulator build requested x86_64 against the existing ARM64 Rust archive; selecting
the native ARM64 target resolved that build invocation issue. No installed-phone
or live StartOS TLS claim is made from these results.
