import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800},hasTouch:true})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 await page.touchscreen.tap(112,703)
 let a=await page.evaluate(()=>{qa.advance(80);return qa.state().game})
 assert.equal(a.incoming[0],null);assert.ok(a.belt[0]);assert.equal(a.tray.filter(Boolean).length,0)
 assert.ok(a.belt[0].charge<a.belt[0].quota)
 a=await page.evaluate(()=>{qa.advance(500);return qa.state().game})
 assert.equal(a.belt[0],null);assert.equal(a.tray.filter(Boolean).length,1)
 assert.ok(a.tray[0].fill>0&&a.tray[0].fill<100)
 const before=a.tray[0].fill
 await page.touchscreen.tap(62,572)
 a=await page.evaluate(()=>{qa.advance(600);return qa.state().game})
 assert.ok(a.tray[0]?.fill>before||a.cleared>0)
 const loss=await page.evaluate(()=>{
  qa.start(-1,{name:'Overflow',rings:['P','GGGGG'],waves:['GGG','GGG']})
  const g=qa.state().game
  for(let n=0;n<5;n++){
   const i=g.incoming.findIndex(Boolean);if(i<0)throw Error('Delivery ended')
   qa.move(false,i);qa.advance(900)
  }
  return [g.status,g.tray.filter(Boolean).length]
 })
 assert.deepEqual(loss,['playing',5])
 const failed=await page.evaluate(()=>{
  const g=qa.state().game;qa.move(false,g.incoming.findIndex(Boolean));qa.advance(900)
  return [g.status,g.tray.filter(Boolean).length]
 })
 assert.deepEqual(failed,['jam',5])
 assert.deepEqual(errors,[])
 await page.screenshot({path:'/tmp/newgame.png'})
 console.log('Verified direct delivery, decrementing charge, return, replay and staging overflow')
}finally{await browser.close();await server.close()}
