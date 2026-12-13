'use strict';
// The overview reads only the selected account. Never request a new address for a preview.
window.PaperclipLedger = (() => {
  const list = $('ledger-rows'), summary = $('ledger-summary');
  const search = $('ledger-search'), filter = $('ledger-filter'), sort = $('ledger-sort');
  const pageSize = 10;
  let tab = 'recent', page = 0, revision = 0, rows = null, publicHistory = null;
  let snapshot = null;
  const branches = {shared:'Receive / change', receive:'Receive', change:'Change'};
  const sats = n => n.toLocaleString() + ' sats';
  const short = value => value.slice(0, 10) + '\u2026' + value.slice(-8);
  const node = (tag, text, className = '') => {
    const el = document.createElement(tag);
    el.className = className;
    el.textContent = text;
    return el;
  };

  function recentRow(item) {
    const row = node('div', '', 'ledger-row');
    const incoming = item.change > 0;
    const mark = incoming ? '\u2199' : item.change < 0 ? '\u2197' : '\u2194';
    const icon = node('span', mark, 'direction' + (incoming ? ' incoming' : ''));
    icon.setAttribute('aria-hidden', 'true');
    const label = node('div', '');
    label.append(node('b', item.title), node('small', item.when || (item.reference ? short(item.reference) : '')));
    const value = item.change === null ? 'Amount unavailable' : (incoming ? '+' : '') + sats(item.change);
    row.append(icon, label, node('span', item.badge, 'ledger-state ' + item.state),
      node('b', value, incoming ? 'incoming' : ''));
    return row;
  }

  function copyField(label, value) {
    const field = node('div', '', 'ledger-field');
    const button = node('button', 'Copy ' + label, 'secondary');
    button.onclick = async () => {
      try { await PaperclipReceive.copy(value); button.textContent = 'Copied'; }
      catch { button.textContent = 'Select the text to copy'; }
    };
    field.append(node('code', value), button);
    return field;
  }

  function inventoryRow(item) {
    const row = node('details', '', 'inventory-row');
    const label = node('summary', '');
    const coin = tab === 'coins';
    const title = coin ? short(item.address) : branches[item.branch] + ' #' + item.index;
    const detail = coin ? short(item.outpoint) : short(item.address);
    const info = node('span', '');
    info.append(node('b', title), node('small', detail));
    if (item.immature) {
      const count = item.immature.blocks_remaining;
      info.append(node('small', rewardWait(count), 'remaining'));
    }
    if (!coin && item.rewards) {
      info.append(node('small', sats(item.rewards.amount) + ' immature', 'remaining'));
      if (item.rewards.extended) info.append(node('small', sats(item.rewards.extended) + ' under Extended CBM', 'remaining'));
    }
    label.append(info, node('span', item.status, item.immature ? 'ledger-state immature' : 'ledger-state'), node('b', sats(item.amount_sat)));
    row.append(label);
    if (item.immature) {
      const wait = item.immature;
      row.append(node('p', 'Mined at block ' + item.confirmation_height.toLocaleString() +
        '. Locked by ' + (wait.extended ? 'extended ' : '') + 'coinbase maturity (CBM) until block ' +
        wait.spend_height.toLocaleString() + '. Excluded from sends and Send Max.', 'reward-detail'));
    }
    row.append(copyField('address', item.address));
    if (coin) row.append(copyField('outpoint', item.outpoint));
    return row;
  }

  function inventory(data, kind = tab) {
    if (!Array.isArray(data?.coins) || !Array.isArray(data?.addresses)) throw Error();
    const balances = new Map(), locked = new Map(), points = new Set();
    const validAddress = value => typeof value === 'string' && /^[a-zA-Z0-9]{14,100}$/.test(value);
    for (const coin of data.coins) {
      if (!validAddress(coin.address) || !/^[a-f0-9]{64}:[0-9]+$/.test(coin.outpoint) ||
          points.has(coin.outpoint) || !Number.isSafeInteger(coin.amount_sat) || coin.amount_sat < 0 ||
          !(coin.confirmation_height === null || (Number.isSafeInteger(coin.confirmation_height) && coin.confirmation_height >= 0))) throw Error();
      points.add(coin.outpoint);
      balances.set(coin.address, (balances.get(coin.address) || 0) + coin.amount_sat);
      coin.status = coin.confirmation_height === null ? 'Pending' : 'Block ' + coin.confirmation_height.toLocaleString();
      coin.group = coin.confirmation_height === null ? 'Pending' : 'Confirmed';
      if (coin.immature != null) {
        const wait = coin.immature;
        if (coin.confirmation_height === null || typeof wait.extended !== 'boolean' ||
            !Number.isSafeInteger(wait.spend_height) || wait.spend_height <= coin.confirmation_height ||
            !Number.isSafeInteger(wait.blocks_remaining) || wait.blocks_remaining < 1) throw Error();
        const rewards = locked.get(coin.address) || {amount:0, extended:0};
        rewards.amount += coin.amount_sat;
        if (wait.extended) rewards.extended += coin.amount_sat;
        locked.set(coin.address, rewards);
        coin.group = 'Immature';
        coin.status = wait.extended ? 'Immature \u00b7 Extended CBM' : 'Immature';
      }
    }
    for (const entry of data.addresses) {
      if (!validAddress(entry.address) || !Object.hasOwn(branches, entry.branch) ||
          !Number.isSafeInteger(entry.index) || entry.index < 0 || typeof entry.used !== 'boolean') throw Error();
      entry.amount_sat = balances.get(entry.address) || 0;
      entry.rewards = locked.get(entry.address);
      entry.status = entry.group = entry.used ? 'Used' : 'No activity';
    }
    return data[kind];
  }

  function render() {
    list.replaceChildren();
    $('ledger-paging').hidden = true;
    if (!rows) return;
    if (tab === 'recent') {
      summary.textContent = rows.length ? '' : 'No on-chain activity yet.';
      list.append(...rows.map(recentRow));
      return;
    }
    const query = search.value.trim().toLowerCase();
    const matches = rows.filter(item => (!filter.value || item.group === filter.value || item.branch === filter.value)
      && [item.address, item.outpoint, item.index, item.amount_sat].some(value => String(value ?? '').toLowerCase().includes(query)));
    if (sort.value === 'large') matches.sort((a,b) => b.amount_sat - a.amount_sat);
    if (sort.value === 'small') matches.sort((a,b) => a.amount_sat - b.amount_sat);
    if (sort.value === 'index') matches.sort((a,b) => b.index - a.index);
    const count = matches.length;
    const total = matches.reduce((sum, item) => sum + item.amount_sat, 0);
    const unit = tab === 'coins' ? (count === 1 ? 'UTXO' : 'UTXOs') : (count === 1 ? 'address' : 'addresses');
    const locked = matches.reduce((sum, item) => sum + (tab === 'coins' ? (item.immature ? item.amount_sat : 0) : item.rewards?.amount || 0), 0);
    summary.textContent = count ? count + ' ' + unit + ' \u00b7 ' + sats(total) + ' unspent' +
      (locked ? ' \u00b7 ' + sats(locked) + ' immature' : ' \u00b7 Select a row for details')
      : rows.length ? 'No matching records.' : tab === 'coins' ? 'No unspent outputs.' : 'No addresses issued yet. Use Receive to create one.';
    page = Math.min(page, Math.max(0, Math.ceil(count / pageSize) - 1));
    list.append(...matches.slice(page * pageSize, (page + 1) * pageSize).map(inventoryRow));
    $('ledger-paging').hidden = count <= pageSize;
    $('ledger-page').textContent = (page + 1) + ' / ' + Math.ceil(count / pageSize);
    $('ledger-prev').disabled = page === 0;
    $('ledger-next').disabled = (page + 1) * pageSize >= count;
  }

  async function load() {
    const ticket = ++revision, context = walletContext();
    if (!token || $('wallet').hidden || $('ledger').hidden) return;
    const account = PaperclipAccounts.selectedId;
    rows = null;
    render();
    summary.textContent = 'Loading records\u2026';
    try {
      let data;
      if (tab === 'recent') data = account ? publicHistory : await api('onchain/transactions');
      else data = account ? await api('hardware/request', {operation:'inventory', account}) : await api('onchain/inventory');
      if (ticket !== revision || !currentWallet(context)) return;
      if (tab === 'recent' && account && data === null) return;
      rows = tab === 'recent' ? PaperclipActivity.preview(data, !!account) : inventory(data);
      if (!rows) throw Error();
      render();
    } catch {
      if (ticket !== revision || !currentWallet(context)) return;
      summary.textContent = 'Records unavailable. Check the wallet connection and select Update.';
    }
  }

  function select(next) {
    tab = next;
    page = 0;
    search.value = '';
    document.querySelectorAll('[data-ledger]').forEach(button => button.setAttribute('aria-pressed', String(button.dataset.ledger === tab)));
    $('ledger-choose').hidden = tab!=='coins' || !PaperclipAccounts.canSelectCoins;
    $('ledger-controls').hidden = tab === 'recent';
    $('ledger-all').hidden = tab !== 'recent';
    const states = tab === 'coins' ? ['Confirmed','Pending','Immature'] : ['Used','No activity'];
    filter.replaceChildren(new Option('All records',''), ...states.map(name => new Option(name,name)));
    if (tab === 'addresses') for (const [id, label] of Object.entries(branches)) filter.add(new Option(label,id));
    sort.replaceChildren(new Option('Largest first','large'), new Option('Smallest first','small'));
    if (tab === 'addresses') { sort.add(new Option('Highest index','index')); sort.value = 'index'; }
    void load();
  }

  // A selection belongs to one draft. Only an explicit choice restores automatic selection.
  const picker = $('coin-picker');
  let chosen = [], pickerTicket = 0;
  const totalOf = coins => coins.reduce((sum,c) => sum+c.amount_sat,0);
  const selectionLabel = coins => coins.length+' coin'+(coins.length===1?'':'s')+' · '+sats(totalOf(coins));
  function setCoins(coins) {
    chosen = coins;
    const selected = $('chain-selected');
    selected.hidden = !coins.length;
    selected.replaceChildren();
    for (const coin of coins) {
      const row = node('div','');
      row.append(node('code',short(coin.outpoint)),node('span',sats(coin.amount_sat)));
      selected.append(row);
    }
    for (const prefix of ['chain','cold']) {
      $(prefix+'-coins').textContent = coins.length ? selectionLabel(coins) : 'Automatic';
      $(prefix+'-choose').textContent = coins.length ? 'Edit coins' : 'Choose coins';
    }
  }
  function closePicker() {
    pickerTicket++;
    picker.close();
    $('coin-list').replaceChildren();
    $('coin-search').value = $('coin-total').textContent = '';
    $('coin-apply').onclick = $('coin-auto').onclick = $('coin-search').oninput = $('coin-sort').onchange = null;
  }
  picker.oncancel = event => { event.preventDefault(); closePicker(); };
  $('coin-cancel').onclick = closePicker;
  async function chooseCoins(fromLedger) {
    const ticket = ++pickerTicket, context = walletContext(), account = PaperclipAccounts.selectedId;
    const valid = () => ticket===pickerTicket && currentWallet(context) && !!token && picker.open;
    const root = $('coin-list'), search = $('coin-search'), order = $('coin-sort');
    const apply = $('coin-apply'), total = $('coin-total');
    order.value = 'large';
    root.textContent = 'Loading coins…';
    apply.disabled = true;
    $('coin-warning').hidden = $('coin-privacy').hidden = true;
    $('coin-auto').hidden = !chosen.length;
    $('coin-auto').onclick = () => { if(valid()) { setCoins([]); closePicker(); } };
    picker.showModal();
    let coins;
    try {
      const data = account ? await api('hardware/request',{operation:'inventory',account}) : await api('onchain/inventory');
      if (!valid()) return;
      coins = inventory(data,'coins');
    } catch {
      if (valid()) root.textContent = 'Could not load coins. Update the wallet and try again.';
      return;
    }
    const eligible = coin => coin.group==='Confirmed' && coin.amount_sat>0;
    const checked = new Set(chosen.map(c=>c.outpoint));
    const selection = () => coins.filter(c=>eligible(c) && checked.has(c.outpoint));
    const stale = selection().length !== checked.size;
    if (stale) checked.clear();
    $('coin-warning').hidden = !stale;
    function updateTotal() {
      const selected = selection();
      apply.disabled = !selected.length || selected.length>100;
      total.textContent = selected.length>100 ? 'Choose up to 100 coins' : selected.length ? selectionLabel(selected) : 'No coins selected';
      $('coin-privacy').hidden = selected.length<2;
    }
    function display() {
      const query = search.value.trim().toLowerCase();
      const matches = coins.filter(c=>[c.address,c.outpoint,c.amount_sat].some(v=>String(v).toLowerCase().includes(query)));
      matches.sort((a,b)=>Number(eligible(b))-Number(eligible(a)) || (order.value==='large' ? b.amount_sat-a.amount_sat :
        order.value==='small' ? a.amount_sat-b.amount_sat : (a.confirmation_height??Infinity)-(b.confirmation_height??Infinity)));
      root.replaceChildren();
      if (!matches.length) root.textContent = coins.length ? 'No matching coins.' : 'No unspent coins in this wallet.';
      for (const coin of matches) {
        const row = node('label','','coin-option'), check = node('input','');
        check.type = 'checkbox'; check.value = coin.outpoint;
        check.checked = checked.has(coin.outpoint); check.disabled = !eligible(coin);
        check.onchange = () => {
          if (check.checked) checked.add(coin.outpoint); else checked.delete(coin.outpoint);
          updateTotal();
        };
        const identity = node('span',''), value = node('span','');
        identity.append(node('code',short(coin.address)),node('small',short(coin.outpoint)));
        identity.title = coin.address+' · '+coin.outpoint;
        value.append(node('b',sats(coin.amount_sat)),node('small',coin.status));
        row.append(check,identity,value);
        root.append(row);
      }
    }
    search.oninput = order.onchange = display;
    apply.onclick = () => {
      if (!valid() || apply.disabled) return;
      if (fromLedger && account) { $('cold-purpose').value='send'; $('cold-purpose').onchange(); }
      setCoins(selection());
      closePicker();
      if (fromLedger) PaperclipNavigation.show(account?'signing':'onchain-send');
    };
    display(); updateTotal();
  }
  $('ledger-choose').onclick = () => chooseCoins(true);
  $('chain-choose').onclick = $('cold-choose').onclick = () => chooseCoins(false);
  function coinReview() {
    const coins = chosen, inputs = coins.map(c=>c.outpoint), total = totalOf(coins);
    return {
      fields: inputs.length ? {inputs} : {},
      unchanged: () => coins===chosen,
      costs(quote,maximum) {
        if (!inputs.length) return [];
        const actual = quote.inputs;
        if (!Array.isArray(actual) || actual.length!==inputs.length || new Set(actual).size!==inputs.length ||
            !inputs.every(id=>actual.includes(id)) || quote.total_sat>total || (maximum && quote.total_sat!==total)) {
          throw Error('Could not verify the selected coins. Refresh the wallet and select them again.');
        }
        return [['Selected inputs',selectionLabel(coins)],['Change to wallet',sats(total-quote.total_sat)]];
      }
    };
  }

  let requestedTab = null;
  for (const button of document.querySelectorAll('[data-open-ledger]')) button.onclick = () => {
    requestedTab = button.dataset.openLedger;
    PaperclipNavigation.show('overview');
    document.querySelector('[data-ledger="'+button.dataset.openLedger+'"]').focus();
    $('ledger').scrollIntoView({block:'start'});
  };
  for (const button of document.querySelectorAll('[data-ledger]')) button.onclick = () => select(button.dataset.ledger);
  for (const control of [search,filter,sort]) control.oninput = () => { page = 0; render(); };
  $('ledger-next').onclick = () => { page++; render(); };
  $('ledger-prev').onclick = () => { page--; render(); };
  window.addEventListener('paperclip:view', event => {
    if (picker.open) closePicker();
    if (event.detail === 'overview') select(requestedTab || 'recent');
    else revision++;
    requestedTab = null;
  });
  return {
    load, coinReview, clearCoins: () => setCoins([]),
    walletUpdated(chain, tip) {
      const next = JSON.stringify([chain, tip]);
      if (snapshot !== null && next !== snapshot && !$('ledger').hidden) void load();
      snapshot = next;
    },
    setPublicHistory(history) {
      publicHistory = history;
      if (!$('ledger').hidden) void load();
    },
    clear() {
      setCoins([]); closePicker();
      revision++;
      snapshot = publicHistory = rows = null;
      list.replaceChildren();
      summary.textContent = search.value = '';
    }
  };
})();
