'use strict';
let token = '';
let network = null;
let chainFocus = null;
function focusKey() { return 'paperclip.onchain.' + (globalThis.PaperclipAccounts?.hotProfileId || 'main'); }
function showChainFocus(focus) {
  chainFocus = focus;
  $('chain-focus').hidden = !focus;
  for (const button of $('chain-focus').querySelectorAll('button')) {
    button.setAttribute('aria-pressed', String(button.dataset.focus === focus));
  }
  $('other-chain-balance').hidden = true;
  for (const label of document.querySelectorAll('[data-chain-account]')) {
    label.textContent = !focus ? 'ON-CHAIN' : focus === 'segwit' ? 'ON-CHAIN \u00b7 NATIVE SEGWIT' : 'ON-CHAIN \u00b7 TAPROOT';
  }
}
let uncertainMutation = sessionRead('paperclip.uncertain') === '1';
let submissionJournal = false;
let lightningEnabled = false;
let lightningDebitLimit = false;
let hardwareArkEnabled = false;
let setupPending = false;
let setupDefaultsLoaded = false;
const $ = id => document.getElementById(id);
const status = text => { $('status').textContent = text; };
let walletMutations = 0;
function walletContext() { return {token, generation:globalThis.PaperclipAccounts?.generation ?? 0}; }
function currentWallet(context) { return token===context.token && (globalThis.PaperclipAccounts?.generation ?? 0)===context.generation; }
const runningControls = new Map();
function resetWalletControls() {
  for (const button of runningControls.keys()) button.disabled=false;
  runningControls.clear();
  showReferenceRecovery(null);
}
async function api(path, body, method, signal, focus = chainFocus) {
  const account = globalThis.PaperclipAccounts?.selectedId || '', generation = globalThis.PaperclipAccounts?.generation ?? 0;
  // Jam has its own wallet authorization. Selecting a public account must not
  // hide that independent wallet or grant access to any hot-wallet operation.
  const separateWallet = ['joinblaket/connection','joinblaket/request','joinblaket/pairings','joinblaket/pairings/revoke'].includes(path);
  const qrRecovery = path==='submissions' && (body===undefined || body?.operation==='hardware/board/commit') || ['submissions/ack','submissions/check'].includes(path);
  if (account && !qrRecovery && !path.startsWith('hardware/') && !path.startsWith('/api/profiles') && !separateWallet) throw new Error('This action belongs to the hot wallet. Switch wallets first.');
  const mutation = (body !== undefined || (method && method !== 'GET')) && !(path === 'hardware/request' && ['refresh','inventory'].includes(body?.operation));
  if (mutation) { walletMutations++; globalThis.PaperclipAccounts?.busyChanged(); }
  try {
    const result = await PaperclipTransport.request(path, {body, method, token, segwit: focus === 'segwit', profile: separateWallet ? '' : globalThis.PaperclipAccounts?.hotProfileId || '', signal, ...(path === 'joinblaket/request' && body?.operation === 'prepare_payment' && body.send?.coinjoin === true ? {timeoutMs:190000} : path === 'submissions' && body !== undefined ? {timeoutMs:190000} : path === 'hardware/request' ? {timeoutMs:150000} : (path.startsWith('remote-node/') || ['bridge/quotes','bridge/prepare-funding','bridge/fund','bridge/prepare-ark-funding','bridge/fund-ark'].includes(path)) ? {timeoutMs:190000} : path === 'bridge/check' ? {timeoutMs:60000} : {})});
    if (generation !== (globalThis.PaperclipAccounts?.generation ?? 0)) throw new Error('Wallet changed. Refresh the selected wallet.');
    return result;
  }
  catch (error) {
    if (error.message.includes('no pending lightning receive')) error.message = 'No received payment matches this invoice in this wallet. An invoice from another wallet belongs in Pay someone, not Received status.';
    if (error.message.toLowerCase().includes('dust') || error.message.includes('funded-HTLC minimum') || error.message.includes('No constructible Lightning input')) error.message = path === 'fees/ark/send' ? 'Ark payment or change is too small after recovery reserves. Check your balance and amount, or refresh eligible inputs. No payment was sent.' : 'Available Ark inputs cannot cover this payment with valid recovery reserves and change. Refresh eligible inputs to consolidate funds, or add Ark funds. Check Sent status before retrying.';
    throw error;
  }
  finally { if (mutation) { walletMutations--; globalThis.PaperclipAccounts?.busyChanged(); } }
}
function showUpdateTime(complete) {
  $('refresh-state').textContent = complete ? 'Updated ' + new Date().toLocaleTimeString([], {hour:'numeric',minute:'2-digit'}) : 'Some data unavailable';
}
let updateInFlight = null;
let nextAutomaticUpdate = 0;
async function update() {
  if (globalThis.PaperclipAccounts?.selectedId) return globalThis.PaperclipAccounts.refresh();
  if (updateInFlight && currentWallet(updateInFlight.context)) return updateInFlight.promise;
  const sessionToken = token;
  const promise = updateBalances(sessionToken);
  updateInFlight = {context:walletContext(), promise};
  try { return await promise; }
  finally { if (updateInFlight?.promise === promise) updateInFlight = null; }
}
async function updateBalances(sessionToken) {
  const accountGeneration = globalThis.PaperclipAccounts?.generation ?? 0;
  const other = chainFocus === 'segwit' ? 'taproot' : 'segwit';
  const results = await Promise.allSettled(['wallet/balance', 'onchain/balance', 'wallet/vtxos', 'exits/status/all', 'bitcoin/tip', 'boards/pending'].map(path => api(path))
    .concat(chainFocus ? [api('onchain/balance', undefined, undefined, undefined, other)] : []));
  if (!token || token !== sessionToken || accountGeneration !== (globalThis.PaperclipAccounts?.generation ?? 0)) return;
  const [balance, chain, vtxos, exits, tip, boards] = results.map(result => result.status === 'fulfilled' ? result.value : null);
  $('exits').textContent = JSON.stringify(exits, null, 2);
  const hasArkBalance = Number.isSafeInteger(balance?.spendable_sat) && balance.spendable_sat >= 0;
  const hasChainBalance = Number.isSafeInteger(chain?.confirmed_sat) && chain.confirmed_sat >= 0;
  $('ark-balance').textContent = hasArkBalance ? balance.spendable_sat.toLocaleString() : 'Unavailable';
  $('chain-balance').textContent = hasChainBalance ? chain.confirmed_sat.toLocaleString() : 'Unavailable';
  $('ark-payment-balance').textContent = hasArkBalance ? satText(balance.spendable_sat) : 'Unavailable';
  globalThis.PaperclipUSD?.set($('ark-payment-balance').parentElement,hasArkBalance ? balance.spendable_sat : null);
  $('payment-balance').textContent = hasChainBalance ? chain.confirmed_sat.toLocaleString() + ' sats' : 'Unavailable';
  globalThis.PaperclipUSD?.set($('chain-balance').parentElement,hasChainBalance ? chain.confirmed_sat : null);
  globalThis.PaperclipUSD?.set($('ark-balance').parentElement,hasArkBalance ? balance.spendable_sat : null);
  globalThis.PaperclipUSD?.set($('payment-balance').parentElement,hasChainBalance ? chain.confirmed_sat : null);
  if (chainFocus) {
    const inactive = results[6]?.value?.confirmed_sat;
    $('other-chain-balance').textContent = (other === 'segwit' ? 'SegWit' : 'Taproot') + ' \u00b7 ' +
      (Number.isSafeInteger(inactive) && inactive >= 0 ? inactive.toLocaleString() + ' sats confirmed' : 'Balance unavailable');
    $('other-chain-balance').hidden = false;
  }
  $('chain-unit').hidden = !hasChainBalance;
  $('ark-unit').hidden = !hasArkBalance;
  showRewards(hasChainBalance ? chain : null);
  $('chain-meta').hidden = !hasChainBalance;
  const pending = [chain?.trusted_pending_sat, chain?.untrusted_pending_sat];
  const pendingTotal = pending.every(n => Number.isSafeInteger(n) && n >= 0) ? pending[0] + pending[1] : 0;
  $('pending-balance').textContent = hasChainBalance && Number.isSafeInteger(pendingTotal) && pendingTotal > 0
    ? ' \u00b7 ' + pendingTotal.toLocaleString() + ' sats pending' : '';
  $('vtxos').textContent = JSON.stringify({balance, onchain: chain, vtxos}, null, 2);
  vtxoSnapshot = {balance: balance || {}, rows: Array.isArray(vtxos) ? vtxos : [], tip: Number.isSafeInteger(tip?.tip_height) ? tip.tip_height : null};
  renderVtxos();
  renderPendingBoards(boards);
  if (!vtxos || !balance) {
    $('vtxo-list').replaceChildren(); $('vtxo-summary').textContent = 'Recovery balances are unavailable. Check connections and try again.';
  }
  const incomplete = results.some(result => result.status === 'rejected') || !hasArkBalance || !hasChainBalance;
  nextAutomaticUpdate = Date.now() + (incomplete ? 120000 : 30000);
  $('wallet-readiness').hidden = !incomplete;
  $('wallet-readiness').textContent = incomplete ? 'Some wallet data is unavailable. Your node may be syncing or busy. Check connections in Settings before sending.' : '';
  showUpdateTime(!incomplete);
  globalThis.PaperclipLedger?.walletUpdated(chain, tip?.tip_height);
  return !incomplete;
}
async function run(button, operation) {
  const context=token?walletContext():null, ticket=Symbol();
  runningControls.set(button,ticket);button.disabled = true;
  status('');
  try { await operation(); } catch (error) { if(!context||currentWallet(context))status(error.message); }
  finally { if(runningControls.get(button)===ticket){runningControls.delete(button);button.disabled=false;} }
}
function accessToken(value) {
  // Umbrel supplies a random 32-byte app password, never a wallet seed.
  if (/^[0-9a-f]{64}$/i.test(value)) {
    return btoa(String.fromCharCode(0, ...value.match(/../g).map(hex => parseInt(hex, 16))))
      .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }
  return value;
}
async function connectWallet() {
    const session = token;
    const info = await api('wallet/identity');
    if (!session || token !== session) return;
    if (!['bitcoin', 'regtest'].includes(info.network) || info.exit_profile !== 2) throw new Error('Unsupported network or ASP recovery profile.');
    network = info.network;
    showChainFocus(info.segwit_account === true ? (sessionRead(focusKey()) === 'taproot' ? 'taproot' : 'segwit') : null);
    submissionJournal = info.submission_journal === 1;
    lightningEnabled = info.lightning_enabled === true;
    lightningDebitLimit = info.lightning_debit_limit === true;
    hardwareArkEnabled = info.hardware_ark_boarding === true && submissionJournal;
    $('ln-controls').disabled = !lightningEnabled;
    $('ln-capability').textContent = lightningEnabled ? 'Ark Lightning available \u00b7 payments depend on channel and Ark pool liquidity.' : 'This ASP has not enabled funded Lightning. Payment controls are unavailable.';
    $('network').textContent = network === 'bitcoin' ? 'XBT MAINNET \u00b7 EXPERIMENTAL' : 'XBT REGTEST';
    await globalThis.PaperclipAccounts?.restore();
    if (!session || token !== session) return;
    $('setup').hidden = true; $('login').hidden = true; $('wallet').hidden = false;
    $('ark-balance').textContent = 'Loading\u2026'; $('chain-balance').textContent = 'Loading\u2026';
    globalThis.PaperclipUSD?.refresh();
    $('submission-warning').hidden = !uncertainMutation;
    if (submissionJournal && !globalThis.PaperclipAccounts?.selectedId) await syncSubmissions();
    if ($('remember-session').checked) sessionWrite('paperclip.session', token);
    status('Signed in. Loading balances\u2026');
    void update().then(complete => { if (token === session && $('status').textContent.startsWith('Signed in. Loading')) status(complete ? '' : 'Signed in. Some wallet data is unavailable.'); }).catch(() => { if (token === session) status('Signed in. Check connections in Settings.'); });
}
async function unlockWallet(value) {
  token = accessToken(value);
  showChainFocus(null);
  try {
    await globalThis.PaperclipAccounts?.restoreHot();
    uncertainMutation = sessionRead(uncertainKey()) === '1';
    const existing = await api('wallet');
    if (existing.fingerprint !== null && typeof existing.fingerprint !== 'string') throw new Error('Unrecognized wallet status.');
    setupPending = false;
    if (existing.fingerprint === null) {
      if (!$('wallet').hidden) { $('wallet').hidden = true; await Promise.resolve(); }
      $('login').hidden = true;
      $('setup-back-wallets').hidden = !globalThis.PaperclipAccounts?.hotProfileId;
      if (!setupDefaultsLoaded) {
        const defaults = await api('/api/config').catch(() => null);
        if (typeof defaults?.arkServer === 'string') {
          try {
            const url = new URL(defaults.arkServer);
            if (['https:', 'http:'].includes(url.protocol) && !url.username && !url.password) {
              $('setup-asp').value = url.href === 'https://ark.paperclippool.xyz/'
                ? 'https://ark.paperclip-xbt.xyz' : defaults.arkServer;
            }
          } catch {}
        }
        setupDefaultsLoaded = true;
      }
      const installed = await api('wallet/platform-node').catch(() => ({available: false}));
      setupLocalOptions(installed);
      $('setup').hidden = false; setupBackend();
      status('');
      return;
    }
    await connectWallet();
  } catch (error) { token = ''; throw error; }
}
$('unlock').addEventListener('submit', event => { event.preventDefault(); run(event.submitter, async () => {
  const value = $('token').value.trim(); $('token').value = '';
  await unlockWallet(value);
}); });
function endpoint(id, protocols) {
  const value = $(id).value.trim();
  const url = new URL(value);
  if (!protocols.includes(url.protocol) || url.username || url.password || url.hash || url.search) {
    throw new Error('Use an HTTP(S) endpoint without embedded credentials, query, or fragment.');
  }
  return value;
}
const localSources = new Map();
function setupLocalOptions(installed) {
  const select = $('setup-backend');
  select.querySelectorAll('[data-local-source]').forEach(option => option.remove());
  localSources.clear();
  const labels = {
    fulcrum:'Fulcrum', 'fulcrum-pruned':'Fulcrum Pruned', electrs:'Electrs', 'electrs-pruned':'Electrs Pruned',
    'paulscode-fulcrum-pruned':'PaulsCode Fulcrum Pruned', 'paulscode-electrs-pruned':'PaulsCode Electrs Pruned',
    'kilombino-electrs-pruned':'Kilombino Electrs Pruned'
  };
  for (const [id, label] of Object.entries(labels)) {
    const umbrel = /^(paulscode|kilombino)-/.test(id);
    const url = 'tcp://' + id + (umbrel ? '_server_1' : '.startos') + ':50001';
    if (installed.indexers?.[id] !== url) continue;
    const option = new Option(label + (umbrel ? ' \u00b7 Umbrel' : ' \u00b7 StartOS'), id);
    option.dataset.localSource = '';
    select.add(option, select.querySelector('[value=manual]'));
    localSources.set(id, url);
  }
  const configured = installed.available === true || installed.configured === true;
  $('setup-installed').disabled = !configured;
  select.value = localSources.has(installed.preferred) ? installed.preferred : configured ? 'installed' : 'manual';
}
let nodeCheckTimer, nodeCheckId = 0, installedReady = false;
function stopNodeCheck() {
  clearTimeout(nodeCheckTimer);
  nodeCheckId++;
}
function updateCreateButton() {
  const button = $('setup-create');
  button.disabled = runningControls.has(button) || ($('setup-backend').value === 'installed' && !installedReady);
}
async function checkInstalledNode() {
  stopNodeCheck();
  const id = nodeCheckId, context = walletContext();
  const active = () => id === nodeCheckId && currentWallet(context) && token &&
    !$('setup').hidden && $('setup-backend').value === 'installed';
  if (!active()) return false;
  $('setup-node-refresh').disabled = true;
  const result = await api('wallet/platform-node?check=installed').catch(() => null);
  if (!active()) return false;
  installedReady = result?.ready === true;
  let title = 'Waiting for Knots', detail = 'Check that Knots BLAKE2b is running and synced. Paperclip will check again automatically.';
  if (installedReady) {
    title = 'Knots is ready';
    detail = 'Transaction history is up to date. You can create your wallet.';
  } else if (result?.state === 'indexing' && Number.isSafeInteger(result.remaining) && result.remaining > 0) {
    title = 'Preparing transaction history';
    detail = result.remaining.toLocaleString() + (result.remaining === 1 ? ' block left.' : ' blocks left.') +
      ' Keep Paperclip and Knots running. The first scan can take hours. You can return later.';
  } else if (result?.state === 'waiting_for_block') {
    title = 'Waiting for a historical block';
    detail = 'Knots needs a peer that has the missing block. Check its peer connections. Paperclip will resume indexing automatically.';
  } else if (result?.state === 'syncing') {
    title = 'Knots is syncing';
    detail = 'Wallet setup will be available once Knots and its transaction history are up to date.';
  } else if (result?.state === 'mismatch') {
    title = 'Could not verify transaction history';
    detail = 'Check that the companion node uses XBT mainnet and BLAKE2b. Wallet creation is paused.';
  }
  $('setup-node-title').textContent = title;
  $('setup-node-detail').textContent = detail;
  $('setup-node-refresh').disabled = false;
  $('setup-node-refresh').hidden = installedReady;
  updateCreateButton();
  if (!installedReady) nodeCheckTimer = setTimeout(checkInstalledNode, 15000);
  return installedReady;
}
$('setup-node-refresh').onclick = checkInstalledNode;
async function verifyLocalSource(id) {
  if (id === 'installed' && !await checkInstalledNode())
    throw new Error('Check the installed node status before continuing. No wallet was created.');
  if (!localSources.has(id)) return;
  status('Checking the selected indexer on XBT mainnet\u2026');
  const result = await api('wallet/platform-node?check=' + encodeURIComponent(id)).catch(() => null);
  if (!result?.ready) throw new Error('Could not verify this XBT indexer. Check that it is running, synced and using BLAKE2b. No wallet was created.');
  status('');
}
function setupChainSource() {
  const backend = $('setup-backend').value;
  if (backend === 'installed') return 'platform';
  if (localSources.has(backend)) {
    return {electrum: {url:localSources.get(backend), certificate_sha256:null, use_tor:false}};
  }
  if (backend === 'electrum') {
    const url = new URL($('setup-electrum').value.trim());
    if (!['ssl:', 'tcp:'].includes(url.protocol) || !url.hostname || !Number(url.port) ||
        url.username || url.password || url.search || url.hash || !['', '/'].includes(url.pathname))
      throw new Error('Enter an Electrum server address such as ssl://host:50002 or tcp://host:50001.');
    const pin = $('setup-electrum-pin').value.trim();
    if (pin && (url.protocol !== 'ssl:' || !/^[a-f0-9]{64}$/i.test(pin)))
      throw new Error('A certificate fingerprint requires TLS and 64 hexadecimal digits.');
    const onion = url.hostname.toLowerCase().replace(/\.$/, '').endsWith('.onion');
    return {electrum: {url: url.href, certificate_sha256: pin || null, use_tor: onion || $('setup-electrum-tor').checked}};
  }
  if (backend !== 'manual') throw new Error('Choose a chain connection.');
  const user = $('setup-user').value, pass = $('setup-password').value;
  if (!user || !pass) throw new Error('RPC credentials are required.');
  return {bitcoind: {bitcoind: endpoint('setup-rpc', ['http:', 'https:']), bitcoind_auth: {'user-pass': {user, pass}}}};
}
function setupBackend() {
  stopNodeCheck();
  installedReady = false;
  $('setup-node-check').hidden = $('setup-backend').value !== 'installed';
  updateCreateButton();
  if (!$('setup-node-check').hidden) {
    $('setup-node-title').textContent = 'Checking Knots\u2026';
    $('setup-node-detail').textContent = 'Verifying XBT mainnet and transaction history.';
    $('setup-node-refresh').hidden = true;
    void checkInstalledNode();
  }
  const manual = $('setup-backend').value === 'manual';
  const electrum = $('setup-backend').value === 'electrum';
  $('setup-local-help').hidden = !localSources.has($('setup-backend').value);
  $('setup-electrum-fields').hidden = !electrum;
  $('setup-electrum-fields').disabled = !electrum;
  $('setup-network').disabled = !manual && !electrum;
  if ($('setup-network').disabled) $('setup-network').value = 'mainnet';
  $('show-rpc-password').hidden = !manual;
  for (const id of ['setup-rpc', 'setup-user', 'setup-password']) {
    $(id).disabled = !manual;
    $(id).closest('label').hidden = !manual;
  }
}
$('setup-backend').onchange = setupBackend;
function setupDiceClear() {
  $('setup-dice-rolls').value = ''; $('setup-dice-ack').checked = false;
  setupSeedDisplay();
}
function setupDiceRolls() {
  const text = $('setup-dice-rolls').value.trim();
  const parts = text ? text.split(/[\s,]+/) : [];
  const sides = Number($('setup-dice-sides').value);
  if (parts.length > 1000 || parts.some(value => !/^[1-9][0-9]?$/.test(value) || Number(value) > sides))
    throw new Error('Enter valid physical dice rolls, up to 1000.');
  return parts.map(Number);
}
function setupSeedDisplay() {
  const dice = $('setup-seed-method').value === 'dice';
  $('setup-dice').hidden = !dice; $('setup-system-note').hidden = dice;
  $('setup-seed-summary').textContent = (dice ? 'Physical D' + $('setup-dice-sides').value + ' dice' : 'Secure system random') + ' \u00b7 ' + $('setup-seed-words').value + ' words';
  const minimum = {6:50,12:36,20:30}[$('setup-dice-sides').value] * ($('setup-seed-words').value === '24' ? 2 : 1);
  try { $('setup-dice-progress').textContent = setupDiceRolls().length + ' of ' + minimum + ' required rolls \u00b7 up to 1000'; }
  catch (error) { $('setup-dice-progress').textContent = error.message; }
}
function setupGeneration() {
  const method = $('setup-seed-method').value, words = Number($('setup-seed-words').value);
  if (!['system','dice'].includes(method) || ![12,24].includes(words)) throw new Error('Choose a seed source and 12 or 24 words.');
  const host = window.location.hostname;
  if (window.location.protocol !== 'https:' && !['localhost','127.0.0.1','[::1]'].includes(host) && !/^[a-z2-7]{56}\.onion$/.test(host))
    throw new Error('Use HTTPS, your Tor onion address, or a local desktop connection to back up your seed. This connection is not private.');
  if (method === 'system') return {method, words};
  const sides = Number($('setup-dice-sides').value), rolls = setupDiceRolls();
  if (![6,12,20].includes(sides) || rolls.length < {6:50,12:36,20:30}[sides] * (words === 24 ? 2 : 1) || !$('setup-dice-ack').checked)
    throw new Error('Complete the required rolls and confirm that you used fair physical dice.');
  return {method, words, sides, rolls, fair_dice_acknowledged:true};
}
for (const id of ['setup-seed-method','setup-dice-sides']) $(id).onchange = setupDiceClear;
$('setup-seed-words').onchange = () => { $('setup-dice-ack').checked = false; setupSeedDisplay(); };
$('setup-dice-rolls').oninput = setupSeedDisplay;
// Keep the phrase out of forms, storage, session history and global messages.
// Cancel before creation when the page goes into the background.
let cancelSeedBackup;
function verifySeedBackup(phrase, count) {
  if (typeof phrase !== 'string' || !/^[a-z]+( [a-z]+)*$/.test(phrase) || phrase.split(' ').length !== count)
    throw new Error('Could not prepare the seed. Update your Paperclip host and try again.');
  const dialog = $('seed-backup'), grid = $('seed-grid'), next = $('seed-next');
  const back = $('seed-back'), feedback = $('seed-feedback');
  return new Promise(resolve => {
    let inputs = [], checking = false;
    function clear() {
      for (const input of inputs) input.value = '';
      inputs = [];
      grid.replaceChildren();
      feedback.textContent = '';
    }
    function finish(value) {
      clearTimeout(timer);
      clear();
      phrase = '';
      cancelSeedBackup = null;
      next.onclick = back.onclick = $('seed-cancel').onclick = dialog.oncancel = dialog.onclose = null;
      dialog.close();
      resolve(value);
    }
    function render(verify) {
      clear();
      checking = verify;
      grid.dataset.mode = verify ? 'verify' : 'write';
      $('seed-stage').textContent = verify ? 'Seed backup \u00b7 2 of 2' : 'Seed backup \u00b7 1 of 2';
      $('seed-heading').textContent = verify ? 'Verify your backup' : 'Write down your seed';
      $('seed-instructions').textContent = verify
        ? 'Type all ' + count + ' words from your backup in order. Press Space or Enter to move to the next word.'
        : 'Write all ' + count + ' words on paper in this order. Do not take a screenshot. Stay on this page. Setup discards this seed if you leave or after 30 minutes.';
      back.hidden = !verify;
      next.textContent = verify ? 'Verify and create wallet' : 'I wrote them down';
      const words = verify ? [] : phrase.split(' ');
      for (let i = 0; i < count; i++) {
        const cell = document.createElement('div'), number = document.createElement('span');
        number.textContent = String(i + 1);
        cell.append(number);
        if (verify) {
          const input = document.createElement('input');
          input.setAttribute('aria-label', 'Seed word ' + (i + 1));
          input.autocomplete = 'off';
          input.autocapitalize = 'none';
          input.spellcheck = false;
          input.setAttribute('autocorrect', 'off');
          input.maxLength = 8;
          input.onpaste = input.ondrop = event => event.preventDefault();
          input.oninput = () => { feedback.textContent = ''; };
          input.onkeydown = event => {
            if (event.key !== ' ' && event.key !== 'Enter') return;
            event.preventDefault();
            if (input.value.trim()) (inputs[i + 1] || next).focus();
          };
          inputs.push(input);
          cell.append(input);
        } else {
          const word = document.createElement('strong');
          word.textContent = words[i];
          cell.append(word);
        }
        grid.append(cell);
      }
      if (verify) inputs[0].focus();
      else $('seed-cancel').focus();
      dialog.scrollTop = 0;
    }
    cancelSeedBackup = () => finish(null);
    const timer = setTimeout(cancelSeedBackup, 30 * 60 * 1000);
    dialog.oncancel = event => { event.preventDefault(); finish(null); };
    dialog.onclose = () => { if (!dialog.open) finish(null); };
    $('seed-cancel').onclick = cancelSeedBackup;
    back.onclick = () => render(false);
    next.onclick = () => {
      if (!checking) return render(true);
      const typed = inputs.map(input => input.value.trim().toLowerCase());
      const empty = typed.indexOf('');
      if (empty >= 0) {
        feedback.textContent = 'Enter every word before you continue.';
        inputs[empty].focus();
      } else if (typed.join(' ') !== phrase) {
        feedback.textContent = 'The words do not match. Check the spelling and order, or review the words again.';
        feedback.scrollIntoView({block:'nearest'});
      } else {
        finish(typed.join(' '));
      }
    };
    dialog.showModal();
    render(false);
  });
}
// A revision also invalidates a review if fields change and then change back.
let setupRevision = 0;
$('create-wallet').addEventListener('input', () => { setupRevision++; });
$('create-wallet').addEventListener('change', () => { setupRevision++; });
window.addEventListener('pagehide', () => { cancelSeedBackup?.(); setupRevision++; setupDiceClear(); });
document.addEventListener('visibilitychange', () => {
  if (document.hidden) { cancelSeedBackup?.(); setupRevision++; setupDiceClear(); if (!$('setup').hidden) PaperclipReview.cancel(); }
});
$('create-wallet').onsubmit = event => {
  event.preventDefault();
  if (runningControls.has($('setup-create'))) return;
  run($('setup-create'), async () => {
    if (!token || setupPending) throw new Error('Lock and unlock to check whether the previous setup completed before retrying.');
    const context = walletContext(), revision = setupRevision;
    function checkSetup() {
      if (!currentWallet(context) || setupRevision !== revision || $('setup').hidden || document.hidden)
        throw new Error('Setup changed. Review it again.');
    }
    const selected = $('setup-network').value;
    if (!['mainnet', 'regtest'].includes(selected) || !$('setup-ack').checked) throw new Error('Choose the network and confirm the backup requirement.');
    const body = {
      network: selected, ark_server: endpoint('setup-asp', ['http:', 'https:']),
      chain_source: setupChainSource(), force: false, seed_generation: setupGeneration()
    };
    if (body.chain_source !== 'platform') await verifyLocalSource($('setup-backend').value);
    checkSetup();
    const options = await api('wallet/creation-options');
    if (options?.version !== 1 || options.dice_derivation !== 'paperclip-dice-v1' ||
        !Array.isArray(options.methods) || !Array.isArray(options.words) ||
        !options.methods?.includes(body.seed_generation.method) || !options.words?.includes(body.seed_generation.words))
      throw new Error('Update your Paperclip host before creating a wallet with these entropy options.');
    checkSetup();
    const choice = body.seed_generation.method === 'dice' ? 'physical D' + body.seed_generation.sides + ' dice only' : 'secure system randomness';
    if (!await PaperclipReview.ask('Create a new wallet on XBT ' + selected + ' with ' + body.seed_generation.words + ' words from ' + choice + '? The next screen shows your private seed. Make sure no one can see it. For an existing wallet, cancel and restore its complete backup instead.')) return;
    checkSetup();
    if (body.chain_source === 'platform') await verifyLocalSource('installed');
    checkSetup();
    const {seed_generation, ...wallet} = body;
    setupDiceClear();
    let prepared;
    try { prepared = await api('wallet/prepare-seed', seed_generation); }
    catch { throw new Error('Could not prepare a seed. Check the host connection and version. No wallet was created.'); }
    finally { seed_generation.rolls?.fill(0); }
    checkSetup();
    const verification = verifySeedBackup(prepared?.words, seed_generation.words);
    prepared = null;
    const words = await verification;
    if (!words) {
      if (currentWallet(context) && !$('setup').hidden) status('Setup cancelled. Discard this backup. No wallet was created.');
      return;
    }
    checkSetup();
    await verifyLocalSource($('setup-backend').value);
    checkSetup();
    setupPending = true;
    $('setup-password').value = '';
    status('Creating your wallet\u2026');
    await api('wallet/create-verified', {wallet, words});
    if (!currentWallet(context) || setupRevision !== revision) return;
    setupPending = false;
    await connectWallet();
  }).finally(updateCreateButton);
};
$('setup-lock').onclick = () => {
  stopNodeCheck();
  cancelSeedBackup?.();
  setupRevision++; setupDiceClear();
  token = ''; $('setup-password').value = ''; $('setup').hidden = true; $('login').hidden = false;
  status('Setup locked. Unlock to check wallet state.');
};
$('lock').onclick = () => { token = ''; network = null; $('network').textContent = 'NETWORK UNVERIFIED'; $('deposit-address').textContent = ''; $('exits').textContent = '';  $('wallet').hidden = true; $('login').hidden = false; $('vtxos').textContent = ''; $('address').textContent = ''; $('destination').value = ''; status('Wallet locked.'); };
$('reload').onclick = event => run(event.target, async () => {
  const context = walletContext();
  const complete = await update();
  if (token && currentWallet(context) && !PaperclipAccounts.selectedId) PaperclipLedger.load();
  if (token && currentWallet(context)) status(complete ? 'Balances updated.' : 'Some wallet data is unavailable. Check connections and retry.');
});
$('receive').onclick = event => run(event.target, async () => { const receiveSession = token; const result = await api('wallet/addresses/next', {}); if (!token || token !== receiveSession || $('wallet').hidden) return; $('address').textContent = result.address; PaperclipReceive.show('address', result.address, 'Receive on Ark'); status('New Ark receive address.'); });
$('ark-max').onchange=()=>{$('amount').disabled=$('ark-max').checked;$('amount').required=!$('ark-max').checked;$('ark-estimate').hidden=true;};
$('send').addEventListener('submit', event => { event.preventDefault(); run(event.submitter, async () => {
  const destination = $('destination').value.trim(), maximum=$('ark-max').checked,entered=maximum?null:Number($('amount').value);
  if (!maximum&&(!Number.isSafeInteger(entered) || entered <= 0)) throw new Error('Enter a positive whole number of sats.');
  if (!network) throw new Error('Unlock and verify the wallet network first.');
  if (uncertainMutation) throw new Error('Check the previous submission in Activity before another payment.');
  const context=walletContext();
  const transferRevision = window.PaperclipTransfer?.revision ?? 0;
  const unchanged=()=>(window.PaperclipTransfer?.revision ?? 0)===transferRevision&&currentWallet(context)&&token&&network&&$('destination').value.trim()===destination&&$('ark-max').checked===maximum&&(maximum||Number($('amount').value)===entered);
  $('ark-estimate').hidden = true;
  status('Estimating the recipient amount and recovery reserve. No payment has been sent.');
  const quote = await api('fees/ark/send', maximum?{destination,send_max:true}:{destination,amount_sat:entered});
  if (!unchanged()) {
    throw new Error('Wallet or payment details changed. Review the transfer again.');
  }
  const amount=quote.recipient_amount_sat;
  const fields = ['recipient_amount_sat', 'recovery_reserve_sat', 'service_fee_sat', 'total_debit_sat', 'remaining_spendable_sat', 'input_count'];
  if (fields.some(key => !Number.isSafeInteger(quote[key]) || quote[key] < 0) || quote.input_count < 1 ||
      amount<=0 || (!maximum&&amount!==entered) || (maximum&&quote.send_max!==true) || quote.total_debit_sat !== amount + quote.recovery_reserve_sat + quote.service_fee_sat) {
    throw new Error('Invalid cost estimate. No payment was sent.');
  }
  const costs = [['Recovery reserve', satText(quote.recovery_reserve_sat)],
    ['Service fee', satText(quote.service_fee_sat)], ['Estimated remaining balance', satText(quote.remaining_spendable_sat)],
    ['Total balance reduction', satText(quote.total_debit_sat),quote.total_debit_sat]];
  $('ark-estimate-values').textContent = [['Recipient receives', satText(amount)], ...costs].map(([key,value]) => key+': '+value).join('\n');
  $('ark-estimate').hidden = false;
  if (!await PaperclipReview.payment({
    title:'Review Ark transfer', route:paymentRoute('Ark', maximum), amount:satText(amount), xbtSats:amount, costs,
    references:[['Ark address', destination]],
    notice:'Recovery allocations are not separately refundable. They are not miner fees unless recovery transactions confirm. Refresh does not refund prior allocations.'
  })) {
    status('Estimate ready. No payment was sent.'); return;
  }
  if (!unchanged()) throw new Error('Payment details changed. Review again.');
  status('Submitting once. If the connection fails, check history before trying again.');
  const result = await mutate('wallet/send', {destination, amount_sat: amount, max_total_sat: quote.total_debit_sat});
  if(!currentWallet(context))return;
  $('destination').value = ''; $('amount').value = ''; $('ark-max').checked=false;$('ark-max').onchange(); globalThis.PaperclipUSD?.drafts();
  if (result?.state === 'successful') transactionResult('success', 'Transfer completed', 'Your Ark transfer is recorded as successful.', '', {route:paymentRoute('Ark'),sats:amount,total:quote.total_debit_sat,home:true});
  else transactionResult(result?.state === 'failed' || result?.state === 'canceled' ? 'failed' : 'pending', 'Check transfer status', 'The wallet recorded your request. Open Activity for its current outcome.', String(result?.movement_id ?? ''));
  void update().catch(() => {});
}); });
for (const id of ['destination', 'amount']) $(id).addEventListener('input', () => { $('ark-estimate').hidden = true; });
$('refresh').onclick = event => run(event.target, async () => {
  if (!await PaperclipReview.ask('Refresh all eligible VTXOs? Transaction fees may apply.')) return;
  await mutate('wallet/refresh/all', {}); await update(); status('Refresh requested. Wait for confirmation and update to check completion.');
});

