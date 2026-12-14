import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800},hasTouch:true})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const counts=await page.evaluate(()=>{
  qa.start(-1,{name:'Airport trays',rings:['P','GGG'],waves:['GGG','PPP']})
  const g=qa.state().game,initial=g.availableTrays
  for(let i=0;i<3;i++)qa.move(false,i)
  qa.advance(30);qa.frame()
  return {initial,used:g.occupied,available:g.availableTrays}
 })
 assert.deepEqual(counts,{initial:5,used:3,available:2})
 await page.screenshot({path:'/tmp/trays-belt.png'})
 const returned=await page.evaluate(()=>{
  const g=qa.state().game
  const end=Math.max(...g.belt.filter(Boolean).map(b=>b.exitAt))
  qa.advance(Math.ceil((end-g.clock)*60)+110);qa.frame()
  return {staging:g.tray.filter(Boolean).length,available:g.availableTrays}
 })
 assert.deepEqual(returned,{staging:3,available:5})
 await page.screenshot({path:'/tmp/trays-returned.png'})
 await page.touchscreen.tap(62,572)
 const resent=await page.evaluate(()=>({available:qa.state().game.availableTrays,used:qa.state().game.occupied}))
 assert.deepEqual(resent,{available:4,used:1});assert.deepEqual(errors,[])
 const empty=await page.evaluate(()=>{
  qa.start(-1,{name:'Empty rack',rings:['P','GGG'],waves:['GGG','GGG']})
  for(let i=0;i<3;i++)qa.move(false,i)
  qa.advance(65)
  for(let i=0;i<2;i++)qa.move(false,i)
  qa.advance(45);qa.frame()
  return qa.state().game.availableTrays
 })
 assert.equal(empty,0)
 await page.screenshot({path:'/tmp/trays-empty.png'})
 console.log({counts,returned,resent})
}finally{await browser.close();await server.close()}
