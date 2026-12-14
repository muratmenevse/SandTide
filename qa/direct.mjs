import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800}})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const r=await page.evaluate(async()=>{
  qa.start(-1,{name:'Ride check',rings:['P','G'],waves:['G','G','P','P']})
  const g=qa.state().game
  qa.move(false,1)
  const b=g.belt.find(Boolean)
  const boardDelay=b.boardAt-g.clock,exitDelay=b.exitAt-g.clock
  qa.advance(24)
  const boarded=g.clock>=b.boardAt
  qa.advance(Math.ceil((b.exitAt-g.clock)*60)+18);qa.frame()
  const {track,channel}=await import('/src/transit.ts')
  const first=track(-1,0),last=track(-1,1),points=channel(-1)
  let largest=0,p=first
  for(let i=1;i<=60;i++){const q=track(-1,i/60);largest=Math.max(largest,Math.hypot(q.x-p.x,q.y-p.y));p=q}
  return {boardDelay,exitDelay,boarded,tray:g.tray.filter(Boolean).length,belt:g.occupied,first,last,points,largest}
 })
 assert.ok(r.boardDelay<.4&&r.boarded)
 assert.equal(r.tray,1);assert.equal(r.belt,0)
 assert.deepEqual(r.first,r.points[0]);assert.deepEqual(r.last,r.points[3]);assert.ok(r.largest<3)
 await page.screenshot({path:'/tmp/out-riding.png'})
 assert.deepEqual(errors,[])
 console.log({boardDelay:r.boardDelay,exitDelay:r.exitDelay,largestPathStep:r.largest})
}finally{await browser.close();await server.close()}
