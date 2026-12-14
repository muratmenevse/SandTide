import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage()
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const results=await page.evaluate(()=>{
  const results=[]
  for(const radius of [30,55,75,100,122]){
   qa.start(-1,{name:'Last blue grains',rings:['BP'],waves:['B','P']})
   const g=qa.state().game
   qa.move(false,1);qa.advance(24)
   const b=g.belt.find(Boolean),slot=g.belt.indexOf(b),s=g.sand
   s.step=()=>{};s.grain.fill(0)
   // One sparse group at each depth, all in the matching blue section.
   const cells=s.order[0].filter(i=>{
    const x=(i%168-83.5)*1.55,y=(Math.floor(i/168)-83.5)*1.55
    return Math.hypot(x,y+radius)<7
   }).slice(0,8)
   cells.forEach(i=>s.grain[i]=120)
   s.remaining[0]=cells.length;s.remaining[1]=0;g.left=[cells.length/s.initial[0],0]
   b.quota=7;b.charge=7;b.launched=0
   g.phases[slot]=Math.PI/2-g.orbit
   qa.advance(30)
   const opposite=b.charge
   g.phases[slot]=-Math.PI/2-g.orbit
   qa.advance(120)
   results.push({radius,count:cells.length,opposite,remaining:s.remaining[0],status:g.status,capacity:b.charge})
  }
  return results
 })
 results.forEach(r=>{assert.ok(r.count>0);assert.equal(r.opposite,7);assert.equal(r.remaining,0);assert.equal(r.status,'won');assert.ok(r.capacity>0)})
 assert.deepEqual(errors,[])
 console.log(results)
}finally{await browser.close();await server.close()}
