import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800}})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const results=await page.evaluate(()=>{
  qa.start(99);const g=qa.state().game
  const locked=g.sands.slice(1),before=locked.map(s=>s.grain.slice()),mass=locked.map(s=>s.remaining.slice())
  qa.turn(Math.PI*.7);qa.advance(80);qa.frame()
  const moved=locked.map((s,j)=>s.grain.some((v,i)=>v!==before[j][i]))
  const after=locked.map(s=>s.remaining.slice())
  const preserved=g.sands[1]
  g.left.fill(0);qa.advance(1)
  const same=g.sand===preserved
  return {moved,mass,after,same,layer:g.layer}
 })
 assert.deepEqual(results.moved,[true,true]);assert.deepEqual(results.mass,results.after)
 assert.equal(results.same,true);assert.equal(results.layer,1)
 await page.evaluate(()=>{qa.start(99);for(let i=0;i<3;i++)qa.move(false,i);qa.advance(45);qa.turn(.6);qa.advance(30);qa.frame()})
 await page.screenshot({path:'/tmp/inner-sand.png'})
 assert.deepEqual(errors,[])
 console.log(results)
}finally{await browser.close();await server.close()}
