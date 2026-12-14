import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage();await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const result=await page.evaluate(()=>{
  const g=qa.state().game
  qa.move(false,0);qa.move(false,1)
  qa.advance(650)
  return {belt:g.belt.filter(Boolean).length,staging:g.tray.filter(Boolean).length,remaining:g.left.slice(0,2),cleared:g.cleared}
 })
 assert.equal(result.belt,0);assert.equal(result.staging,0)
 assert.ok(result.remaining.every(n=>n>0&&n<1));assert.equal(result.cleared,0)
 console.log(result)
}finally{await browser.close();await server.close()}
