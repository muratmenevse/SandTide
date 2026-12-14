import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800}})
 const errors=[];page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 await page.evaluate(()=>{
  qa.start(-1,{name:'Curtain check',rings:['P','G'],waves:['G','P']})
  const g=qa.state().game;qa.move(false,1)
  const b=g.belt.find(Boolean)
  qa.advance(Math.floor((b.exitAt-g.clock-.45)*60));qa.frame()
 })
 await page.screenshot({path:'/tmp/curtain-fading.png'})
 const result=await page.evaluate(()=>{
  const g=qa.state().game,b=g.belt.find(Boolean)
  const fading=g.clock>b.exitAt-qa.state().t.exitFade
  qa.advance(70);qa.frame()
  return {fading,belt:g.occupied,tray:g.tray.filter(Boolean).length}
 })
 await page.screenshot({path:'/tmp/curtain-return.png'})
 assert.deepEqual(result,{fading:true,belt:0,tray:1});assert.deepEqual(errors,[])
 console.log(result)
}finally{await browser.close();await server.close()}