// Persisted on the server so closing a tab cannot erase an uncertain payment.
const journalOperations = new Set(['wallet/send','lightning/pay','onchain/send/commit',
  'onchain/replacement/commit','hardware/board/commit','boards/commit','withdrawals/commit','wallet/offboard/all','wallet/refresh/all',
  'exits/start/all','exits/progress','exits/claim/all']);
function submissionKey() {
  const profile=globalThis.PaperclipAccounts?.hotProfileId;
  return profile ? 'paperclip.submission.'+profile : 'paperclip.submission';
}
function uncertainKey() {
  const profile=globalThis.PaperclipAccounts?.hotProfileId;
  return profile ? 'paperclip.uncertain.'+profile : 'paperclip.uncertain';
}
function submissionWarning(uncertain) {
  uncertainMutation = uncertain; sessionWrite(uncertainKey(), uncertain ? '1' : null);
  $('submission-warning').hidden = !uncertain;
  if (!uncertain) showReferenceRecovery(null);
}
const referenceFields = new Map([
  ['lightning/pay', [['destination','Original signed invoice'],['amount_sat','Original recipient amount (sats)'],['max_total_sat','Original total debit (sats)']]],
  ['onchain/send/commit', [['request_id','Original transaction ID'],['total_sat','Original total debit (sats)']]],
  ['onchain/replacement/commit', [['replacement_txid','Replacement transaction ID'],['new_fee_sat','Reviewed replacement fee (sats)']]],
  ['boards/commit', [['request_id','Boarding transaction ID'],['amount_sat','Original boarding amount (sats)'],['total_sat','Original total debit (sats)']]]
]);
let referenceRecovery = null;
function showReferenceRecovery(record) {
  const details = $('submission-reference'), fields = $('submission-reference-fields');
  if (!record || !record.missing_review_reference || !referenceFields.has(record.operation) || globalThis.PaperclipAccounts?.selectedId) {
    referenceRecovery = null; fields.replaceChildren(); details.hidden = true; details.open = false;
    return;
  }
  if (referenceRecovery?.id === record.id && referenceRecovery.operation === record.operation && currentWallet(referenceRecovery.context)) return;
  referenceRecovery = {id:record.id, operation:record.operation, context:walletContext()};
  fields.replaceChildren(); details.open = false; details.hidden = false;
  $('submission-reference-help').textContent = record.operation === 'lightning/pay'
    ? 'If you originally paid a signed invoice, enter it and the amounts from that review. A matching review lets the wallet look up the payment. Offers and Lightning addresses do not identify a single payment.'
    : 'Enter the transaction ID and amounts from the original review. A matching review lets the wallet look up that transaction.';
  for (const [name, title] of referenceFields.get(record.operation)) {
    const label = document.createElement('label'), input = document.createElement('input');
    label.textContent = title; input.name = name; input.required = true; input.spellcheck = false;
    if (name.endsWith('_sat')) { input.inputMode = 'numeric'; input.pattern = '[0-9]+'; }
    label.append(input); fields.append(label);
  }
}
$('submission-reference-form').onsubmit = event => {
  event.preventDefault();
  run(event.submitter, async () => {
    const recovery = referenceRecovery;
    if (!token || !recovery || !currentWallet(recovery.context)) throw new Error('Reopen the original wallet to check this payment.');
    const body = {};
    for (const [name] of referenceFields.get(recovery.operation)) {
      const value = event.target.elements.namedItem(name).value.trim();
      if (name.endsWith('_sat')) {
        if (!/^\d+$/.test(value) || !Number.isSafeInteger(Number(value))) throw new Error('Enter the whole satoshi amounts from your original review.');
        body[name] = Number(value);
      } else { body[name] = value; }
    }
    if (recovery.operation === 'lightning/pay') body.comment = null;
    const record = await api('submissions/reference', {id:recovery.id, operation:recovery.operation, body});
    if (!token || !currentWallet(recovery.context)) return;
    if (record?.id !== recovery.id || record.operation !== recovery.operation || !(record.payment_hash || record.txid)) throw new Error('Could not verify the original review. Check the saved status.');
    showReferenceRecovery(null);
    await syncSubmissions(true);
  });
};
async function acknowledgeSubmission(id) {
  const record = await api('submissions/ack', {id});
  if (record?.id !== id || record.acknowledged !== true) throw new Error('Could not confirm receipt of this result. Check saved status.');
}
async function syncSubmissions(check = false) {
  const context = walletContext();
  // Fail closed while loading, including the first visit from a new browser.
  submissionWarning(true);
  const history = await api('submissions');
  if (!currentWallet(context) || !token) return;
  if (history?.version !== 1 || !Array.isArray(history.pending) || !Array.isArray(history.recent)) throw new Error('Saved payment status is unavailable. Try checking again before sending.');
  const localId = sessionRead(submissionKey());
  if (!localId && history.pending.length) sessionWrite(submissionKey(), history.pending[0].id);
  const ids = new Set(history.pending.map(record => record.id));
  if (localId) ids.add(localId);
  let unresolved = false, recovered = null, missingReference = null;
  for (const id of ids) {
    if (!/^[a-f0-9]{64}$/.test(id)) throw new Error('Saved payment reference is invalid.');
    const record = check || id === localId ? await api('submissions/check', {id}) : history.pending.find(row => row.id === id);
    if (!currentWallet(context) || !token) return;
    if (record?.id !== id || !['received','recorded','rejected','unconfirmed'].includes(record.state)) throw new Error('Could not verify the saved payment result.');
    unresolved ||= record.state === 'unconfirmed';
    if (record.state === 'unconfirmed' && record.missing_review_reference === true) missingReference ??= record;
    if (record.state !== 'unconfirmed' && (!recovered || recovered.state === 'rejected')) recovered = record;
  }
  if (recovered && !(unresolved && recovered.state === 'rejected')) {
    const detail = recovered.result?.state;
    const title = recovered.state === 'rejected' ? 'Request was not submitted' : detail === 'successful' ? 'Transfer completed' : 'Submission found';
    transactionResult(detail === 'successful' ? 'success' : recovered.state === 'rejected' ? 'failed' : 'pending', title,
      recovered.state === 'rejected' ? 'Review again when ready.' : 'The original wallet record was recovered. Check Activity or payment status for settlement.',
      recovered.payment_hash || recovered.result?.txid || recovered.txid || String(recovered.result?.movement_id ?? ''),
      {txid:['submitted','pending','recorded'].includes(detail) && !recovered.payment_hash && chainOperations.has(recovered.operation) ? recovered.result?.txid : null});
    if (recovered.state !== 'rejected') await acknowledgeSubmission(recovered.id);
    if (!currentWallet(context) || !token) return;
  }
  submissionWarning(unresolved);
  showReferenceRecovery(missingReference);
  if (!unresolved) sessionWrite(submissionKey(), null);
  if (check) status(unresolved ? 'Still awaiting a confirmed result. Check again later; no payment was resent.' : 'Saved results checked. No payment was resent.');
}

