'use strict';
// Only the host fetches the public price. Amounts never leave the browser for conversion.
window.PaperclipUSD = (() => {
  const money = new Intl.NumberFormat('en-US',{style:'currency',currency:'USD'});
  const values = new WeakMap();
  const fields = ['chain-amount','amount','cold-amount','board-amount','ln-amount','node-amount','jam-send-amount','bridge-amount'];
  let quote = null, timer, pending = false, next = 0;
  const active = () => token && network === 'bitcoin' && !$('wallet').hidden;
  const valid = q => Number.isFinite(q?.price) && q.price > 0 && Number.isSafeInteger(q.updated) &&
    q.updated <= Date.now()+300000 && Date.now()-q.updated < 86400000;
  function draw(label) {
    const sats = values.get(label);
    const usd = active() && valid(quote) ? sats / 100000000 * quote.price : NaN;
    if (!Number.isFinite(usd)) {
      label.textContent = label.title = '';
      label.hidden = true;
      return;
    }
    const minutes = Math.floor((Date.now()-quote.updated)/60000);
    const age = minutes >= 60 ? Math.floor(minutes/60)+'h' : minutes+'m';
    label.textContent = (sats > 0 && usd < 0.01 ? '< $0.01' : '≈ '+money.format(usd))+' USD'+
      (minutes >= 15 ? ' · '+age+' ago' : '');
    label.title = 'Estimate from XBT.live · '+new Date(quote.updated).toLocaleString();
    label.hidden = false;
  }
  function set(target, sats) {
    let label = target.querySelector(':scope > .usd-estimate');
    if (!active() || !Number.isFinite(sats) || sats < 0) { label?.remove(); return; }
    if (!label) {
      label = document.createElement('span');
      label.className = 'usd-estimate';
      if (target.tagName === 'LABEL') target.insertBefore(label,target.querySelector('input'));
      else target.append(label);
    }
    values.set(label,sats);
    draw(label);
  }
  function drafts() {
    if (!active()) return;
    for (const id of fields) {
      const field = $(id);
      const sats = Number(field.value);
      const usable = !field.disabled && /^[0-9]+$/.test(field.value) && Number.isSafeInteger(sats) && sats > 0;
      set(field.closest('label'), usable ? sats : null);
    }
  }
  function clear() {
    document.querySelectorAll('.usd-estimate').forEach(label=>label.remove());
    if (!active()) clearTimeout(timer);
  }
  async function refresh() {
    clearTimeout(timer);
    if (!active() || document.hidden || pending) return;
    if (!valid(quote)) document.querySelectorAll('.usd-estimate').forEach(draw);
    if (Date.now() >= next) {
      pending = true;
      try {
        const result = await PaperclipTransport.request('/api/xbt-usd',{token,timeoutMs:8000});
        if (!valid(result) || (valid(quote) && quote.updated > result.updated)) throw Error();
        quote = result;
        next = Date.now()+300000;
      } catch { next = Date.now()+30000; }
      finally { pending = false; }
    }
    if (!active() || document.hidden) return;
    document.querySelectorAll('.usd-estimate').forEach(draw);
    const expiry = valid(quote) ? quote.updated+86400000 : Infinity;
    timer = setTimeout(refresh,Math.max(1000,Math.min(next,expiry)-Date.now()));
  }
  document.addEventListener('input',event=>{ if (fields.includes(event.target.id)) drafts(); });
  document.addEventListener('change',drafts);
  document.addEventListener('reset',()=>queueMicrotask(drafts));
  document.addEventListener('visibilitychange',refresh);
  window.addEventListener('paperclip:view',()=>{ drafts(); void refresh(); });
  return {set,clear,drafts,refresh};
})();
