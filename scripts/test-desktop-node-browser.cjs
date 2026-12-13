const {chromium}=require(process.env.PLAYWRIGHT_MODULE||'playwright');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');

(async()=>{
  const browser=await chromium.launch();
  try {
    for(const width of [390,1280]) {
      const page=await browser.newPage({viewport:{width,height:1000}});
      page.setDefaultTimeout(8000);
      const errors=[],actions=[];
      let pending=null, desktop=true;
      page.on('pageerror',e=>errors.push(e.message));
      await page.route('**/*',route=>{
        const req=route.request(),url=new URL(req.url()),name=url.pathname.replace('/api/v1/','');
        if(url.hostname!=='wallet.test') return route.abort();
        if(!url.pathname.startsWith('/api/')){
          const file=path.join(__dirname,'../web',url.pathname==='/'?'index.html':url.pathname);
          return route.fulfill({body:fs.readFileSync(file),contentType:({'.js':'application/javascript','.css':'text/css','.html':'text/html','.svg':'image/svg+xml'})[path.extname(file)]});
        }
        if(name==='desktop-node'){
          if(!desktop) return route.fulfill({status:404,json:{}});
          const body=req.postDataJSON();
          if(!body) return route.fulfill({json:{active:{kind:'electrum',endpoint:'ssl://fulcrum.example:50002'},network:'bitcoin',pending}});
          actions.push(body.action);
          if(body.action==='discard') pending=null;
          else if(body.kind==='rpc'){
            if(body.password!=='private-fixture') return route.fulfill({status:422,json:{message:'Check credentials.'}});
            if(body.action==='save') pending={kind:'rpc',endpoint:body.endpoint};
          } else assert.equal(body.tor,true);
          return route.fulfill({json:{height:140000}});
        }
        const data={wallet:{fingerprint:'fixture'},'wallet/identity':{network:'bitcoin',exit_profile:2},
          'wallet/balance':{spendable_sat:0},'onchain/balance':{confirmed_sat:0},'hardware/accounts':{accounts:[]}};
        return route.fulfill({json:data[name]||[]});
      });
      await page.goto('http://wallet.test/');
      await page.fill('#token','fixture');
      await page.getByRole('button',{name:'Unlock wallet',exact:true}).click();
      await page.click('.view-nav [data-view=settings]');
      await page.click('#chain-edit');
      await page.fill('#chain-endpoint','tcp://test.onion:50001');
      await page.click('#chain-test');
      await page.waitForSelector('#chain-save');
      await page.click('#chain-editor [value=rpc]');
      assert.equal(await page.isVisible('#chain-save'),false);
      await page.fill('#chain-endpoint','http://127.0.0.1:8332');
      await page.fill('#chain-user','paperclip');
      await page.fill('#chain-pass','wrong');
      await page.click('#chain-test');
      await page.locator('#chain-feedback').filter({hasText:'Check credentials'}).waitFor();
      assert.equal(await page.isVisible('#chain-save'),false);
      await page.fill('#chain-pass','private-fixture');
      await page.click('#chain-test');
      await page.waitForSelector('#chain-save');
      assert(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
      if(process.env.NODE_SHOTS) await page.locator('#chain-node').screenshot({path:path.join(process.env.NODE_SHOTS,'settings-'+width+'.png')});
      await page.click('#chain-save');
      await page.waitForSelector('#chain-discard');
      assert.equal(await page.inputValue('#chain-pass'),'');
      assert.match(await page.textContent('#chain-current'),/fulcrum/);
      await page.click('#chain-discard');
      await page.waitForSelector('#chain-edit');
      assert.deepEqual(actions,['test','test','test','save','discard']);
      assert(!await page.evaluate(()=>JSON.stringify([localStorage,sessionStorage]).includes('private-fixture')));
      desktop=false;
      await page.click('.view-nav [data-view=overview]');
      await page.click('.view-nav [data-view=settings]');
      assert.equal(await page.isVisible('#chain-node'),false);
      assert.deepEqual(errors,[]);
      await page.close();
    }
    console.log('PASS desktop node selection, Tor, failed test, retest, save, discard and host isolation');
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exit(1);});
