const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const txid=require('node:crypto').createHash('sha256').update('Paperclip receipt fixture').digest('hex');
const destination='bc1p'+'syntheticaddress'.repeat(3)+'sample0000';
const quote={request_id:txid,destination,amount_sat:250000,fee_sat:326,total_sat:250326};

async function check(browser,width,network,outcome) {
  const page=await browser.newPage({viewport:{width,height:width<500?770:910},reducedMotion:'reduce'});
  page.setDefaultTimeout(10000);
  const errors=[],external=[];
  let sends=0,release;
  const hold=new Promise(resolve=>{release=resolve;});
  page.on('pageerror',error=>errors.push(error.message));
  await page.route('**/*',async route=>{
    const req=route.request(),url=new URL(req.url()),name=url.pathname.replace('/api/v1/','');
    if(url.hostname!=='wallet.test'){external.push(url.hostname);return route.abort();}
    if(!url.pathname.startsWith('/api/')){
      const file=path.join(__dirname,'../web',url.pathname==='/'?'index.html':url.pathname);
      return route.fulfill({body:fs.readFileSync(file),contentType:({'.js':'application/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml'})[path.extname(file)]});
    }
    const body=req.postDataJSON();
    if(name==='submissions'&&body){
      sends++;
      assert.equal(body.operation,'onchain/send/commit');
      assert.deepEqual(body.body,{request_id:txid,total_sat:quote.total_sat});
      await hold;
      const result={state:outcome==='uncertain'?'pending_broadcast':'submitted',txid:outcome==='mismatch'?'d'.repeat(64):txid};
      return route.fulfill({json:{id:body.id,operation:body.operation,state:'received',result}});
    }
    if(name==='submissions/ack')return route.fulfill({json:{id:body.id,acknowledged:true}});
    const data={
      '/api/xbt-usd':{price:2450,updated:Date.now()},
      wallet:{fingerprint:'synthetic'},'wallet/identity':{network,exit_profile:2,submission_journal:1},
      'hardware/accounts':{accounts:[]},submissions:{version:1,pending:[],recent:[]},
      'wallet/balance':{spendable_sat:0},'onchain/balance':{confirmed_sat:sends?2061174:2311500},
      'onchain/send/prepare':quote,'onchain/transactions':sends?[{txid,balance_change_sat:-quote.total_sat,confirmation:null,onchain_fee_sat:quote.fee_sat}]:[]
    };
    return route.fulfill({json:data[name]||[]});
  });
  await page.goto('http://wallet.test/');
  await page.fill('#token','fixture-only');
  await page.getByRole('button',{name:'Unlock wallet',exact:true}).click();
  await page.locator('.home [data-view=onchain-send]').click();
  await page.fill('#chain-destination',destination);
  await page.fill('#chain-amount','250000');
  async function capture(name) {
    if (process.env.SCREENSHOT_DIR && network==='bitcoin' && outcome==='sent') {
      await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR,name+'-'+width+'.png'),animations:'disabled'});
    }
  }
  await page.locator('#chain-amount').blur();
  await capture('send-entry');
  const review=page.getByRole('button',{name:'Review on-chain payment'});
  if(width===390){
    assert(await review.evaluate(button=>{
      const r=button.getBoundingClientRect();
      return button.contains(document.elementFromPoint(r.left+r.width/2,r.bottom-2));
    }),'The bottom navigation must not cover Review');
  }
  await review.click();
  await page.getByRole('button',{name:'Confirm',exact:true}).waitFor();
  await capture('send-review');
  await page.getByRole('button',{name:'Confirm',exact:true}).click();
  await page.locator('#chain-sending').waitFor();
  assert(await page.locator('#chain-send button:not([type])').isDisabled());
  assert(await page.locator('#submission-warning').isHidden());
  assert(await page.locator('#chain-send').evaluate(form=>form.inert));
  await capture('send-busy');
  release();
  const sent=outcome==='sent',link=page.locator('#transaction-result a');
  await page.locator('#transaction-result[open]').waitFor();
  assert.equal(await page.locator('#transaction-result').getAttribute('data-kind'),sent?'sent':'unknown');
  assert.match(await page.locator('#receipt-value').textContent(),/250,000 sats/);
  assert.match(await page.locator('#receipt-facts').textContent(),/250,326 sats/);
  assert.equal(await link.count(),sent&&network==='bitcoin'?1:0);
  if (sent) {
    assert.equal(await page.locator('#transaction-result-reference').textContent(),txid);
    if(network==='bitcoin'){
      assert.equal(await link.getAttribute('href'),'https://mempool.guide/tx/'+txid);
      assert.equal(await link.getAttribute('rel'),'noopener noreferrer');
      assert.equal(await link.getAttribute('referrerpolicy'),'no-referrer');
      assert.equal(await link.getAttribute('target'),'_blank');
    }
  }
  assert(await page.locator('#transaction-result').evaluate(d=>d.scrollWidth<=d.clientWidth));
  await page.mouse.move(1,1);
  if(process.env.SCREENSHOT_DIR)await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR,'receipt-'+outcome+'-'+width+'.png'),animations:'disabled'});
  if(sent){
    if(network==='bitcoin'){
      // Intercept the new tab at context level. No test txid leaves the browser.
      let requested,referrer;
      await page.context().route('**/*',route=>{
        requested=route.request().url();
        referrer=route.request().headers().referer;
        return route.fulfill({contentType:'text/html',body:'<!doctype html><title>Local explorer</title>'});
      });
      const popup=page.waitForEvent('popup');
      await link.click();
      const explorer=await popup;
      await explorer.waitForLoadState();
      assert.equal(requested,'https://mempool.guide/tx/'+txid);
      assert.equal(referrer,undefined);
      assert(await explorer.evaluate(()=>window.opener===null));
      await explorer.close();
      await page.context().unroute('**/*');
    }
    await page.getByRole('button',{name:'Copy transaction ID'}).click();
    assert.match(await page.locator('#receipt-links button').textContent(),/Copied/);
    if(width===1280){
      await page.locator('#transaction-result-activity').click();
      await page.locator('.activity-row details summary').first().click();
      assert.equal(await page.locator('.activity-row a').getAttribute('href'),'https://mempool.guide/tx/'+txid);
      await capture('activity-detail');
    }else{
      await page.locator('#transaction-result-done').click();
      await page.locator('.home').waitFor();
    }
  }else await page.locator('#transaction-result-done').click();
  await page.evaluate(id=>transactionResult('success','Payment succeeded','Synthetic Lightning payment',id),txid);
  assert.equal(await link.count(),0,'Lightning hashes are never explorer links');
  await page.locator('#transaction-result-done').click();
  await page.locator('#lock').click();
  assert.equal(await page.locator('#transaction-result a').count(),0);
  assert.equal(await page.locator('#receipt-facts').textContent(),'');
  assert.equal(sends,1);
  assert.deepEqual(external,[]);
  assert.deepEqual(errors,[]);
  console.log('PASS receipt, single send, privacy, clear on lock',width,network,outcome);
  await page.close();
}

(async()=>{
  const browser=await chromium.launch({headless:true,...(process.env.BROWSER_CHANNEL?{channel:process.env.BROWSER_CHANNEL}:{})});
  try {
    for (const [width,network,state] of [[1280,'bitcoin','sent'],[390,'bitcoin','sent'],[320,'bitcoin','uncertain'],[840,'regtest','sent'],[390,'bitcoin','mismatch']])
      await check(browser,width,network,state);
  } finally { await browser.close(); }
})().catch(error=>{console.error(error);process.exitCode=1;});