const chainOperations = new Set(['onchain/send/commit','onchain/replacement/commit','hardware/board/commit','boards/commit','withdrawals/commit','exits/claim/all']);
const dedicatedReceipts = new Set([...chainOperations,'wallet/send','lightning/pay']);

// A retry uses the original receipt for observation; it never repeats a send.
async function mutate(path, body) {
  if (!token || !network) throw new Error('Unlock and verify the wallet network first.');
  if (uncertainMutation) throw new Error('A prior submission needs checking. Check its saved status before another payment.');
  if (journalOperations.has(path) && !submissionJournal) throw new Error('Update the wallet server before sending. This version requires saved submission recovery.');
  const journal = submissionJournal && journalOperations.has(path);
  const context = walletContext();
  let id;
  if (journal) {
    id = Array.from(crypto.getRandomValues(new Uint8Array(32)), byte => byte.toString(16).padStart(2,'0')).join('');
    sessionWrite(submissionKey(), id);
  }
  submissionWarning(true);
  // The reload guard is already persisted, but there is no failure to recover yet.
  $('submission-warning').hidden = true;
  let result;
  try {
    result = await api(journal ? 'submissions' : path, journal ? {id, operation:path, body} : body);
    if (!currentWallet(context) || !token) throw new Error('Wallet changed while submitting. Check saved status after signing in again.');
    if (journal) {
      if (result?.id !== id || result.operation !== path || !['received','rejected'].includes(result.state)) throw new Error('The wallet has not confirmed this submission. Check saved status.');
      if (result.state === 'received') {
        if (!dedicatedReceipts.has(path)) transactionResult('pending', 'Submission recorded', 'Check Activity or payment status for the final outcome.', result.txid || result.payment_hash || String(result.result?.movement_id ?? ''));
        await acknowledgeSubmission(id);
      }
      if (!currentWallet(context) || !token) throw new Error('Wallet changed while receiving the result. Check saved status after signing in again.');
      submissionWarning(false); sessionWrite(submissionKey(), null);
      if (result.state === 'rejected') throw Object.assign(new Error(result.result?.message || 'No payment was submitted. Review again.'), {notSubmitted:true});
      result = result.result;
    }
  } catch (error) {
    if (currentWallet(context) && token) {
      $('submission-warning').hidden = !uncertainMutation;
      transactionResult(error.notSubmitted ? 'failed' : 'unknown', error.notSubmitted ? 'Request was not submitted' : 'Result not confirmed',
        error.notSubmitted ? error.message : 'Check saved status before trying again. The original request will not be sent again.');
    }
    throw error;
  }
  submissionWarning(false);
  return result;
}

