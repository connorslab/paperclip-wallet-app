'use strict';
// A review never submits a payment. The caller owns the single submission.
window.PaperclipReview = (() => {
  let pending = null;
  const dialog = document.createElement('dialog');
  dialog.className = 'review-sheet';
  dialog.setAttribute('aria-labelledby', 'review-title');
  const title = document.createElement('h2'); title.id = 'review-title'; title.textContent = 'Review and confirm';
  const text = document.createElement('div'); text.className = 'review-content';
  const actions = document.createElement('div'); actions.className = 'review-actions';
  const cancel = document.createElement('button'); cancel.type = 'button'; cancel.className = 'secondary'; cancel.textContent = 'Go back';
  const approve = document.createElement('button'); approve.type = 'button'; approve.textContent = 'Confirm';
  actions.append(cancel, approve); dialog.append(title, text, actions); document.body.append(dialog);
  function finish(value) { const resolve = pending; pending = null; if (dialog.open) dialog.close(); text.textContent = ''; resolve?.(value); }
  cancel.onclick = () => finish(false);
  approve.onclick = () => finish(true);
  dialog.addEventListener('cancel', event => { event.preventDefault(); finish(false); });
  dialog.addEventListener('close', () => { if (pending) finish(false); });
  function open(content, heading = 'Review and confirm', canApprove = () => true) {
    if (pending) return Promise.resolve(false);
    const session = token;
    title.textContent = heading; text.replaceChildren(content);
    approve.disabled = !canApprove();
    content.addEventListener('change', () => { approve.disabled = !canApprove(); });
    return new Promise(resolve => {
      pending = value => resolve(value && session === token && !!token && canApprove());
      dialog.showModal(); cancel.focus();
    });
  }
  function element(tag, value, className) {
    const node = document.createElement(tag); node.textContent = value;
    if (className) node.className = className;
    return node;
  }
  return { ask: message => open(document.createTextNode(message)),
    payment({title, route, amount, xbtSats, label = 'Recipient receives', costs, references = [], notice}) {
      const content = element('div', '', 'send-review');
      const hero = element('div', '', 'send-total');
      hero.append(element('span', route), element('strong', amount), element('small', label));
      PaperclipUSD.set(hero,xbtSats);
      const rows = element('dl', '', 'send-breakdown');
      for (const [name, value, sats] of costs) {
        const row = element('div', '');
        row.append(element('dt', name + ': '), element('dd', value));
        PaperclipUSD.set(row.lastElementChild,sats);
        rows.append(row);
      }
      content.append(hero, rows);
      for (const [name, value] of references) {
        const field = element('div', '', 'send-reference');
        field.append(element('span', name), element('code', value));
        content.append(field);
      }
      if (notice) content.append(element('p', notice, 'send-notice'));
      return open(content, title);
    },
    bridgeOffer(review) { return this.summary(review); },
    summary(review) {
      const content = element('div', '', 'withdrawal-review');
      const details = element('dl', '', 'jam-payment-costs');
      for (const [label, value] of review.rows) {
        const row = element('div', ''); row.append(element('dt', label), element('dd', value)); details.append(row);
      }
      content.append(details, element('p', review.notice, 'withdrawal-review-note'));
      return open(content, review.title);
    },
    nodeRecovery(review) {
      const content = element('div', '', 'withdrawal-review node-recovery-review');
      const details = element('dl', '', 'jam-payment-costs');
      for (const [label, value] of [['Network', review.network], ['Saved records', String(review.payment_count)], ['Sends to check', String(review.unresolved_sends)]]) {
        const row = element('div', ''); row.append(element('dt', label), element('dd', value)); details.append(row);
      }
      content.append(details);
      const identities = element('details', ''); identities.append(element('summary', 'Wallet and node identities'));
      identities.append(element('p', 'Assign to the current hot wallet'), element('code', review.wallet_id));
      if (review.connection) identities.append(element('p', review.connection.endpoint), element('code', review.connection.node_id));
      else identities.append(element('p', 'No saved node connection.'));
      content.append(identities, element('p', 'Credentials and payment outcomes stay unchanged. Nothing is sent or retried. Check unresolved payments after recovery.', 'withdrawal-review-note'));
      function confirmation(label) {
        const row = element('label', '', 'node-toggle'), input = document.createElement('input'); input.type = 'checkbox';
        row.append(input, document.createTextNode(label)); content.append(row); return input;
      }
      const owner = confirmation('These records belong to this hot wallet. I checked the identities above.');
      const backup = confirmation('I have a complete host backup, including the older node records.');
      content.append(element('p', 'A matching short fingerprint does not prove ownership. If unsure, go back and check the original node and backup.', 'hint'));
      return open(content, 'Recover node records', () => owner.checked && backup.checked);
    },
    boarding(quote, source, target) {
      const content = element('div', '', 'withdrawal-review');
      const amount = element('div', '', 'withdrawal-review-amount');
      amount.append(element('span', 'To your Ark balance'), element('strong', quote.net_sat.toLocaleString() + ' sats'));
      PaperclipUSD.set(amount,quote.net_sat);
      const details = element('dl', '');
      for (const [label, value] of [['Funding amount', quote.amount_sat], ['Network fee', quote.fee_sat],
          ['Recovery reserve', quote.reserve_sat], ['Total QR wallet debit', quote.total_sat]]) {
        const row = element('div', ''); row.append(element('dt', label), element('dd', value.toLocaleString() + ' sats')); details.append(row);
      }
      const destination = element('div', '', 'withdrawal-review-destination');
      destination.append(element('span', 'Verify this funding address on your signer'), element('code', quote.destination));
      content.append(element('p', source + ' → ' + target + ' · Ark', 'withdrawal-review-route'), amount, details, destination,
        element('p', 'The receiving hot wallet will control these funds. Back it up before continuing. Recovery reserves are included in the funding amount and reduce your Ark balance.', 'withdrawal-review-note'),
        element('p', 'Next: scan and sign. Nothing is sent until you approve the signed transaction. Boarding then needs confirmations and Ark registration.', 'hint'));
      return open(content, 'Review move to Ark');
    },
    withdrawal(quote) {
      const content = element('div', '', 'withdrawal-review');
      const amount = element('div', '', 'withdrawal-review-amount');
      amount.append(element('span', 'You receive'), element('strong', quote.net_sat.toLocaleString() + ' sats'));
      PaperclipUSD.set(amount,quote.net_sat);
      const details = element('dl', '');
      for (const [label, value] of [['Withdrawal fee', quote.fee_sat.toLocaleString() + ' sats'],
          ['Total Ark debit', quote.total_sat.toLocaleString() + ' sats'], ['Selected Ark inputs', String(quote.input_count)]]) {
        const row = element('div', ''); row.append(element('dt', label), element('dd', value)); details.append(row);
      }
      const destination = element('div', '', 'withdrawal-review-destination');
      destination.append(element('span', 'To your on-chain wallet'), element('code', quote.destination));
      content.append(element('p', 'Ark → On-chain', 'withdrawal-review-route'), amount, details, destination,
        element('p', 'Review valid for 60 seconds. Your withdrawal needs on-chain confirmation.', 'withdrawal-review-note'));
      return open(content, 'Review withdrawal');
    }, cancel: () => finish(false) };
})();
