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
  qa.start(-1,{name:'Gate check',rings:['P','G'],waves:['G','G','P','P']})
  const g=qa.state().game,t=qa.state().t
  qa.move(false,1)
  const b=g.belt.find(Boolean),i=g.belt.indexOf(b)
  qa.advance(Math.floor((b.boardAt-.6)*60))
  qa.frame()
  const waiting=b.fill
  const before=g.pos(i)
  qa.advance(38)
  const boarding=g.pos(i)
  qa.frame()
  return {waiting,boarding,speed:t.beltSpeed,pulse:t.suctionHz,flight:t.flightTime}
 })
 assert.equal(r.waiting,0)
 assert.ok(Math.hypot(r.boarding.x-310,r.boarding.y-(272+Math.sin(Math.PI/3)*180))<5)
 await page.screenshot({path:'/tmp/boarding.png'})
 const exit=await page.evaluate(()=>{
  const g=qa.state().game,b=g.belt.find(Boolean)
  qa.advance(Math.ceil((b.exitAt-g.clock)*60)+6);qa.frame()
  return {belt:g.occupied,staging:g.tray.filter(Boolean).length,from:g.tray.find(Boolean)?.from}
 })
 assert.equal(exit.belt,0);assert.equal(exit.staging,1)
 assert.ok(Math.abs(exit.from.x-130)<.01)
 await page.screenshot({path:'/tmp/returning.png'})
 assert.deepEqual(errors,[])
 console.log({r,exit})
}finally{await browser.close();await server.close()}