function transactionResult(kind, title, detail, reference = '', options) {
  if (!token || $('wallet').hidden) return;
  $('transaction-result').dataset.kind = kind;
  $('transaction-result-title').textContent = title;
  $('transaction-result-detail').textContent = detail;
  $('transaction-result-reference').textContent = reference;
  $('transaction-result-reference').hidden = !reference;
  globalThis.PaperclipReceipt?.render(kind,reference,options);
  if (!$('transaction-result').open) $('transaction-result').showModal();
  $('transaction-result-done').focus({preventScroll:true});
  $('transaction-result').scrollTop = 0;
}
$('transaction-result-done').onclick = () => {
  const home = $('transaction-result').dataset.home === 'true';
  $('transaction-result').close();
  if (home) PaperclipNavigation.show('overview');
};
$('transaction-result-activity').onclick = () => {
  $('transaction-result').close(); PaperclipNavigation.show('activity');
  $(globalThis.PaperclipAccounts?.selectedId ? 'cold-history-refresh' : 'history-load').click();
};

function satText(value) { return value.toLocaleString() + ' sats'; }
function paymentRoute(source, maximum = false) {
  return source + ' \u00b7 ' + (network === 'bitcoin' ? 'XBT mainnet' : 'XBT regtest') + (maximum ? ' \u00b7 Send Max' : '');
}
function sats(id, optional = false) {
  const value = $(id).value.trim();
  if (optional && value === '') return null;
  if (!/^\d+$/.test(value) || !Number.isSafeInteger(Number(value)) || Number(value) <= 0) {
    throw new Error('Enter a positive whole number of sats.');
  }
  return Number(value);
}
$('chain-max').onchange = () => { $('chain-amount').disabled=$('chain-max').checked; $('chain-amount').required=!$('chain-max').checked; };
$('chain-send').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  const destination = $('chain-destination').value.trim(), maximum=$('chain-max').checked, entered=maximum?null:sats('chain-amount');
  if (!destination) throw new Error('Enter an XBT address.');
  const context = walletContext();
  const selection = PaperclipLedger.coinReview();
  const unchanged=()=>selection.unchanged()&&currentWallet(context)&&token&&$('chain-destination').value.trim()===destination&&$('chain-max').checked===maximum&&(maximum||sats('chain-amount')===entered);
  const quote = await api('onchain/send/prepare', {destination,...selection.fields,...(maximum?{send_max:true}:{amount_sat:entered})});
  if (!unchanged()) throw new Error('Payment changed. Review again.');
  const amount=quote.amount_sat;
  if (quote.destination !== destination || !Number.isSafeInteger(amount) || amount<=0 || (!maximum&&amount!==entered) || (maximum&&quote.send_max!==true) || !/^[0-9a-f]{64}$/.test(quote.request_id) ||
      !Number.isSafeInteger(quote.fee_sat) || quote.fee_sat < 0 || !Number.isSafeInteger(quote.total_sat) || quote.total_sat !== amount + quote.fee_sat) throw new Error('Could not verify the complete payment cost. No payment was sent.');
  if (!await PaperclipReview.payment({
    title:'Review on-chain payment', route:paymentRoute('On-chain', maximum), amount:satText(amount), xbtSats:amount,
    costs:[...selection.costs(quote,maximum), ['Network fee', satText(quote.fee_sat)], ['Total debit', satText(quote.total_sat),quote.total_sat]],
    references:[['Recipient address', destination]], notice:'Check the entire address before confirming.'
  })) return;
  if (!unchanged()) throw new Error('Payment changed. Review again.');
  $('chain-send').inert = true;
  $('chain-sending').hidden = false;
  let result;
  try {
    result = await mutate('onchain/send/commit', {request_id:quote.request_id,total_sat:quote.total_sat});
  } finally {
    if (currentWallet(context)) {
      $('chain-send').inert = false;
      $('chain-sending').hidden = true;
    }
  }
  if (!currentWallet(context)) return;
  const matches = typeof result?.txid === 'string' && result.txid === quote.request_id;
  PaperclipLedger.clearCoins();
  $('chain-result').textContent = matches ? result.txid : '';
  $('chain-destination').value = ''; $('chain-amount').value = ''; globalThis.PaperclipUSD?.drafts();
  $('chain-max').checked=false;$('chain-max').onchange();
  const submitted = matches && result.state === 'submitted';
  transactionResult(submitted ? 'sent' : 'unknown', submitted ? 'Transaction submitted' : 'Broadcast not confirmed',
    submitted ? 'Waiting for the first confirmation. You can track this payment in Activity.' :
      'Check your wallet activity before trying again. Do not send a second payment.',
    matches ? result.txid : '', {route:paymentRoute('On-chain'),sats:amount,fee:quote.fee_sat,total:quote.total_sat,
      recipient:destination,txid:submitted ? result.txid : null,home:submitted});
  status(submitted ? 'Transaction submitted. Waiting for confirmation.' : 'Check broadcast status before sending again.');
  if (submitted) void update();
}); };
$('ln-pay').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  if (!lightningEnabled) throw new Error('Lightning is not enabled in this wallet recovery profile.');
  const destination = $('ln-destination').value.trim(), amount = sats('ln-amount', true);
  const paymentSession = token, context = walletContext(), navigation = window.PaperclipNavigation?.revision;
  const unchanged = () => currentWallet(context) && navigation === window.PaperclipNavigation?.revision;
  if (!destination) throw new Error('Enter an XBT Lightning request.');
  if (!lightningDebitLimit) throw new Error('Update the wallet server before sending Lightning payments. It must support the approved payment limit.');
  const quote = await api('fees/lightning/review', {destination, amount_sat: amount});
  if (![quote.gross_amount_sat, quote.fee_sat, quote.net_amount_sat].every(Number.isSafeInteger) || quote.net_amount_sat <= 0 || (amount !== null && quote.net_amount_sat !== amount) || quote.fee_sat < 0 || quote.gross_amount_sat !== quote.net_amount_sat + quote.fee_sat) throw new Error('Invalid Lightning estimate. No payment was sent.');
  if (!unchanged() || !token || token !== paymentSession || $('wallet').hidden || destination !== $('ln-destination').value.trim() || amount !== sats('ln-amount', true)) throw new Error('Payment details changed. Review them again. No payment was sent.');
  if (!await PaperclipReview.payment({
    title:'Review Lightning payment', route:paymentRoute('Ark Lightning'), amount:satText(quote.net_amount_sat), xbtSats:quote.net_amount_sat,
    costs:[['Service fees and recovery reserves', satText(quote.fee_sat)], ['Maximum total', satText(quote.gross_amount_sat),quote.gross_amount_sat]],
    references:[['Payment request', destination]],
    notice:'If the cost increases, you will need to review it again. Failed payments may also consume refund reserves.'
  })) return;
  if (!unchanged() || !token || token !== paymentSession || destination !== $('ln-destination').value.trim() || amount !== sats('ln-amount', true)) throw new Error('Payment details changed. Review again.');
  const result = await mutate('lightning/pay', {destination, amount_sat: quote.net_amount_sat, max_total_sat: quote.gross_amount_sat, comment: null});
  if (!unchanged() || !token || token !== paymentSession || $('wallet').hidden) return;
  $('ln-result').textContent = JSON.stringify(result, null, 2);
  paymentSummary('Submitted', 'Payment submitted once. Check Sent status before trying again.');
  transactionResult('pending', 'Payment submitted', 'Check Sent status to confirm whether the Lightning payment succeeded. Do not send it again.', result.payment_hash,{route:paymentRoute('Ark Lightning'),sats:quote.net_amount_sat,label:'Payment hash'});
  if (result.payment_hash) { $('ln-identifier').value = result.payment_hash; $('ln-direction').value = 'sends'; }
  $('ln-destination').value = ''; $('ln-amount').value = ''; globalThis.PaperclipUSD?.drafts();
  status('Payment submitted. Check its status before making another payment.');
}); };
let receiveDraftVersion = 0;
function clearLightningInvoice() {
  const displayed = !!$('ln-invoice').textContent;
  $('ln-invoice').textContent = ''; $('ln-copy').hidden = true;
  PaperclipReceive.clear('ln-invoice');
  if ($('payment-summary').dataset.source === 'receive-invoice') {
    $('payment-summary').replaceChildren(); $('payment-summary').hidden = true;
    $('payment-summary').dataset.source = '';
  }
  return displayed;
}
for (const id of ['ln-receive-amount', 'ln-description']) $(id).addEventListener('input', () => {
  receiveDraftVersion++;
  if (clearLightningInvoice()) status('Receive details changed. Create a new invoice for these details.');
});
$('ln-receive').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  if (!lightningEnabled) throw new Error('Lightning is not enabled in this wallet recovery profile.');
  const context = walletContext(), version = receiveDraftVersion;
  const amount = sats('ln-receive-amount'), enteredAmount = $('ln-receive-amount').value;
  const description = $('ln-description').value.trim();
  clearLightningInvoice();
  const result = await mutate('lightning/receives/invoice', {
    amount_sat: amount, description: description || null, token: null
  });
  if (!token || !currentWallet(context) || $('wallet').hidden) return;
  // Preserve the issued invoice for read-only status checks, even when the
  // draft changed. Never automatically request a replacement or share stale QR.
  $('ln-identifier').value = result.invoice; $('ln-direction').value = 'receives';
  if (version !== receiveDraftVersion || enteredAmount !== $('ln-receive-amount').value || description !== $('ln-description').value.trim()) {
    throw new Error('Receive details changed. Create a new invoice for these details. The earlier invoice remains available in payment lookup.');
  }
  $('ln-invoice').textContent = result.invoice; $('ln-copy').hidden = true;
  PaperclipReceive.show('ln-invoice', result.invoice, 'Receive ' + amount.toLocaleString() + ' sats into Ark');
  paymentSummary('Awaiting payment', 'Share this invoice. Keep the wallet online until settlement completes.', 'receive-invoice');
  status('Invoice created. A payment is not settled until the wallet reports completion.');
}); };
$('ln-check').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  const identifier = $('ln-identifier').value.trim(), direction = $('ln-direction').value;
  if (!identifier || !['sends', 'receives'].includes(direction)) throw new Error('Choose a payment and direction.');
  const checkedSession = token;
  const result = await api('lightning/' + direction + '/' + encodeURIComponent(identifier));
  if (!token || token !== checkedSession || $('wallet').hidden || identifier !== $('ln-identifier').value.trim() || direction !== $('ln-direction').value) return;
  $('ln-result').textContent = JSON.stringify(result, null, 2);
  const state = typeof result.state === 'string' ? result.state : 'See details';
  const descriptions = {paid: 'Payment completed.', settled: 'Payment received.', 'start': 'Preparing payment.', 'htlc-received': 'Preparing the Lightning payment.', 'payment-initiated': 'Payment is in progress. Do not send it again.', 'revocable-htlcs': 'Payment did not complete. Recovering the reserved funds.', 'revocation-stuck': 'Payment recovery needs attention. Check recovery status before retrying.', 'awaiting-reimbursement': 'Waiting for the payment refund.', 'awaiting-payment': 'Waiting for someone to pay this invoice.', 'htlcs-ready': 'Receiving payment.', 'preimage-revealed': 'Finishing payment settlement.', delivering: 'Delivering the received funds.', pending: 'Payment is still in progress. Do not send it again.', succeeded: 'Your wallet reports this payment completed.', completed: 'Your wallet reports this payment completed.', failed: 'Payment failed. Check any refund or recovery status before retrying.', expired: 'The invoice expired. Check activity for a payment or refund before creating another.', unknown: 'The payment outcome is not confirmed. Check activity and the recipient before retrying.'};
  paymentSummary(state, descriptions[state] || 'Status from your wallet. Check the technical details before retrying; an unfamiliar status does not mean payment failed.');
  if (['paid', 'settled', 'succeeded', 'completed'].includes(state)) transactionResult('success', 'Transaction succeeded', 'Your wallet confirms this Lightning payment completed.', result.payment_hash || '', {route:paymentRoute('Ark Lightning'),label:'Payment hash'});
  else if (state === 'failed') transactionResult('failed', 'Transaction failed', 'Your wallet reports a failed payment. Check refund or recovery status before trying again.', result.payment_hash || '');
  else transactionResult(state === 'unknown' ? 'unknown' : 'pending', state === 'unknown' ? 'Result not confirmed' : 'Payment not complete', descriptions[state] || 'Check payment status again before trying another payment.');
  status('Payment status updated.');
}); };
$('history-load').onclick = event => run(event.target, async () => {
  if (globalThis.PaperclipAccounts?.selectedId) return globalThis.PaperclipAccounts.refresh();
  const context = walletContext();
  $('activity-summary').textContent = 'Updating activity\u2026';
  const results = await Promise.allSettled([
    api('history'), api('onchain/transactions'), api('lightning/receives')
  ]);
  if (!token || !currentWallet(context) || $('wallet').hidden) return;
  const [ark, onchain, receives] = results.map(result => result.status === 'fulfilled' ? result.value : null);
  $('history').textContent = JSON.stringify({ark, onchain, lightning_receives: receives}, null, 2);
  const complete = renderActivity(ark, onchain);
  if (document.querySelector?.('[data-screen="activity"]')?.hidden !== true) status(!complete || results.some(result => result.status === 'rejected') ? 'Some activity is unavailable. This does not mean a payment failed.' : '');
});
const lockSession = $('lock').onclick;
$('lock').onclick = () => {
  lockSession();
  $('transaction-result').close();
  $('chain-sending').hidden = true; $('chain-send').inert = false;
  globalThis.PaperclipReceipt?.clear();
  $('transaction-result-reference').textContent = ''; $('transaction-result-detail').textContent = '';
  $('wallet-readiness').hidden = true;
  $('ark-estimate').hidden = true; $('ark-estimate-values').textContent = '';
  lightningEnabled = false; $('ln-controls').disabled = true;
  for (const id of ['ln-offer-output', 'ln-invoice', 'ln-result', 'chain-result', 'history', 'ark-balance', 'chain-balance']) $(id).textContent = '';
  for (const id of ['offer-description', 'offer-amount', 'ln-destination', 'ln-amount', 'ln-receive-amount', 'ln-description', 'ln-identifier', 'chain-destination', 'chain-amount']) $(id).value = '';
  $('chain-max').checked=false;$('chain-max').onchange();
  $('ark-max').checked=false;$('ark-max').onchange(); globalThis.PaperclipUSD?.drafts();
};
$('deposit').onclick = event => run(event.target, async () => {
  const receiveSession = token;
  const result = await api('onchain/addresses/next', {});
  if (!token || token !== receiveSession || $('wallet').hidden) return;
  $('deposit-address').textContent = result.address;
  PaperclipReceive.show('deposit-address', result.address, 'Receive on-chain XBT');
  status('Deposit address for ' + (network === 'bitcoin' ? 'XBT mainnet' : 'regtest') + '.');
});
$('board').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  const amount = sats('board-amount');
  if (amount < 20000) throw new Error('Enter at least 20,000 whole sats.');
  const context = walletContext();
  const quote = await api('boards/prepare', {amount_sat: amount});
  const unchanged = () => currentWallet(context) && token && sats('board-amount') === amount;
  if (!unchanged()) throw new Error('Wallet or boarding amount changed. Review again.');
  const fields = ['board_amount_sat', 'total_sat', 'net_sat', 'reserve_sat', 'network_fee_sat', 'boarding_fee_sat', 'recovery_anchor_sat', 'recovery_miner_fee_sat'];
  if (!quote || fields.some(key => !Number.isSafeInteger(quote[key]) || quote[key] < 0) ||
      !/^[0-9a-f]{64}$/.test(quote.request_id) || quote.board_amount_sat !== amount || quote.net_sat <= 0 ||
      quote.total_sat !== amount + quote.network_fee_sat || quote.net_sat + quote.reserve_sat !== amount ||
      quote.reserve_sat !== quote.recovery_anchor_sat + quote.recovery_miner_fee_sat || quote.recovery_anchor_sat < quote.boarding_fee_sat) {
    throw new Error('Could not verify the complete boarding cost. Nothing was submitted.');
  }
  if (!await PaperclipReview.payment({
    title:'Review move to Ark', route:paymentRoute('On-chain \u2192 Ark'), amount:satText(quote.net_sat), xbtSats:quote.net_sat,
    label:'Available in Ark after confirmation',
    costs:[['Recovery reserve',satText(quote.reserve_sat)], ['Boarding fee included in reserve',satText(quote.boarding_fee_sat)],
      ['Network fee',satText(quote.network_fee_sat)], ['Total debit',satText(quote.total_sat),quote.total_sat]],
    notice:'Keep a complete backup. Boarding needs confirmations before the Ark funds become spendable.'
  })) return;
  if (!unchanged()) throw new Error('Wallet or boarding amount changed. Review again.');
  const result = await mutate('boards/commit', {request_id: quote.request_id, amount_sat: amount, total_sat: quote.total_sat});
  if (!currentWallet(context)) return;
  transactionResult('pending', 'Boarding submitted', 'Waiting for funding confirmations. Do not submit another board for this transfer.', result.txid || '',
    {route:'On-chain \u2192 Ark',sats:amount,fee:quote.network_fee_sat,total:quote.total_sat,txid:result.state==='pending' ? result.txid : null});
  await update(); status('Boarding submitted. Wait for confirmations; do not submit again.');
}); };
$('withdraw').onclick = event => run(event.target, async () => {
  const context = walletContext();
  const quote = await api('withdrawals/prepare', {});
  const unchanged = () => currentWallet(context) && token && !$('wallet').hidden;
  if (!unchanged()) return;
  if (!quote || !/^[0-9a-f]{64}$/.test(quote.request_id) || typeof quote.destination !== 'string' ||
      !quote.destination || quote.destination.length > 128 ||
      ['net_sat','fee_sat','total_sat','input_count'].some(key => !Number.isSafeInteger(quote[key]) || quote[key] < 0) ||
      quote.net_sat <= 0 || quote.input_count <= 0 || quote.net_sat + quote.fee_sat !== quote.total_sat) {
    throw new Error('Could not verify the withdrawal amount and fees. Nothing was submitted.');
  }
  if (!await PaperclipReview.withdrawal(quote)) return;
  if (!unchanged()) throw new Error('Wallet changed. Review the withdrawal again.');
  const result = await mutate('withdrawals/commit', {request_id:quote.request_id, net_sat:quote.net_sat, total_sat:quote.total_sat});
  if (!unchanged()) return;
  transactionResult('pending', 'Withdrawal submitted', 'Waiting for on-chain confirmation. Check Activity before trying again.', result.txid || '',
    {route:'Ark \u2192 On-chain',sats:quote.net_sat,total:quote.total_sat,txid:result.state==='submitted' ? result.txid : null});
  await update(); status('Withdrawal submitted. Waiting for on-chain confirmation.');
});
$('exit-start').onclick = event => run(event.target, async () => {
  if (!await PaperclipReview.ask('Start emergency recovery of all Ark funds? This requires on-chain fees and a timelock. Continue only after backing up your complete wallet.')) return;
  await mutate('exits/start/all', {}); await update(); status('Exit started. Progress recovery until funds are claimable.');
});
$('exit-progress').onclick = event => run(event.target, async () => {
  await mutate('exits/progress', {wait: false}); await update(); status('Recovery progress updated.');
});
$('exit-claim').onclick = event => run(event.target, async () => {
  if (!await PaperclipReview.ask('Claim all matured exits to your on-chain wallet? Miner fees apply.')) return;
  const address = await api('onchain/addresses/next', {});
  const context=walletContext();
  const result = await mutate('exits/claim/all', {destination: address.address});
  if (!currentWallet(context)) return;
  transactionResult('pending','Claim submitted','Waiting for on-chain confirmation.',result?.txid || '',{route:'Ark recovery',txid:result?.txid});
  await update(); status('Claim submitted. Wait for confirmation.');
});

