import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800}})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const r=await page.evaluate(()=>{
  qa.start(-1,{name:'After OUT',rings:['P','GGG'],waves:['GGG','PPP']})
  const g=qa.state().game
  qa.move(false,0);qa.move(false,1);qa.move(false,2)
  qa.advance(24);qa.frame()
  const angles=g.belt.flatMap((b,i)=>b?[(Math.atan2(g.pos(i).y-272,g.pos(i).x-220)+Math.PI*2)%(Math.PI*2)]:[])
  const exitDelay=g.belt.find(Boolean).exitAt-g.clock
  return {angles,exitDelay,count:g.occupied}
 })
 assert.equal(r.count,3)
 for(const a of r.angles)assert.ok(a>2*Math.PI/3)
 for(let i=0;i<r.angles.length;i++)for(let j=i+1;j<r.angles.length;j++)assert.ok(Math.abs(r.angles[i]-r.angles[j])>=.49)
 assert.ok(r.exitDelay>12)
 await page.screenshot({path:'/tmp/after-out.png'})
 const returned=await page.evaluate(()=>{
  const g=qa.state().game
  qa.advance(Math.ceil((Math.max(...g.belt.filter(Boolean).map(b=>b.exitAt))-g.clock)*60)+90)
  return {belt:g.occupied,tray:g.tray.filter(Boolean).length}
 })
 assert.deepEqual(returned,{belt:0,tray:3});assert.deepEqual(errors,[])
 console.log({r,returned})
}finally{await browser.close();await server.close()}
