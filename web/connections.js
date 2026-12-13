'use strict';
// Connection checks are read-only. They never switch a funded wallet's backend.
let connectionCheck = null;
async function checkConnections() {
  connectionCheck?.abort();
  const controller = new AbortController();
  connectionCheck = controller;
  const session = token;
  $('connections-cancel').hidden = false;
  const targets = [
    ['connection-wallet', 'wallet/identity', () => 'Wallet service reachable'],
    ['connection-node', 'bitcoin/tip', result => Number.isSafeInteger(result?.tip_height) ? 'Node responding · block ' + result.tip_height.toLocaleString() : 'Node response unavailable'],
    ['connection-asp', 'wallet/next-round', () => 'Ark server reachable']
  ];
  try {
    await Promise.all(targets.map(async ([id, path, describe]) => {
      $(id).textContent = 'Checking…';
      try {
        const result = await api(path, undefined, 'GET', controller.signal);
        if (token === session && token && connectionCheck === controller) $(id).textContent = describe(result);
      } catch (error) {
        if (token === session && token && connectionCheck === controller) {
          $(id).textContent = error.kind === 'cancelled' ? 'Check cancelled. Retry when ready.'
            : error.kind === 'timeout' ? 'Timed out. Check this service and retry.'
            : error.message || 'Connection unavailable. Retry when ready.';
        }
      }
    }));
  } finally {
    if (connectionCheck === controller) {
      connectionCheck = null;
      $('connections-cancel').hidden = true;
    }
  }
}
$('connections-check').onclick = event => run(event.target, checkConnections);
$('connections-cancel').onclick = () => connectionCheck?.abort();
$('settings-lock').onclick = () => $('lock').click();
new MutationObserver(() => {
  if (!$('wallet').hidden) return;
  connectionCheck?.abort();
  for (const id of ['connection-wallet', 'connection-node', 'connection-asp']) $(id).textContent = 'Not checked';
}).observe($('wallet'), {attributes: true, attributeFilter: ['hidden']});

// Only the desktop daemon exposes this authenticated, profile-scoped route.
(() => {
  const card = $('chain-node'), form = $('chain-form'), fieldset = $('chain-editor');
  const feedback = $('chain-feedback'), address = $('chain-endpoint');
  const names = {electrum:'Electrum / Fulcrum', rpc:'Knots RPC', esplora:'Esplora'};
  let active, context, version = 0, tested = false;
  const valid = ticket => ticket === version && context && currentWallet(context) && token;
  function clear() {
    version++;
    form.reset();
    form.hidden = true;
    fieldset.disabled = $('chain-discard').disabled = false;
    tested = false;
    feedback.textContent = '';
    $('chain-edit').hidden = false;
  }
  function hide() {
    clear();
    card.hidden = true;
    active = context = null;
    for (const id of ['chain-next','chain-current','chain-network','chain-kind']) $(id).textContent = '';
  }
  function mode() {
    const rpc = form.elements.source.value === 'rpc';
    $('chain-electrum').hidden = rpc;
    $('chain-rpc').hidden = !rpc;
    for (const id of ['chain-user','chain-pass']) $(id).disabled = !rpc;
    for (const id of ['chain-pin','chain-tor']) $(id).disabled = rpc;
    address.placeholder = rpc ? 'http://127.0.0.1:8332' : 'ssl://node.example:50002';
    const onion = !rpc && /\.onion\.?:\d+\/?$/i.test(address.value.trim());
    if (onion) $('chain-tor').checked = true;
    $('chain-tor').disabled = rpc || onion;
  }
  function invalidate() {
    tested = false;
    $('chain-save').hidden = true;
    $('chain-test').classList.remove('secondary');
    $('chain-test').textContent = 'Test connection';
    feedback.textContent = '';
    mode();
  }
  function render(data) {
    active = data.active;
    card.hidden = false;
    $('chain-kind').textContent = 'Current · ' + names[active.kind] + (active.tor ? ' · Tor' : '');
    $('chain-current').textContent = active.endpoint || 'Configured connection';
    $('chain-network').textContent = data.network === 'bitcoin' ? 'XBT MAINNET' : String(data.network).toUpperCase();
    $('chain-next').hidden = $('chain-discard').hidden = !data.pending;
    $('chain-edit').hidden = !!data.pending;
    $('chain-next').textContent = data.pending
      ? 'Next connection · ' + data.pending.endpoint + '. When payments are idle, quit and reopen Paperclip. If the new connection fails, Paperclip will keep the current one.' : '';
  }
  async function loadNode() {
    hide();
    if (!token || window.PaperclipAccounts?.selectedId) return;
    context = walletContext();
    const ticket = version;
    try {
      const data = await api('desktop-node');
      if (valid(ticket) && data?.active && Object.hasOwn(names,data.active.kind)) render(data);
    } catch { /* Host-managed nodes have no desktop settings API. */ }
  }
  $('chain-edit').onclick = () => {
    clear();
    $('chain-edit').hidden = true;
    form.hidden = false;
    form.elements.source.value = active.kind === 'rpc' ? 'rpc' : 'electrum';
    address.value = active.endpoint || '';
    $('chain-pin').value = active.fingerprint || '';
    $('chain-tor').checked = !!active.tor;
    invalidate();
    address.focus();
  };
  $('chain-cancel').onclick = clear;
  form.oninput = event => {
    if (event.target.name === 'source') {
      address.value = $('chain-user').value = $('chain-pass').value = $('chain-pin').value = '';
      $('chain-tor').checked = false;
    }
    invalidate();
  };
  async function change(action) {
    const ticket = version;
    if (!valid(ticket) || fieldset.disabled || (action === 'save' && !tested)) return;
    const kind = form.elements.source.value;
    const body = action === 'discard' ? {action} : {action, kind, endpoint:address.value.trim(),
      ...(kind === 'rpc' ? {username:$('chain-user').value,password:$('chain-pass').value}
        : {tor:$('chain-tor').checked,fingerprint:$('chain-pin').value.trim()})};
    fieldset.disabled = $('chain-discard').disabled = true;
    feedback.textContent = action === 'discard' ? 'Cancelling…' : 'Checking network and block height…';
    try {
      const result = await api('desktop-node',body);
      if (!valid(ticket)) return;
      if (action !== 'test') {
        await loadNode();
        return;
      }
      if (!Number.isSafeInteger(result?.height)) throw new Error('Block height unavailable.');
      tested = true;
      $('chain-save').hidden = false;
      $('chain-test').classList.add('secondary');
      $('chain-test').textContent = 'Test again';
      feedback.textContent = 'Network verified · Block ' + result.height.toLocaleString() + '. Saving applies on restart. If the new server fails, Paperclip will reconnect to your current server.';
    } catch (error) {
      if (!valid(ticket)) return;
      invalidate();
      feedback.textContent = error.message;
    } finally {
      if (valid(ticket)) fieldset.disabled = $('chain-discard').disabled = false;
    }
  }
  form.onsubmit = event => { event.preventDefault(); void change('test'); };
  $('chain-save').onclick = () => change('save');
  $('chain-discard').onclick = () => change('discard');
  window.addEventListener('paperclip:view', ({detail}) => detail === 'settings' ? loadNode() : hide());
  window.addEventListener('paperclip:wallet-cleared', hide);
  new MutationObserver(() => { if ($('wallet').hidden) hide(); })
    .observe($('wallet'), {attributes:true, attributeFilter:['hidden']});
})();
