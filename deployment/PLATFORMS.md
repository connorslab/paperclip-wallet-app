# Paperclip Wallet on Umbrel and StartOS

Paperclip Wallet supports Linux x86-64 and ARM64. Install the published package
for your platform and back up your complete wallet before updating.

## On-chain accounts

The balance card opens on native SegWit (BIP84). Select Taproot (BIP86) to use your existing Taproot balance, addresses and payment history. Switching changes the account you view, send from and receive into. It never moves funds. Each tab remembers the selection per wallet. Back up the whole app to retain both accounts. QR and watch-only wallets keep the address type you paired.

## Sign in

- **Umbrel:** use the app password displayed for Paperclip Wallet in Umbrel.
- **StartOS:** open Paperclip Wallet → Actions → Show wallet access token,
  then paste that token into the wallet.

These credentials grant wallet access. Do not enter your platform account password
or recovery phrase. Existing credentials are preserved during an update.

## Connect your node

New wallets default to `https://ark.paperclip-xbt.xyz`. Custom server settings are
preserved. Choose an XBT/Blake2b-compatible node; a Bitcoin SHA-256 node cannot be
used for this wallet.

On StartOS, the **Node connection** action can reuse the installed Knots Blake2b
companion's RPC connection and cookie. On Umbrel, add the Kilombino community
store in App Store settings and install **Bitcoin Knots** from that store.
Paperclip connects the bundled Jars service to that node automatically.
[Kilombino community store](https://github.com/Kilombino/umbrel-store)

On Umbrel installations that already run **Knots (BLAKE2b) Companion** from
PaulsCode, the package built with `--umbrel-node-app bitcoin` can use that
existing node. Select the companion as the Bitcoin provider. Version 29.5.0.0
supports fresh Jars wallets through its descriptor wallet RPC. Restoring an old
wallet may require an archival node if Knots has already pruned blocks that
the wallet needs to rescan.

For an on-chain wallet using an Electrum index, choose **Node connection**
during setup. StartOS offers Electrs and Fulcrum, including their pruned
variants, through its Node connection action. On Umbrel, install
[PaulsCode Fulcrum Pruned or Electrs Pruned](https://github.com/paulscode/umbrel-store)
or [Kilombino Electrs Pruned](https://github.com/Kilombino/umbrel-store) before
starting Paperclip. Choose the BLAKE2b provider in that app and wait for sync.
Paperclip lists these local apps separately at startup. It checks the selected
server on the private app network before creating the wallet. A listed app
may be offline or following the wrong chain. Use manual Electrum setup for
other servers, including Tor. No public port is required.

Jars still needs a Knots wallet RPC connection. The Umbrel generator also
accepts `--umbrel-node-app paulscode-knots-blake2b` to depend directly on
the companion while another Bitcoin provider remains the default.

Select **Use installed XBT node** to
use it for the main wallet as well. An existing main wallet keeps its saved
connection. Manual RPC setup remains available in wallet settings.

Use a synchronized transaction index, or configure the bundled private pruned-node
adapter as described in `BUNDLED-PRUNED.md`. Keep RPC on the private service network
or an authenticated encrypted connection. Do not expose RPC or wallet ports to the
public Internet.

## Sync and payment status

You can sign in while your node is syncing or unavailable. Unavailable balances
are labeled rather than shown as zero. Open **Settings → Check connections** for
connection information. A snapshot node may reach the current block while its
historical validation and transaction index are still catching up.

Result screens distinguish completed, failed, pending, and unknown payments.
On-chain submission still needs confirmations. After an interrupted payment,
check Activity and payment status before trying again; the wallet does not resend
a payment automatically.

Lightning uses the connected ASP's service. You do not need to install a local
Lightning node. Available features depend on the ASP's advertised capabilities.

## USD estimates

On mainnet, the desktop and server wallets show approximate USD equivalents.
The host requests the public [XBT.live quote](https://xbt.live/api/widget) over
HTTPS and shares it across open sessions for five minutes. XBT.live can see
the host’s outgoing IP address. Paperclip sends no wallet identifiers, amounts
or credentials with this request. Conversions happen in the browser.

Quotes older than 15 minutes show their age. After 24 hours estimates disappear
until a fresh quote arrives. Check the amounts and fees in sats before approving
a payment. Price availability has no effect on signing or sending.

## Keep the wallet online

Automatic VTXO maintenance runs while the wallet service is online, even after
you close the browser. Keep the blockchain backend and ASP reachable and allow
for refresh fees. Stopping the service stops maintenance and BOLT12 offer handling.
Existing manually configured wallets retain their maintenance settings.

## Create a hot wallet

Use HTTPS, the host's Tor onion address, or the local desktop app. If you
use the installed Knots node, wait for Paperclip to verify the transaction
history. Setup shows how many blocks remain and checks again automatically.

Choose **Create new wallet**. In a private place, write all 12 or 24 seed
words on paper in the order shown. Choose **I wrote them down**. Type each
word from your backup and choose **Verify and create wallet**. If the words
do not match, choose **Review words**. Never share the words with support.

Setup does not save a wallet until you verify the words. If you cancel,
hide the page or let the 30-minute timer expire before verification, discard
the draft backup. If the connection drops after you submit, keep the backup.
Lock and unlock to check whether the wallet exists before you try again.
Existing wallets do not ask you to enter the seed after an update.

## Backup and recovery

Back up the complete app state, including keys, databases, configuration,
authentication and payment history. Keep the main wallet and Jars recovery
words separately. The main seed alone cannot recover all Ark state or the
separate Jars wallet.

On **Umbrel**, open **Settings → Backups** and confirm the Paperclip app is included.
Keep all four directories together in the app-data directory.

| Directory | Contents |
| --- | --- |
| `data/` | Main wallet keys, Ark state, wallet settings and authentication |
| `jam/` | Encrypted Jars wallets, bond records, payment journal and private service keys |
| `jam-rpc/` | Credentials used between Jars and its node RPC filter |
| `jam-public/` | Public certificate the wallet uses to authenticate Jars |

For a consistent Umbrel backup, stop the Paperclip app before choosing
**Back up now** and keep it stopped until the backup completes. Umbrel backs up
application files while apps are running by default. Its SQLite snapshot step
applies to Umbrel's own databases. Keep these directories on the app's internal
storage. Umbrel excludes external mounts from the normal backup.
[Umbrel backup guide](https://umbrel.com/support/backups-and-recovery/backing-up-your-data) ·
[umbrelOS snapshot implementation](https://github.com/getumbrel/umbrel/blob/a72dac249974d1603be9423d3cf6ac1a2d8f65f9/packages/umbreld/source/modules/backups/backups.ts#L645-L665)

On **StartOS 0.4**, use the bundled Paperclip package's service backup to capture
`main`, `jam`, `jam-rpc` and `jam-public` together. For a manual file copy on
either host, stop every Paperclip service first. Restore into a stopped instance
with the original file permissions and ownership, including wallet uid/gid 1000.
Keep the original instance offline while verifying the restored instance.
Unlock the main wallet and Jars, check
the balances and bond records after sync, and reconcile any payment marked
unknown against its existing transaction before sending again.

The wallet generates its own keys; the Umbrel seed is not used as a wallet seed.
An authentication mismatch after restoration stops startup rather than silently
replacing the token. Do not downgrade a wallet with state newer binaries created.

## Coordinated release

The next major release targets iOS, Android (direct signed APK), Umbrel,
StartOS, and signed Linux, macOS and Windows desktop packages together. The
desktop packages use the same frontend and wallet backend as the host packages,
including bundled Jam and mobile pairing. Native installation, signing,
data-preserving upgrades and recovery are required release gates; desktop
packages are not available yet. See [the release acceptance matrix](COORDINATED-RELEASE.md)
for the shared source freeze, remaining feature gaps and publication sequence.

## Package development

### Create and back up a Jars wallet

Bundled JoinBlaket starts with Paperclip. Open **Jars** to create a wallet,
or unlock one already on the host. Choose a name and a separate Jam password of at least 12 characters,
review creation, then back up the recovery words. No funds move during setup.
Paperclip verifies the Jam password again before displaying the words. Write them
down privately and confirm the requested words; do not use a mobile or QR signer
seed. These Jars have their own keys.

If creation is interrupted, use **Check creation status** or find and unlock the
same named wallet. A retry requires a fresh review with the same filename; the
daemon refuses to overwrite an existing wallet. The browser keeps only the pending
filename in session storage. This reminder is not a server backup or a durable
cross-browser setup record. **Back up Jars wallet** remains available after unlock.

Recovery words require owner authentication and a fresh Jam password check. They
are cleared when their dialog closes, the page changes, the tab is hidden or the
wallet locks. Phone pairings cannot create wallets or view recovery words. Also
back up the complete host volumes: recovery words alone do not preserve all
wallet history, payment recovery records, pairing records or configuration.

### JoinBlaket connection

Paperclip hosts the separate JoinBlaket/Jam wallet used by the **Jars** page.
Its five jars are Jam's mixdepths. The page shows confirmed, pending, frozen
and fidelity-bond funds separately. Existing Kilojoin recovery stays available.

For a custom deployment of this candidate, configure the wallet daemon with:

- `BARKD_JOINBLAKET_URL`: the Jam HTTPS origin, optionally with a base path.
- `BARKD_JOINBLAKET_CA_FILE`: optional PEM CA file mounted read-only for a private
  HTTPS service. Certificate and hostname validation remain enabled.
- `BARKD_JOINBLAKET_TOR_PROXY`: optional `socks5h://host:port`; required for onions.

Do not put credentials in the URL. Paperclip's normal API authentication is
required. The browser unlocks Jam with its separate password and optional BIP39
passphrase; its bearer token stays in memory and clears on locking Paperclip.
The bridge only contacts the administrator-configured upstream. Address
generation and maker actions are never automatically replayed, including Jam's
state-changing GET endpoints. After an uncertain maker action, refresh status
before another action. The maker continues on the Jam server when Paperclip closes.

### Release validation

Build images from the reviewed source using `deployment/Dockerfile`, test both
architectures, then pin the multi-architecture digest. `deployment/package.py umbrel` generates Umbrel packaging. StartOS 0.4 packaging is maintained in
[paperclip-wallet-startos](https://github.com/connorslab/paperclip-wallet-startos).
The generator's `startos` mode is a legacy 0.3.5 wrapper, not a 0.4 release.

Build and unit-test results do not establish device installation, complete backup
restoration, or successful financial settlement. Release notes describe the
checks actually completed. This is beta software and has not been independently
audited.


## Pairing mobile Jars with a Paperclip host

Unlock Jars on the host and choose **Pair a phone**. Select the permission
you want to grant for this wallet. **Manage Jars** permits balances, receiving,
maker controls and payment status. **Manage Jars and send payments** also lets
the phone review and submit Jars transactions. Access lasts up to 30 days.
The main wallet, recovery words and pairing controls stay on the host.

Choose **Tor** to use the host's published onion address or **HTTPS** for a
direct connection. StartOS can include the verified host certificate in the
code. If a private certificate cannot be verified automatically, use Tor or
enter a fingerprint you verified on the host. Scan the private QR from the
phone's Jars page, check the server, wallet and permissions, then choose
**Verify and save connection**.

To remove access, revoke the phone on the host. Forgetting it on the phone
clears the local copy. After a Jam lock, restart or restore, unlock Jars on
the host and create a new pairing. The main-volume backup includes the
`jam-pairings` records. Jam keeps the active session in memory.

### Integrated Jars candidates

New Umbrel candidates require both `--image` and `--jam-image`, each pinned to a
verified multi-architecture digest. The image workflow tests the Jars companion
on each architecture and retains its pin as `jam-image.txt`. Omitting the
companion is an error; it must not produce a wallet with a dead Jars setup page.
The Umbrel package version is 0.10.7 and the wallet daemon version is 0.10.0.
If a fresh install reported `Datadir has unexpected contents: /data/wallet/tor`,
update in place. When the app starts, it moves the existing Tor directory to
`/data/wallet-tor` within the same persistent volume. If setup is still pending,
retry creation or restore. Never force creation or delete wallet files. If both
Tor directories already exist, startup stops to preserve both copies.
On umbrelOS 2.0, local HTTPS phone pairing verifies Umbrel's published
certificate and includes the leaf fingerprint in the Jars pairing code.
Its default node dependency is `kilombino-bitcoin-knots`. Jars checks wallet
RPC through its restricted filter before starting. On a freshly installed
node, Jars also waits until Knots has validated blocks past BLAKE2b activation.
The main wallet stays available during this wait. For an installation
where the virtual `bitcoin` dependency supplies an XBT node with the standard
`APP_BITCOIN_NODE_IP` and `APP_BITCOIN_RPC_*` exports, package with
`--umbrel-node-app bitcoin`.
The mining-oriented `blake2b-bitcoin-knots` package disables wallet RPC by
default. Use `--umbrel-node-app blake2b-bitcoin-knots` for Jars only when
the operator has enabled descriptor wallet RPC on that node.
StartOS 0.4 uses its native wrapper: Jars defaults on and resolves the installed
Knots (BLAKE2b) node independently of the main wallet's saved connection. An
explicitly saved disable choice remains respected. Native desktop packages
already start their bundled Jars runtime.

The shared Jars page discovers wallets when opened. Empty hosts go straight to
creation and backup; existing hosts offer unlock. No external Jam setup link is
needed. This does not create keys, start a maker or submit a payment on navigation.
The Lightning landing page separates Ark payments, connected CLN/LND wallets and
the cross-network Bridge. Ark send, receive, offers and status use focused task
views and retain the same payment review and unknown-outcome protections.
