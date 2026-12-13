const {chromium} = require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const digest = i => require('node:crypto').createHash('sha256').update('fixture-'+i).digest('hex');
const values = [1340500, 820000, 185000, 120000, 31000, 24050];
const addresses = values.map((_, index) => ({
  index, used:true, branch:'shared', address:'bcrt1q' + digest(index).slice(0,38)
}));
const coins = values.map((amount_sat, i) => ({
  amount_sat, address:addresses[i].address, outpoint:digest('tx'+i) + ':0',
  confirmation_height:i === 5 ? null : 986520 - i * 42
}));
const transactions = [820000,-45000,24050].map((balance_change_sat,i) => ({
  balance_change_sat, txid:digest('tx'+i), confirmation:i === 2 ? null : {height:986478 + i * 42}
}));
coins[2].immature = {extended:true,spend_height:1012356,blocks_remaining:25822};
transactions[0] = {...transactions[0], balance_change_sat:185000, confirmation:{height:coins[2].confirmation_height}, txid:digest("tx2"), immature:coins[2].immature};
const headers = {'.js':'application/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml'};

async function scanPayment(page, capture) {
  const destination = addresses[0].address;
  const scan = page.locator('.scan-payment[aria-controls=chain-destination]');
  assert.equal(await page.locator('.scan-payment').count(), 8);
  await page.check('#chain-max');
  const image = await page.evaluate(destination => {
    function frame(text) {
      const qr = qrcode(0, 'M');
      qr.addData(text);
      qr.make();
      const canvas = document.createElement('canvas'), size = qr.getModuleCount();
      canvas.width = canvas.height = 8*(size+8);
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#fff';
      ctx.fillRect(0,0,canvas.width,canvas.height);
      ctx.fillStyle = '#000';
      for(let y=0;y<size;y++) for(let x=0;x<size;x++) if(qr.isDark(y,x)) ctx.fillRect(8*(x+4),8*(y+4),8,8);
      return canvas;
    }
    const camera = frame('bitcoin:'+destination+'?amount=0.00000123');
    Object.defineProperty(navigator,'mediaDevices',{configurable:true,value:{getUserMedia:async()=>{
      window.testCamera=camera.captureStream(5);
      const tick=setInterval(()=>{
        if (!window.testCamera.active) return clearInterval(tick);
        camera.getContext('2d').fillRect(0,0,1,1);
      },80);
      return window.testCamera;
    }}});
    return frame(destination).toDataURL().split(',')[1];
  },destination);
  await scan.click();
  await page.waitForFunction(() => document.getElementById('chain-amount').value === '123');
  assert.equal(await page.inputValue('#chain-destination'), destination);
  assert.equal(await page.isChecked('#chain-max'),false);
  assert.equal(await page.evaluate(()=>window.testCamera.active),false);
  await page.evaluate(()=>{navigator.mediaDevices.getUserMedia=async()=>{throw Error('denied');};});
  await scan.click();
  await page.locator('#scanner-progress').filter({hasText:'Camera unavailable'}).waitFor();
  await capture('scan-image');
  await page.setInputFiles('#payment-image',{name:'address.png',mimeType:'image/png',buffer:Buffer.from(image,'base64')});
  await page.locator('#qr-scanner').waitFor({state:'hidden'});
  assert.equal(await page.inputValue('#chain-amount'),'');
  // Invalid payment data and an old callback must leave the draft intact.
  await page.evaluate(() => { PaperclipAccounts.scanPayment = callback => { window.readPayment = callback; }; });
  await scan.click();
  for(const invalid of ['https://wallet.test','lightning:lnbc1testtest12345','bitcoin:'+destination+'?amount=1&amount=2','bitcoin:'+destination+'?amount=0.000000001']) {
    assert(await page.evaluate(value=>{try{readPayment(value);return false;}catch{return true;}},invalid));
  }
  await page.fill('#chain-amount','42');
  assert(await page.evaluate(value=>{try{readPayment(value);return false;}catch{return true;}},destination));
  assert.equal(await page.inputValue('#chain-amount'),'42');
}

