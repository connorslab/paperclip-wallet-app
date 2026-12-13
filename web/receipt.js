'use strict';
// Chain links are built only from explicit transaction IDs. A payment hash, a
// journal reference and a PSBT request ID can look identical to a txid.
window.PaperclipReceipt = (() => {
  const dialog = $('transaction-result');
  const reference = $('transaction-result-reference');
  const make = (tag, text, cls) => {
    const el = document.createElement(tag);
    el.textContent = text;
    if (cls) el.className = cls;
    return el;
  };

  function transactionActions(parent, txid) {
    if (typeof txid !== 'string' || !/^[a-f0-9]{64}$/i.test(txid) || /^0{64}$/.test(txid)) return;
    const actions = make('div','','transaction-actions');
    const copy = make('button','Copy ID','secondary');
    copy.type = 'button';
    copy.setAttribute('aria-label','Copy transaction ID');
    copy.onclick = async () => {
      try {
        await PaperclipReceive.copy(txid);
        copy.textContent = 'Copied \u2713';
        setTimeout(()=>{copy.textContent='Copy ID';},2000);
      } catch {
        copy.textContent = 'Select ID to copy';
      }
    };
    actions.append(copy);
    if (network === 'bitcoin') {
      const link = make('a','View on mempool.guide');
      link.href = 'https://mempool.guide/tx/'+txid.toLowerCase();
      link.target = '_blank';
      link.rel = 'noopener noreferrer';
      link.referrerPolicy = 'no-referrer';
      link.title = 'Open the transaction ID in a public explorer in a new tab';
      const arrow = make('span','\u2197');
      arrow.setAttribute('aria-hidden','true');
      link.append(arrow);
      actions.append(link);
    }
    parent.append(actions);
  }

  function clear() {
    $('receipt-value').replaceChildren();
    $('receipt-facts').replaceChildren();
    $('receipt-links').replaceChildren();
    $('receipt-route').textContent = '';
    $('receipt-reference').hidden = true;
    reference.textContent = '';
    dialog.removeAttribute('data-home');
  }
  function render(kind, id, {route, sats, amount, fee, total, recipient, txid, home, label, activity = true} = {}) {
    clear();
    $('receipt-route').textContent = route || ({success:'Completed',pending:'Pending',failed:'Not completed',unknown:'Check status'})[kind];
    $('transaction-result-activity').hidden = !activity;
    if (home) dialog.dataset.home = 'true';
    const value = $('receipt-value'), facts = $('receipt-facts');
    if (amount || Number.isSafeInteger(sats)) {
      value.append(make('strong',amount || satText(sats)));
      PaperclipUSD.set(value,sats);
    }
    function fact(name, text) {
      const row = make('div','');
      const value = make('dd',text);
      if (name === 'Recipient') value.dataset.address = '';
      row.append(make('dt',name),value);
      facts.append(row);
    }
    if (recipient) fact('Recipient', recipient);
    if (Number.isSafeInteger(fee)) fact('Network fee',satText(fee));
    if (Number.isSafeInteger(total)) fact('Total debit',satText(total));
    if (id) {
      $('receipt-reference').hidden = false;
      $('receipt-reference-label').textContent = txid ? 'Transaction ID' : label || 'Reference';
      reference.textContent = id;
      if (txid && txid === id) transactionActions($('receipt-links'),txid);
    }
    dialog.scrollTop = 0;
  }
  dialog.addEventListener('close',()=>{ if(!dialog.open) clear(); });
  return {render,transactionActions,clear};
})();