function paymentSummary(title, detail, source = '') {
  const box = $('payment-summary'); box.hidden = false;
  box.dataset.source = source;
  box.textContent = title.replaceAll('_', ' ') + ' \u2014 ' + detail;
}
$('ln-copy').onclick = event => run(event.target, async () => {
  await navigator.clipboard.writeText($('ln-invoice').textContent); status('Invoice copied.');
});
function renderActivity(records, onchain = []) { return PaperclipActivity.set(records, onchain); }
PaperclipActivity.init();
const reviewLock = $('lock').onclick;
$('lock').onclick = () => { reviewLock(); PaperclipReceive.clear(); PaperclipActivity.reset(); $('activity-list').replaceChildren(); $('activity-summary').textContent = ''; $('payment-summary').textContent = ''; $('payment-summary').hidden = true; $('ln-copy').hidden = true; };

// A session belongs to one browser tab. Never save keys or RPC credentials here.
function sessionRead(key) { try { return sessionStorage.getItem(key); } catch { return null; } }
function sessionWrite(key, value) { try { if (value === null) sessionStorage.removeItem(key); else sessionStorage.setItem(key, value); } catch {} }
function passwordToggle(buttonId, inputId) {
  $(buttonId).onclick = () => { const shown = $(inputId).type === 'password'; $(inputId).type = shown ? 'text' : 'password'; $(buttonId).setAttribute('aria-pressed', String(shown)); $(buttonId).textContent = buttonId === 'show-token' ? (shown ? 'Hide' : 'Show') : (shown ? 'Hide password' : 'Show password'); };
}
passwordToggle('show-token', 'token'); passwordToggle('show-rpc-password', 'setup-password');
$('remember-session').onchange = () => { if (!$('remember-session').checked) sessionWrite('paperclip.session', null); };
const sessionLock = $('lock').onclick;
$('lock').onclick = () => { sessionWrite('paperclip.session', null); sessionLock(); showReferenceRecovery(null); $('submission-warning').hidden=true; $('token').type = 'password'; $('show-token').textContent = 'Show'; $('show-token').setAttribute('aria-pressed', 'false'); };
const sessionSetupLock = $('setup-lock').onclick;
$('setup-lock').onclick = () => { sessionWrite('paperclip.session', null); sessionSetupLock(); };
$('submission-reviewed').onclick = event => run(event.target, async () => {
  if (submissionJournal) { await syncSubmissions(true); return; }
  if (!await PaperclipReview.ask('Have you checked Activity and the payment status? Continue only after resolving the previous submission. A pending payment must not be sent again.')) return;
  uncertainMutation = false; sessionWrite(uncertainKey(), null); $('submission-warning').hidden = true;
  status('Previous result acknowledged. No payment has been resubmitted.');
});
let refreshing = false;
setInterval(async () => {
  if (!token || !network || $('wallet').hidden || document.hidden || refreshing || Date.now() < nextAutomaticUpdate) return;
  refreshing = true;
  try { await update(); }
  catch { $('refresh-state').textContent = 'Update unavailable \u00b7 retry with Update'; }
  finally { refreshing = false; }
}, 30000);
window.addEventListener('DOMContentLoaded', async () => {
  if (globalThis.PaperclipDesktopHandoff?.pending) {
    sessionWrite('paperclip.session', null);
    $('remember-session').checked = false;
    const controls = Array.from($('unlock').elements);
    controls.forEach(control => { control.disabled = true; });
    status('Opening your desktop wallet\u2026');
    try { await unlockWallet(await PaperclipDesktopHandoff.redeem()); }
    catch {
      token = ''; network = null;
      status('Desktop sign-in expired or was interrupted. Open the wallet again from the desktop app.');
    } finally { controls.forEach(control => { control.disabled = false; }); }
    return;
  }
  const saved = sessionRead('paperclip.session'); if (!saved) return;
  token = saved; $('remember-session').checked = true;
  status('Restoring this tab\u2019s wallet session\u2026');
  try { await unlockWallet(saved); }
  catch (error) { token = ''; network = null; sessionWrite('paperclip.session', null); status(error.message || 'Unlock again to reconnect. Your wallet data is unchanged.'); }
}, {once:true});

