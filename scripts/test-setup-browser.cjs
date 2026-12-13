const {chromium}=require(process.env.PLAYWRIGHT_MODULE || 'playwright');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
(async()=>{
 const browser=await chromium.launch({headless:true,...(process.env.BROWSER_CHANNEL?{channel:process.env.BROWSER_CHANNEL}:{})});
 try {
  for(const width of [390,1280]) for(const source of [true,false,'umbrel','fulcrum','fulcrum-pruned','electrs','electrs-pruned']) {
   const umbrel = source === 'umbrel';
   const installed = source === true || umbrel;
   const apps = ['paulscode-fulcrum-pruned','paulscode-electrs-pruned','kilombino-electrs-pruned'];
   const checks = [];
   let node = {ready:false,state:'indexing',remaining:13240};
   const indexer = !umbrel && typeof source === 'string' ? source : undefined;
   const page=await browser.newPage({viewport:{width,height:1000}}),errors=[];
   if (installed) await page.clock.install();
   page.on('pageerror',e=>errors.push(e.message));
   await page.route('https://wallet.test/**',async route=>{
    const url=new URL(route.request().url());
    if(url.pathname.startsWith('/api/')) {
     assert.equal(route.request().method(),'GET','Setup inspection must not create a wallet or send payments');
     if (url.pathname === '/api/v1/wallet/platform-node' && url.search) {
       if(url.searchParams.get('check')==='installed')return route.fulfill({json:node});
       checks.push(url.searchParams.get('check'));
       return route.fulfill({json:{ready:checks.length > 1}});
     }
     const indexers = umbrel ? Object.fromEntries(apps.map(id=>[id,'tcp://'+id+'_server_1:50001'])) :
       indexer ? {[indexer]:'tcp://'+indexer+'.startos:50001'} : {};
     indexers.unrelated = 'tcp://other.test:50001';
     const value=url.pathname==='/api/v1/wallet'?{fingerprint:null}:url.pathname==='/api/config'?{arkServer:installed?'https://ark.paperclippool.xyz'+(umbrel?'/':''):'https://operator.example'}:url.pathname==='/api/v1/wallet/platform-node'?{available:umbrel,configured:installed,indexers,preferred:indexer}:url.pathname==='/api/v1/wallet/creation-options'?{version:1,methods:['system'],words:[24],dice_derivation:'paperclip-dice-v1'}:{};
     return route.fulfill({json:value});
    }
    const file=path.join(__dirname,'../web',url.pathname==='/'?'index.html':url.pathname.slice(1));
    return route.fulfill({body:fs.readFileSync(file),contentType:file.endsWith('.js')?'application/javascript':file.endsWith('.css')?'text/css':file.endsWith('.html')?'text/html':file.endsWith('.svg')?'image/svg+xml':'image/jpeg'});
   });
   await page.goto('https://wallet.test/');
   await page.locator('#token').fill('test-token');
   await page.getByRole('button',{name:'Unlock wallet',exact:true}).click();
   await page.locator('#setup').waitFor({state:'visible'});
   assert.equal(await page.locator('#setup-backend').inputValue(),indexer || (installed ? 'installed' : 'manual'));
   assert.equal(await page.locator('#setup-asp').inputValue(),installed?'https://ark.paperclip-xbt.xyz':'https://operator.example');
   assert.equal(await page.locator('#setup-backend [value=unrelated]').count(),0);
   if (umbrel) assert.equal(await page.evaluate(()=>setupChainSource()),'platform');
   if (installed) {
     const create=page.locator('#setup-create'), refresh=page.locator('#setup-node-refresh');
     const detail=page.locator('#setup-node-detail');
     await detail.filter({hasText:/13.240 blocks left/}).waitFor();
     assert(await create.isDisabled());
     if(process.env.SCREENSHOT_DIR)await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR,'knots-'+width+'.png'),fullPage:true});
     node={ready:false,state:'waiting_for_block'};
     await refresh.click();
     await detail.filter({hasText:'peer connections'}).waitFor();
     assert(await create.isDisabled());
     node={ready:false,state:'mismatch'};
     await refresh.click();
     await detail.filter({hasText:'XBT mainnet'}).waitFor();
     assert(await create.isDisabled());
     node={ready:true};
     await page.clock.fastForward(16000);
     await detail.filter({hasText:'up to date'}).waitFor();
     assert.equal(await page.locator('.review-sheet[open]').count(),0);
     await page.locator('#setup-ack').check();
     await create.click();
     await page.locator('.review-sheet[open]').waitFor();
     // A block arriving during review must not submit entropy to a stale backend.
     node={ready:false,state:'indexing',remaining:1};
     await page.getByRole('button',{name:'Confirm',exact:true}).click();
     await detail.filter({hasText:'1 block left.'}).waitFor();
     await page.locator('#status').filter({hasText:'No wallet was created'}).waitFor();
     assert(await create.isDisabled());
     await page.selectOption('#setup-backend','manual');
     assert(await create.isEnabled());
     assert(await page.locator('#setup-node-check').isHidden());
   }
   for (const id of (umbrel ? apps : indexer ? [indexer] : [])) {
     await page.selectOption('#setup-backend',id);
     assert.deepEqual(await page.evaluate(()=>setupChainSource()), {
       electrum:{url:'tcp://'+id+(umbrel ? '_server_1' : '.startos')+':50001',certificate_sha256:null,use_tor:false}
     });
     assert(await page.locator('#setup-network').isDisabled());
     assert(await page.locator('#setup-rpc').isHidden());
     assert(await page.locator('#setup-local-help').isVisible());
     assert.equal(checks.length,0);
     await assert.rejects(page.evaluate(id=>verifyLocalSource(id),id), /No wallet was created/);
     await page.evaluate(id=>verifyLocalSource(id),id);
     assert.deepEqual(checks.splice(0),[id,id]);
   }
   if(process.env.SCREENSHOT_DIR && (umbrel || indexer==='fulcrum')) await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR,'setup-'+source+'-'+width+'.png'),fullPage:true});
   await page.locator('#setup-asp').fill('https://custom.example');
   await page.locator('#setup-backend').selectOption('manual');
   assert.equal(await page.locator('#setup-asp').inputValue(),'https://custom.example');
   assert(await page.locator('#setup-rpc').isVisible());
   await page.locator('#setup-backend').selectOption('electrum');
   assert(await page.locator('#setup-rpc').isDisabled());
   assert(await page.locator('#setup-electrum').isVisible());
   await page.locator('#setup-electrum').fill('tcp://example.onion:50001');
   assert.deepEqual(await page.evaluate(()=>setupChainSource()),{electrum:{url:'tcp://example.onion:50001',certificate_sha256:null,use_tor:true}});
   await page.locator('#setup-electrum').fill('ssl://example.test:50002');
   assert.equal(await page.evaluate(()=>setupChainSource().electrum.use_tor),false);
   await page.locator('#setup-electrum-tor').check();
   assert.equal(await page.evaluate(()=>setupChainSource().electrum.use_tor),true);
   await page.locator('#setup-backend').selectOption('manual');
   assert(await page.locator('#setup-electrum').isDisabled());
   const checkbox=await page.locator('#setup-ack').boundingBox();
   assert(checkbox.width<=24 && checkbox.height<=24,'Checkbox must remain compact');
   const ack=await page.locator('.setup-ack').filter({has:page.locator('#setup-ack')}).boundingBox(),buttons=await page.locator('.setup-actions').boundingBox();
   assert(buttons.y>=ack.y+ack.height,'Buttons must be below acknowledgement');
   assert(!(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth)),'No horizontal overflow');
   assert.deepEqual(errors,[]);
   if(process.env.SCREENSHOT_DIR) await page.screenshot({path:path.join(process.env.SCREENSHOT_DIR,`setup-${width}-${installed}.png`),fullPage:true});
   await page.close();
  }
  console.log('PASS browser setup: mobile/desktop, installed/manual node, ASP default/edit retention, compact checkbox, separate actions, no overflow/errors');
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exit(1)});
