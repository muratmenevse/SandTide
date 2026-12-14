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
  qa.start(0);const g=qa.state().game,t=qa.state().t
  qa.move(false,0)
  const b=g.belt[0],sector=0
  // Pink sand is at the top. The first belt slot starts at the bottom.
  qa.advance(60)
  const distant=b.charge
  // Put the intake above pink sand and let gravity pack it against that wall.
  g.rotation=Math.PI
  qa.advance(60)
  const nearby=b.charge
  const paths=g.flights.map(f=>{
   const end=g.pos(f.index),start=Math.atan2(f.from.y-272,f.from.x-220),a=Math.atan2(end.y-272,end.x-220)
   return Math.abs(Math.atan2(Math.sin(a-start),Math.cos(a-start)))
  })
  qa.frame()
  return {distant,nearby,paths,speed:t.flow,flight:t.flightTime}
 })
 console.log(r)
 assert.equal(r.distant,50);assert.ok(r.nearby<50);assert.ok(r.paths.every(a=>a<.65))
 await page.screenshot({path:'/tmp/nearby.png'})
 const returned=await page.evaluate(()=>{
  const g=qa.state().game
  qa.advance(900)
  const i=g.tray.findIndex(Boolean)
  if(i<0)return {empty:true}
  const charge=g.tray[i].charge
  qa.move(true,i)
  return {charge,resent:g.belt.find(Boolean).charge}
 })
 if(!returned.empty)assert.equal(returned.charge,returned.resent)
 assert.deepEqual(errors,[])
 console.log('Verified distant pause, nearby collection, short paths and retained charge')
}finally{await browser.close();await server.close()}