let vtxoSnapshot = {balance: {}, rows: [], tip: null};
let vtxoRenderKey = '';
function vtxoNode(tag, text, className) {
  const node = document.createElement(tag); node.textContent = text;
  if (className) node.className = className;
  return node;
}
function renderPendingBoards(boards) {
  const list = $('pending-boards'); list.replaceChildren();
  if (!Array.isArray(boards) || boards.some(board => !Number.isSafeInteger(board.amount_sat) || board.amount_sat < 0 || !/^[0-9a-f]{64}$/.test(board.funding_tx?.txid))) {
    list.append(vtxoNode('p', 'Pending transfers are unavailable. Check the saved submission and funding transaction before trying again.', 'hint')); return;
  }
  if (!boards.length) {
    list.append(vtxoNode('p', 'No pending boarding records. This does not establish the outcome of an uncertain submission; check its saved status and Activity.', 'hint')); return;
  }
  for (const board of boards) {
    const card = vtxoNode('article', '', 'vtxo-card');
    card.append(vtxoNode('strong', board.amount_sat.toLocaleString() + ' sats'),
      vtxoNode('p', 'Awaiting confirmation or Ark registration', 'hint'));
    const details = vtxoNode('details', '');
    details.append(vtxoNode('summary', 'Funding transaction'), vtxoNode('code', board.funding_tx.txid));
    card.append(details); list.append(card);
  }
}
function renderVtxos() {
  const {balance, rows, tip} = vtxoSnapshot;
  const nextKey = JSON.stringify([vtxoSnapshot, $('vtxo-filter').value]);
  if (nextKey === vtxoRenderKey) return;
  vtxoRenderKey = nextKey;
  const openIds = new Set(Array.from($('vtxo-list').querySelectorAll?.('details[open]') || [], d => d.dataset.vtxoId));
  const summary = $('vtxo-summary'); summary.replaceChildren();
  const count = rows.length;
  const locked = rows.filter(r => r.state?.type === 'locked').reduce((sum,r) => sum + (Number.isSafeInteger(r.amount_sat) ? r.amount_sat : 0),0);
  for (const [label,value] of [['Spendable',balance.spendable_sat],['Needs refresh',balance.needs_refresh_sat],['Locked',locked]]) {
    const card = vtxoNode('article','');
    card.append(vtxoNode('span',label),vtxoNode('strong',Number.isSafeInteger(value) && value >= 0 ? value.toLocaleString()+' sats' : 'Unavailable')); summary.append(card);
  }
  $('vtxo-tip').textContent = tip === null ? 'Chain height unavailable. Expiry blocks are shown without a countdown.' : 'Chain height '+tip.toLocaleString()+' \u00b7 '+count+' current VTXOs. Expiry is measured in blocks, not a guaranteed time.';
  const list = $('vtxo-list'); list.replaceChildren();
  const filter = $('vtxo-filter').value || 'all';
  const shown = rows.filter(r => filter === 'all' || r.state?.type === filter).sort((a,b) => (a.expiry_height ?? Infinity)-(b.expiry_height ?? Infinity));
  if (!shown.length) { list.append(vtxoNode('p',count ? 'No VTXOs match this filter.' : 'No current VTXOs. Board funds or receive an Ark payment to get started.','empty-state')); return; }
  for (const row of shown) {
    const remaining = tip !== null && Number.isSafeInteger(row.expiry_height) ? row.expiry_height-tip : null;
    const card = vtxoNode('article','','vtxo-card'+(remaining !== null && remaining <=144 ? ' attention' : ''));
    const top = vtxoNode('div','','vtxo-card-top');
    top.append(vtxoNode('strong',Number.isSafeInteger(row.amount_sat) ? row.amount_sat.toLocaleString()+' sats' : 'Amount unavailable'),vtxoNode('span',row.state?.type || 'Unknown','state-pill'));
    const expiry = remaining === null ? 'Countdown unavailable' : remaining <=0 ? 'Expiry reached: review recovery immediately' : remaining.toLocaleString()+' blocks until expiry';
    card.append(top,vtxoNode('p',expiry,'expiry-label'),vtxoNode('p','Expires at block '+(Number.isSafeInteger(row.expiry_height)?row.expiry_height.toLocaleString():'unknown'),'hint'));
    if (remaining !== null && remaining >0 && remaining <=144) card.append(vtxoNode('p','Expiry is approaching. Check refresh and recovery status.','hint'));
    const details = vtxoNode('details',''); details.dataset.vtxoId = String(row.id); details.open = openIds.has(String(row.id)); details.append(vtxoNode('summary','VTXO details'),vtxoNode('pre',JSON.stringify({id:row.id,policy:row.policy_type,exit_delay_blocks:row.exit_delta,exit_depth:row.exit_depth,chain_anchor:row.chain_anchor,state:row.state},null,2)));
    card.append(details);list.append(card);
  }
}
$('vtxo-filter').onchange = renderVtxos;
$('vtxo-update').onclick = event => run(event.target,async()=>{await update();status('VTXOs updated.');});
const vtxoLock = $('lock').onclick;
$('lock').onclick = () => { vtxoLock();vtxoRenderKey='';vtxoSnapshot={balance:{},rows:[],tip:null};$('vtxo-list').replaceChildren();$('vtxo-summary').replaceChildren();$('vtxo-tip').textContent='';$('pending-boards').replaceChildren(); };

