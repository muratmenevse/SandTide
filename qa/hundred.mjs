import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}});await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage();await page.goto(server.resolvedUrls.local[0]+'?qa');await page.waitForFunction(()=>window.qa)
 // Reserve bottles for their own layer, even when adjacent rings share a color.
 await page.evaluate(()=>{
  window.play=g=>{
   const active=new Set([...g.ring].filter((c,j)=>g.left[j]>0))
   const budget=g.level.rings.slice(0,g.layer+1).join('').length*2
   const delivered=g.level.waves.slice(0,g.batch+1).join('').length-g.incoming.filter(Boolean).length
   for(const stage of [true,false]){
    if(!stage&&delivered>=budget)break
    const src=stage?g.tray:g.incoming
    for(let j=0;j<src.length;j++)if(src[j]&&active.has(src[j].color)&&g.availableTrays>0)g.move(stage,j)
   }
  }
 })
 for(let batch=0;batch<100;batch+=10){
  const results=await page.evaluate(async start=>{
   const {Game}=await import('/src/game.ts')
   const {validate}=await import('/src/levels.ts')
   const results=[]
   for(let i=start;i<start+10;i++){
    const level=qa.levels[i];validate(level)
    const expected=i<5?2:i<25?3:4
    if(new Set(level.rings.join('')).size!==expected)throw Error('Color count '+(i+1))
    const g=new Game(level,()=>{})
    for(let tick=0;tick<15000&&g.status==='playing';tick++){
     // Check actual bottle, capacity, tray, delivery and unlock logic with a settled pile.
     g.sand.step=()=>{}
     if(tick%5===0){
      play(g)
     }
     g.step(.1)
    }
    if(g.status!=='won')throw Error('Level '+(i+1)+' '+g.status+' '+JSON.stringify(g.left))
    results.push(i+1)
   }
   return results
  },batch)
  console.log('Verified winning routes for levels '+results[0]+'–'+results.at(-1))
 }
 // Real grain simulation at the progression boundaries.
 for(const index of [0,4,5,24,25,99]){
  const r=await page.evaluate(index=>{
   qa.start(index);const g=qa.state().game
   for(let tick=0;tick<36000&&g.status==='playing';tick++){
    if(tick%30===0){
     play(g)
    }
    qa.turn(.006);qa.advance(1)
   }
   return {status:g.status,cleared:g.cleared,total:g.total,left:g.left,tray:g.tray.map(b=>b&&[b.color,b.charge]),incoming:g.incoming.map(b=>b?.color)}
  },index)
  assert.equal(r.status,'won','Real grains level '+(index+1)+' '+JSON.stringify(r))
  console.log('Real grain simulation passed level '+(index+1))
 }
}finally{await browser.close();await server.close()}
