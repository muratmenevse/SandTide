import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800},hasTouch:true})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 await page.screenshot({path:'/tmp/docks-empty.png'})
 const r=await page.evaluate(()=>{
  qa.start(-1,{name:'Holding circles',rings:['P','GGG'],waves:['GGG','PPP']})
  const g=qa.state().game
  for(let i=0;i<3;i++)qa.move(false,i)
  const end=Math.max(...g.belt.filter(Boolean).map(b=>b.exitAt))
  qa.advance(Math.ceil((end-g.clock)*60)+100);qa.frame()
  return {tray:g.tray.filter(Boolean).length,belt:g.occupied}
 })
 assert.deepEqual(r,{tray:3,belt:0})
 await page.screenshot({path:'/tmp/docks-used.png'})
 await page.touchscreen.tap(60,529)
 const sent=await page.evaluate(()=>qa.state().game)
 assert.equal(sent.tray.filter(Boolean).length,2);assert.equal(sent.occupied,undefined)
 assert.equal(sent.belt.filter(Boolean).length,1);assert.deepEqual(errors,[])
 console.log('Verified three occupied circles and touch resend from the new dock location')
}finally{await browser.close();await server.close()}
