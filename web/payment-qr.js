'use strict';
// Payment QRs are untrusted text. The scanner never navigates, chooses a rail,
// prepares a payment, or contacts a server. The normal review validates the draft.
(() => {
  const targets = [
    ['chain-destination','chain','chain-amount','chain-max'],
    ['cold-destination','chain','cold-amount','cold-max'],
    ['jam-send-address','chain','jam-send-amount'],
    ['destination','ark','amount','ark-max'],
    ['ln-destination','lightning','ln-amount'],
    ['node-destination','lightning','node-amount'],
    ['bridge-pay-invoice','bridge'],
    ['reusable-destination','offer']
  ];
  function parse(text, kind) {
    let value = text.trim(), amount = '';
    if (!/^[!-~]{1,16384}$/.test(value)) throw Error('Scan a single payment request.');
    if (/^bitcoin:/i.test(value)) {
      if (value.includes('#')) throw Error('Invalid payment URI.');
      const [address, query = '', ...extra] = value.slice(8).split('?');
      const options = new URLSearchParams(query);
      if (extra.length || [...options.keys()].some(key => /^req-/i.test(key)) ||
          ['amount','lightning','ark'].some(key => options.getAll(key).length > 1)) {
        throw Error('Unsupported or ambiguous payment URI.');
      }
      if (kind === 'lightning' || kind === 'bridge') {
        value = options.get('lightning') || '';
      } else {
        value = kind === 'ark' ? options.get('ark') || address : address;
        if (options.has('amount')) {
          const raw = options.get('amount');
          if (!/^[0-9]{1,8}(\.[0-9]{1,8})?$/.test(raw)) throw Error('Invalid amount in QR code.');
          const [whole, fraction = ''] = raw.split('.');
          const sats = BigInt(whole) * 100000000n + BigInt(fraction.padEnd(8, '0'));
          if (sats < 1n || sats > 2100000000000000n) throw Error('Invalid amount in QR code.');
          amount = String(sats);
        }
      }
    }
    if (kind === 'chain') {
      if (!/^(?:bc1|tb1|bcrt1)[a-z0-9]{11,86}$/i.test(value) && !/^[13mn2][1-9a-km-zA-HJ-NP-Z]{24,34}$/.test(value))
        throw Error('Scan an on-chain XBT address.');
    } else if (kind === 'ark') {
      if (!/^t?ark1[a-z0-9]{16,}$/i.test(value)) throw Error('Scan an Ark address.');
    } else {
      value = value.replace(/^lightning:/i,'');
      const offer = /^lno1[a-z0-9+]{6,}$/i.test(value);
      const invoice = /^ln(?:bc|bcrt|tb)[a-z0-9]{12,}$/i.test(value);
      const address = kind === 'lightning' && /^[a-z0-9_.+-]+@[a-z0-9.-]+\.[a-z]{2,}$/i.test(value);
      if (kind === 'offer' ? !offer : !(invoice || offer || address))
        throw Error(kind === 'offer' ? 'Scan a BOLT12 offer.' : 'Scan a Lightning invoice or offer.');
    }
    return {value, amount};
  }

  for (const [id, kind, amountId, maxId] of targets) {
    const input = $(id), label = input.closest('label');
    const field = document.createElement('div');
    field.className = 'scan-field';
    const scan = document.createElement('button');
    scan.type = 'button';
    scan.className = 'secondary scan-payment';
    scan.textContent = 'Scan QR';
    scan.setAttribute('aria-controls',id);
    label.before(field);
    field.append(label,scan);
    scan.onclick = () => {
      const account = walletContext(), revision = PaperclipNavigation.revision;
      const amount = amountId && $(amountId), max = maxId && $(maxId);
      const before = [input.value, amount?.value, max?.checked];
      const current = () => currentWallet(account) && token && revision === PaperclipNavigation.revision &&
        input.getClientRects().length && !input.matches(':disabled') && !input.readOnly &&
        input.value === before[0] && amount?.value === before[1] && max?.checked === before[2];
      if (!current()) return;
      PaperclipAccounts.scanPayment(text => {
        if (!current()) throw Error('The wallet or draft changed. Close the camera and check the payment.');
        const payment = parse(text, kind);
        if (amount?.readOnly && payment.amount) throw Error('This withdrawal requires an address without an amount.');
        if (max?.checked) { max.checked = false; max.dispatchEvent(new Event('change',{bubbles:true})); }
        if (amount && !amount.readOnly) {
          amount.value = payment.amount;
          amount.dispatchEvent(new Event('input',{bubbles:true}));
        }
        input.value = payment.value;
        input.dispatchEvent(new Event('input',{bubbles:true}));
        input.dispatchEvent(new Event('change',{bubbles:true}));
      });
    };
  }
})();
