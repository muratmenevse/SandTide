import assert from 'node:assert/strict'
import {chromium} from 'playwright-core'
import {createServer} from 'vite'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen();const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage();await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 const result=await page.evaluate(()=>{
  qa.start(0);const g=qa.state().game
  for(let n=0;n<600;n++){
   if(g.status!=='playing')break
   const needed=g.ring.split('').filter((c,i)=>g.left[i]>0)
   const sources=[g.tray,g.incoming]
   for(let stage=0;stage<2;stage++)for(let i=0;i<sources[stage].length;i++){
    const b=sources[stage][i]
    if(b&&needed.includes(b.color)&&g.occupied<5)qa.move(stage===0,i)
   }
   for(let f=0;f<120;f++){qa.turn(.01);qa.advance(1)}
  }
  return {remainingCells:g.sand.order.map(list=>list.filter(i=>g.sand.grain[i]).map(i=>[Math.hypot((i%168-83.5)*1.55,(Math.floor(i/168)-83.5)*1.55).toFixed(1),i])),status:g.status,cleared:g.cleared,total:g.total,layer:g.layer,staging:g.tray.filter(Boolean).length,ring:g.ring,left:g.left,belt:g.belt.map(b=>b&&[b.color,b.fill,b.charge,b.sector]),incoming:g.incoming.map(b=>b?.color),tray:g.tray.map(b=>b&&[b.color,b.charge,b.fill,b.sector,b.targetLayer,b.targetSector]),batch:g.batch}
 })
 assert.equal(result.status,'won')
 console.log({status:result.status,cleared:result.cleared,total:result.total})
}finally{await browser.close();await server.close()}