async function check(browser, platform, width) {
  const page = await browser.newPage({viewport:{width,height:900},reducedMotion:'reduce'});
  page.setDefaultTimeout(7000);
  const errors = [], writes = [];
  let wrongInputs = false, invalid = false, extra = [], prices = 0;
  const mainnet = width !== 390;
  page.on('pageerror',error => errors.push(error.message));
  await page.route('**/*', async route => {
    const url = new URL(route.request().url());
    if (url.hostname !== 'wallet.test') return route.abort();
    if (url.pathname.startsWith('/api/')) {
      if (url.pathname === '/api/v1/onchain/send/prepare') {
        const draft = route.request().postDataJSON();
        assert.deepEqual(draft.inputs,[coins[0].outpoint,coins[3].outpoint]);
        const amount_sat = draft.send_max ? values[0]+values[3]-100 : draft.amount_sat;
        return route.fulfill({json:{...draft,inputs:wrongInputs?[coins[0].outpoint,coins[1].outpoint]:draft.inputs.slice().reverse(),
          request_id:digest('review'),amount_sat,fee_sat:100,total_sat:amount_sat+100}});
      }
      if (route.request().method() !== 'GET') writes.push(url.pathname);
      if (url.pathname === '/api/xbt-usd') {
        prices++;
        const age = width===320 ? 86400001 : width===840 ? 3600000 : 0;
        return route.fulfill({json:{price:1000,updated:Date.now()-age}});
      }
      const responses = {
        '/api/ui-platform':{platform},
        '/api/profiles':{version:1,profiles:[]},
        '/api/v1/hardware/accounts':{accounts:[{id:'a'.repeat(64),label:'Savings',kind:'hardware'},{id:'b'.repeat(64),label:'Watch account',kind:'watch'}]},
        '/api/v1/wallet':{fingerprint:'fixture'},
        '/api/v1/wallet/identity':{network:mainnet?'bitcoin':'regtest',exit_profile:2,lightning_enabled:true,lightning_debit_limit:true},
        '/api/v1/wallet/balance':{spendable_sat:68000},
        '/api/v1/onchain/balance':{confirmed_sat:2311500,immature_sat:185000,reward_wait:{first_blocks:25822,last_blocks:25822,extended_sat:185000},trusted_pending_sat:0,untrusted_pending_sat:24050},
        '/api/v1/bitcoin/tip':{tip_height:986533},
        '/api/v1/onchain/inventory':{coins:invalid ? [coins[0],coins[0]] : coins, addresses:[...addresses,...extra]},
        '/api/v1/onchain/transactions':transactions
      };
      return route.fulfill({json:responses[url.pathname] || []});
    }
    const file = path.join(__dirname,'../web',url.pathname === '/' ? 'index.html' : url.pathname);
    return route.fulfill({body:fs.readFileSync(file),contentType:headers[path.extname(file)]});
  });
  async function capture(name) {
    assert(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth), name+' overflows at '+width);
    if (process.env.SCREENSHOT_DIR) {
      await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR, name+'-'+width+'.png'),fullPage:!name.startsWith('coin-') || name==='coin-send'});
    }
  }
  await page.goto('https://wallet.test/');
  if (platform !== 'standalone') await page.locator('#login-instructions').filter({hasText:platform==='startos'?'StartOS':'Umbrel'}).waitFor();
  await capture('login-'+platform);
  await page.locator('#token').fill('fixture-only');
  await page.getByRole('button',{name:'Unlock wallet'}).click();
  await page.locator('#chain-balance').filter({hasText:'2,311,500'}).waitFor();
  await page.locator('.ledger-row').last().waitFor();
  assert.match(await page.locator('#pending-balance').innerText(), /24,050 sats pending/);
  assert.equal(await page.locator('.ledger-row').count(),3);
  assert.match(await page.locator('.ledger-row').first().innerText(), /Unconfirmed/);
  assert.match(await page.locator('.ark-strip').innerText(),/Experimental/);
  assert((await page.locator('#chain-balance').boundingBox()).y < (await page.locator('#ark-balance').boundingBox()).y);
  assert.match(await page.locator('#chain-immature').innerText(), /185,000 sats in immature/);
  assert.match(await page.locator('#ledger-rows').innerText(), /Extended CBM/);
  assert.match(await page.locator('#chain-immature').innerText(), /Extended CBM .*25,822 blocks left .*179 days/);
  assert.match(await page.locator('#payment-immature').textContent(), /Extended CBM .*Excluded from sends and Send Max/);
  const usd=page.locator('.balance-card .usd-estimate:visible');
  if (width>=840) {
    await usd.waitFor();
    assert.equal(await usd.innerText(),width===840?'≈ $23.12 USD · 1h ago':'≈ $23.12 USD');
    assert.match(await page.locator('.ark-strip').innerText(),/\$0\.68 USD/);
  } else assert.equal(await usd.count(),0);
  await capture('wallet');
  await page.locator('[data-ledger=coins]').click();
  await page.locator('.inventory-row').first().waitFor();
  assert.equal(await page.locator('.inventory-row').count(),6);
  await capture('utxos');
  await page.click('#ledger-choose');
  const choices=page.locator('#coin-list input');
  await choices.first().waitFor();
  assert.equal(await page.locator('#coin-list input:disabled').count(),2);
  assert(await page.locator('#coin-apply').isDisabled());
  await choices.first().check();
  await page.fill('#coin-search',coins[3].outpoint);
  await choices.first().check();
  await page.fill('#coin-search','');
  assert.match(await page.innerText('#coin-total'),/2 coins · 1,460,500 sats/);
  await capture('coin-selection');
  await page.click('#coin-apply');
  await page.fill('#chain-amount','120000');
  await page.fill('#chain-destination',addresses[1].address);
  await capture('coin-send');
  const review=page.getByRole('button',{name:'Review on-chain payment'});
  wrongInputs=true;
  await review.click();
  await page.locator('#status').filter({hasText:'Could not verify the selected coins'}).waitFor();
  assert(await page.locator('.review-sheet').isHidden());
  wrongInputs=false;
  await review.click();
  await page.locator('.review-sheet').waitFor();
  assert.match(await page.innerText('.review-content'),/1,340,400 sats/);
  await capture('coin-review');
  await page.click('.review-sheet .review-actions .secondary');
  await page.check('#chain-max');
  await review.click();
  await page.locator('.review-sheet').waitFor();
  assert.match(await page.innerText('.review-content'),/1,460,400 sats/);
  await capture('coin-max');
  await page.click('.review-sheet .review-actions .secondary');
  await page.click('#chain-choose');
  await page.click('#coin-auto');
  assert.equal(await page.innerText('#chain-coins'),'Automatic');
  await page.uncheck('#chain-max');
  await page.fill('#chain-amount','');await page.fill('#chain-destination','');
  await page.click('.view-nav [data-view=overview]');
  await page.click('[data-ledger=coins]');
  await page.locator('.inventory-row').first().waitFor();
  await page.selectOption('#ledger-filter','Immature');
  assert.equal(await page.locator('.inventory-row').count(),1);
  await page.locator('.inventory-row summary').click();
  assert.match(await page.locator('.inventory-row').innerText(),/25,822 blocks left/);
  assert.match(await page.locator('.inventory-row').innerText(),/until block 1,012,356/);
  await capture('maturity');
  await page.selectOption('#ledger-filter','Pending');
  assert.equal(await page.locator('.inventory-row').count(),1);
  await page.locator('.inventory-row summary').click();
  assert.match(await page.locator('.inventory-row').innerText(),new RegExp(coins[5].outpoint));
  await page.locator('[data-ledger=addresses]').click();
  await page.locator('.inventory-row').first().waitFor();
  await page.fill('#ledger-search',addresses[2].address);
  assert.equal(await page.locator('.inventory-row').count(),1);
  assert.match(await page.locator('.inventory-row').first().innerText(), /185,000 sats under Extended CBM/);
  await page.fill('#ledger-search','');
  await page.locator('.inventory-row summary').first().click();
  await capture('addresses');
  extra = Array.from({length:6},(_,i)=>({index:i+6,branch:'receive',used:false,address:'bcrt1q'+digest(i+6).slice(0,38)}));
  await page.locator('[data-ledger=addresses]').click();
  await page.locator('#ledger-next').click();
  assert.equal(await page.locator('.inventory-row').count(),2);
  await page.selectOption('#ledger-filter','No activity');
  assert.equal(await page.locator('.inventory-row').count(),6);
  await page.selectOption('#ledger-filter','Used');
  await page.selectOption('#ledger-sort','large');
  assert.match(await page.locator('.inventory-row').first().innerText(),/1,340,500/);
  invalid = true;
  await page.locator('[data-ledger=coins]').click();
  await page.locator('#ledger-summary').filter({hasText:'unavailable'}).waitFor();
  assert.equal(await page.locator('.inventory-row').count(),0);
  for (const view of ['onchain-send','onchain-receive','lightning','settings','activity']) {
    await page.locator((view.startsWith('onchain') ? '.home' : '.view-nav')+' [data-view="'+view+'"]').click();
    if (view === 'activity') await page.locator('.activity-row').first().waitFor();
    await capture(view);
    if (view === 'onchain-send') {
      const input = await page.locator('#chain-destination').boundingBox();
      const scan = await page.locator('.scan-payment[aria-controls=chain-destination]').boundingBox();
      assert(scan.y >= input.y && scan.y+scan.height <= input.y+input.height &&
        scan.x >= input.x && scan.x+scan.width <= input.x+input.width,JSON.stringify({width,input,scan}));
      if (width === 390) await scanPayment(page,capture);
    }
    await page.locator('.view-nav [data-view=overview]').click();
  }
  invalid = false;
  await page.locator('.home [data-view=onchain]').click();
  assert(await page.locator('#chain-send').isHidden());
  assert(await page.locator('#deposit').isHidden());
  assert(await page.locator('#onchain-message').isHidden());
  await page.locator('.chain-shortcuts [data-view=onchain-send]').click();
  await page.locator('[data-screen=onchain-send] [data-back]').click();
  await page.locator('.chain-shortcuts [data-view=onchain-message]').click();
  assert(await page.locator('#onchain-message').isVisible());
  await capture('onchain-message');
  await page.locator('.message-card [data-back]').click();
  await page.locator('[data-open-ledger=coins]').click();
  await page.locator('.inventory-row').first().waitFor();
  assert.equal(await page.locator('[data-ledger=coins]').getAttribute('aria-pressed'),'true');
  for (const view of ['onchain','ark-send','ark-receive','ark-lightning','node','bridge','bridge-send','bridge-reusable','health','wallets','recovery']) {
    await page.evaluate(view => PaperclipNavigation.show(view),view);
    await page.locator('#view-title').waitFor();
    await capture(view);
  }
  await page.locator('#lock').click();
  await page.locator('#login').waitFor();
  assert.equal(prices,mainnet?1:0);
  assert.equal(await page.locator('.usd-estimate').count(),0);
  assert.equal(await page.locator('#ledger-rows').textContent(),'');
  assert.deepEqual(writes,[]);
  assert.deepEqual(errors,[]);
  await page.close();
  console.log('PASS',platform,width);
}

(async () => {
  const browser = await chromium.launch({headless:true,...(process.env.BROWSER_CHANNEL ? {channel:process.env.BROWSER_CHANNEL} : {})});
  try {
    for (const [platform,width] of [['startos',1440],['umbrel',840],['standalone',390],['startos',320]]) {
      await check(browser,platform,width);
    }
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode=1; });
