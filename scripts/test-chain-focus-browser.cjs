const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');

(async()=>{
  const browser=await chromium.launch();
  try {
    for(const width of [390,1280]) {
      const page=await browser.newPage({viewport:{width,height:1000}});
      page.setDefaultTimeout(8000);
      const errors=[],actions=[];
      let first=true;
      const wait={first_blocks:25822,last_blocks:25822,extended_sat:185000};
      const immature={immature_sat:185000,reward_wait:wait};
      const mining={balance_change_sat:185000,txid:'a'.repeat(64),confirmation:{height:986436},
        immature:{extended:true,spend_height:1012356,blocks_remaining:25822}};
      page.on('pageerror',e=>errors.push(e.message));
      await page.route('**/*',route=>{
        const req=route.request(),url=new URL(req.url()),name=url.pathname.replace('/api/v1/','');
        if(url.hostname!=='wallet.test') return route.abort();
        if(!url.pathname.startsWith('/api/')){
          const file=path.join(__dirname,'../web',url.pathname==='/'?'index.html':url.pathname);
          return route.fulfill({body:fs.readFileSync(file),contentType:({'.js':'application/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml'})[path.extname(file)]});
        }
        actions.push(name);
        const data={
          'segwit/onchain/addresses/next':{address:'bc1qfixture'},'onchain/addresses/next':{address:'bc1pfixture'},
          wallet:{fingerprint:'fixture'},'wallet/identity':{network:'bitcoin',exit_profile:2,segwit_account:true},
          'segwit/wallet/balance':{spendable_sat:123045},'wallet/balance':{spendable_sat:123045},
          'segwit/onchain/balance':{confirmed_sat:1234567,...(width===1280?immature:{})},
          'onchain/balance':{confirmed_sat:82500,...(width===390?immature:{})},
          'segwit/onchain/transactions':width===1280?[mining]:[],
          'onchain/transactions':width===390?[mining]:[],
          'hardware/accounts':{accounts:[]},'segwit/hardware/accounts':{accounts:[]}};
        return route.fulfill({json:data[name]||[]});
      });
      await page.goto('http://wallet.test/');
      await page.fill('#token','fixture');
      await page.getByRole('button',{name:'Unlock wallet',exact:true}).click();
      for (const focus of ['segwit','taproot','segwit']) {
        if(!first) await page.click('[data-focus='+focus+']');
        await page.waitForSelector('[data-focus='+focus+'][aria-pressed=true]');
        first=false;
        const value=focus==='segwit'?'1,234,567':'82,500';
        await page.waitForFunction(v=>document.getElementById('chain-balance').textContent===v,value);
        assert.ok(await page.locator('#other-chain-balance').innerText().then(t=>t.includes(focus==='segwit'?'82,500':'1,234,567')));
        assert.ok(await page.evaluate(()=>document.body.scrollWidth<=innerWidth));
        const hasReward=(focus==='segwit')===(width===1280);
        await page.waitForFunction(locked=>locked?document.getElementById('ledger-rows').innerText.includes('Extended CBM'):
          document.getElementById('ledger-summary').innerText.includes('No on-chain activity'),hasReward);
        for(const id of ['chain-immature','payment-immature']){
          const text=await page.locator('#'+id).textContent();
          if(hasReward)assert.match(text,/Extended CBM .*25,822 blocks left/);
          else assert.equal(text,'');
        }
        if(process.env.NODE_SHOTS) await page.screenshot({animations:'disabled',path:path.join(process.env.NODE_SHOTS,'focus-'+width+'-'+focus+'.png')});
        assert.match(await page.locator('[data-chain-account]').first().textContent(),focus==='segwit'?/SEGWIT/:/TAPROOT/);
        await page.click('.home [data-view=onchain-send]');
        assert.equal(await page.inputValue('#chain-destination'),'');
        assert.equal(await page.inputValue('#chain-amount'),'');
        await page.fill('#chain-destination','fixture');
        await page.fill('#chain-amount','21000');
        await page.click('[data-screen=onchain-send] [data-back]');
        await page.click('.home [data-view=onchain-receive]');
        assert.match(await page.locator('[data-screen=onchain-receive] [data-chain-account]').innerText(),focus==='segwit'?/SEGWIT/:/TAPROOT/);
        assert.equal(await page.locator('#deposit-address').textContent(),'');
        assert.equal(await page.locator('[data-screen=onchain-receive] .receive-card').count(),0);
        await page.click('#deposit');
        const address=focus==='segwit'?'bc1qfixture':'bc1pfixture';
        await page.waitForFunction(expected=>document.getElementById('deposit-address').textContent===expected,address);
        assert.equal(await page.locator('[data-screen=onchain-receive] .receive-card').count(),1);
        await page.click('[data-screen=onchain-receive] [data-back]');
      }
      await page.evaluate(()=>{
        showRewards({immature_sat:150,reward_wait:{extended_sat:100,first_blocks:4,last_blocks:2880}},true);
      });
      assert.match(await page.locator('#cold-immature').textContent(),/100 sats under Extended CBM .*4–2,880 blocks left/);
      assert.match(await page.locator('#cold-send-immature').textContent(),/Excluded from sends/);
      await page.evaluate(()=>showRewards({immature_sat:50,reward_wait:{extended_sat:0,first_blocks:1,last_blocks:1}},true));
      assert.doesNotMatch(await page.locator('#cold-immature').textContent(),/Extended CBM/);
      assert.match(await page.locator('#cold-immature').textContent(),/1 block left/);
      await page.evaluate(()=>showRewards({immature_sat:0},true));
      assert.equal(await page.locator('#cold-send-immature').textContent(),'');
      assert.deepEqual(errors,[]);
      await page.close();
    }
    console.log('PASS SegWit default, account balances, toggle, cleared send drafts and account-specific receive QR and text');
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
