import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800}})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const result=await page.evaluate(()=>{
  qa.start(-1,{name:'Blue capacity',rings:['BBP'],waves:['B','B','P']})
  const g=qa.state().game
  qa.move(false,1)
  const b=g.belt.find(Boolean),slot=g.belt.indexOf(b)
  qa.advance(24)
  // Put the blue nozzle above a blue sector and isolate sparse grains at the wall.
  g.rotation=0;g.phases[slot]=-Math.PI/2-g.orbit
  const sand=g.sand
  sand.grain.fill(0)
  const keep=(sector,angle,r,count)=>{
   let found=sand.order[sector].filter(i=>{
    const x=(i%168-83.5)*1.55,y=(Math.floor(i/168)-83.5)*1.55
    return Math.hypot(x-r*Math.cos(angle),y-r*Math.sin(angle))<9
   }).slice(0,count)
   for(const i of found)sand.grain[i]=100
   sand.remaining[sector]=found.length
   g.left[sector]=found.length/sand.initial[sector]
   return found.length
  }
  const first=keep(0,-Math.PI/2,91,8),second=keep(1,Math.PI/6,113,8)
  sand.remaining[2]=0;g.left[2]=0
  b.quota=7;b.charge=7;b.launched=0;b.fill=43
  g.sand.step=()=>{} // Test pickup geometry without pile movement.
  qa.advance(95)
  const firstCollected=sand.remaining[0]===0,stillCapacity=b.charge>0
  const before=b.charge
  g.phases[slot]=Math.PI/6-g.orbit
  qa.advance(120)
  return {first,second,firstCollected,stillCapacity,before,after:b.charge,secondRemaining:sand.remaining[1],status:g.status}
 })
 assert.ok(result.first>0&&result.second>0)
 assert.ok(result.firstCollected&&result.stillCapacity)
 assert.ok(result.after<result.before);assert.equal(result.secondRemaining,0)
 assert.equal(result.status,'won');assert.deepEqual(errors,[])
 console.log(result)
}finally{await browser.close();await server.close()}