function showOffer(offer) {
  $('offer-state').textContent = offer?.active ? 'Enabled while wallet service is online' : 'Disabled';
  $('offer-disable').hidden = !offer?.active;
  $('ln-offer-output').textContent = offer?.offer || 'No reusable offer yet.';
  if (offer?.active) PaperclipReceive.show('ln-offer-output', offer.offer, 'Reusable XBT Lightning offer');
}

let messageProof = null;
function clearMessageProof() {
  messageProof = null; $('message-proof').hidden = true;
  $('message-signature').textContent = ''; $('message-verification').textContent = '';
}
function messageInput() {
  return {address: $('message-address').value.trim(), message: $('message-text').value};
}
$('message-address').oninput = clearMessageProof;
$('message-text').oninput = clearMessageProof;
$('message-verify-signature').oninput = () => { $('message-verification').textContent = ''; };
$('onchain-message').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  clearMessageProof();
  const input = messageInput(), session = token;
  if (!await PaperclipReview.ask('Sign this exact message for ' + input.address + '?\n\n' + input.message + '\n\nThis proves address ownership. No funds will move.')) return;
  const proof = await api('onchain/message/sign', input);
  if (!token || token !== session || JSON.stringify(input) !== JSON.stringify(messageInput())) return;
  if (proof.scheme !== 'bip322-simple' || proof.message !== input.message || proof.address?.toLowerCase() !== input.address.toLowerCase() || typeof proof.signature !== 'string' || !proof.signature.startsWith('smp')) throw new Error('Unexpected message proof response.');
  messageProof = proof;
  $('message-signature').textContent = proof.signature; $('message-proof').hidden = false;
  status('Message signed. Share the exact message, address, and signature with the verifier.');
}); };
$('message-copy').onclick = event => run(event.target, async () => {
  if (!messageProof || !token) throw new Error('Sign a message first.');
  await PaperclipReceive.copy(messageProof.signature);
  status('Signature copied.');
});
$('message-verify').onclick = event => run(event.target, async () => {
  const input = {...messageInput(), signature: $('message-verify-signature').value.trim()}, session = token;
  $('message-verification').textContent = '';
  const result = await api('onchain/message/verify', input);
  if (!token || token !== session || input.address !== messageInput().address || input.message !== messageInput().message || input.signature !== $('message-verify-signature').value.trim()) return;
  $('message-verification').textContent = result.valid ? 'Valid: this signature proves control of the address for the exact message.' : 'Invalid: the address, message, and signature do not match.';
});
const messageLock = $('lock').onclick;
$('lock').onclick = () => {
  messageLock(); clearMessageProof();
  $('message-address').value = ''; $('message-text').value = ''; $('message-verify-signature').value = '';
};
$('ln-offer').onsubmit = event => { event.preventDefault(); run(event.submitter, async () => {
  if (!lightningEnabled) throw new Error('Lightning is not enabled in this wallet recovery profile.');
  const session = token;
  const offer = await mutate('lightning/offers', {description: $('offer-description').value.trim(), amount_sat: sats('offer-amount', true)});
  if (!token || token !== session || $('wallet').hidden) return;
  showOffer(offer); status('Reusable offer saved. Keep the wallet service online to receive.');
}); };
$('offer-load').onclick = event => run(event.target, async () => {
  const session = token, offer = await api('lightning/offers');
  if (!token || token !== session || $('wallet').hidden) return;
  showOffer(offer);
});
$('offer-disable').onclick = event => run(event.target, async () => {
  if (!await PaperclipReview.ask('Disable this offer for new requests? Payments already in progress will remain tracked.')) return;
  const session = token;
  await api('lightning/offers', undefined, 'DELETE');
  if (!token || token !== session || $('wallet').hidden) return;
  PaperclipReceive.clear(); showOffer(null); status('Offer disabled. Existing payments remain tracked.');
});

