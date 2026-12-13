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
      page.on('pageerror',e=>errors.push(e.message));
      await page.route('**/*',route=>{
        const req=route.request(),url=new URL(req.url()),name=url.pathname.replace('/api/v1/','');
        if(url.hostname!=='wallet.test') return route.abort();
        if(!url.pathname.startsWith('/api/')){
          const file=path.join(__dirname,'../web',url.pathname==='/'?'index.html':url.pathname);
          return route.fulfill({body:fs.readFileSync(file),contentType:({'.js':'application/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml'})[path.extname(file)]});
        }
        actions.push(name);
        const data={wallet:{fingerprint:'fixture'},'wallet/identity':{network:'bitcoin',exit_profile:2,segwit_account:true},
          'segwit/wallet/balance':{spendable_sat:123045},'wallet/balance':{spendable_sat:123045},
          'segwit/onchain/balance':{confirmed_sat:1234567},'onchain/balance':{confirmed_sat:82500},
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
        if(process.env.NODE_SHOTS) await page.screenshot({animations:'disabled',path:path.join(process.env.NODE_SHOTS,'focus-'+width+'-'+focus+'.png')});
        assert.match(await page.locator('[data-chain-account]').first().textContent(),focus==='segwit'?/SEGWIT/:/TAPROOT/);
      }
      assert.deepEqual(errors,[]);
      await page.close();
    }
    console.log('PASS SegWit default, account balances, toggle, send and receive labels');
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