// Only the wallet's block count determines eligibility. Time is a rough estimate.
function rewardWait(first, last = first) {
  const range = first !== last;
  const blocks = first.toLocaleString() + (range ? '\u2013' + last.toLocaleString() : '');
  const days = n => Math.round(n / 144);
  const estimate = first < 144 ? (last < 144 ? 'under a day' : 'up to about ' + days(last) + ' days')
    : '~' + days(first) + (days(first) !== days(last) ? '\u2013' + days(last) : '') + (days(last) === 1 ? ' day' : ' days');
  return blocks + (last === 1 ? ' block left' : ' blocks left') + ' (' + estimate + ')';
}

function showRewards(balance, cold = false) {
  const amount = balance?.immature_sat, wait = balance?.reward_wait;
  let text = '';
  if (Number.isSafeInteger(amount) && amount > 0) {
    text = amount.toLocaleString() + ' sats in immature mining rewards';
    if (wait && Number.isSafeInteger(wait.extended_sat) && wait.extended_sat >= 0 && wait.extended_sat <= amount &&
        Number.isSafeInteger(wait.first_blocks) && Number.isSafeInteger(wait.last_blocks) &&
        wait.first_blocks > 0 && wait.last_blocks >= wait.first_blocks) {
      const mixed = wait.extended_sat > 0 && wait.extended_sat < amount;
      if (wait.extended_sat) text += ' \u00b7 ' + (mixed ? wait.extended_sat.toLocaleString() + ' sats under ' : '') + 'Extended CBM';
      text += ' \u00b7 ' + rewardWait(wait.first_blocks, wait.last_blocks);
    } else text += ' \u00b7 Locked until coinbase maturity';
  }
  $(cold ? 'cold-immature' : 'chain-immature').textContent = text;
  $(cold ? 'cold-send-immature' : 'payment-immature').textContent = text ? text + '. Excluded from sends and Send Max.' : '';
}
