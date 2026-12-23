import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import {writeFileSync} from 'node:fs'
import {spawn,execFileSync} from 'node:child_process'
import {once} from 'node:events'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}})
await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800},hasTouch:true})
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 await page.addInitScript(()=>{
  window.vibrations=[]
  Object.defineProperty(navigator,'vibrate',{value:p=>vibrations.push(p)})
 })
 await page.goto(server.resolvedUrls.local[0]+'?qa')
 await page.waitForFunction(()=>window.qa)
 await page.screenshot({path:'/tmp/game.png'})
 const name=process.argv[2]
 if(name&&!/^[a-zA-Z0-9_-]+$/.test(name))throw Error('Invalid recording name')
 const encoder=name&&spawn('ffmpeg',['-loglevel','error','-y','-f','image2pipe','-framerate','30','-i','-','-pix_fmt','yuv420p','-c:v','libx264','-crf','17','/tmp/sand-silent.mp4'],{stdio:['pipe','inherit','inherit']})
 for(let i=0;i<660;i+=2){
  const jpg=await page.evaluate(([i,record])=>{
   for(let j=i;j<i+2;j++){
    if([0,24,48,224,250,278].includes(j)){
     const g=qa.state().game
     qa.move(false,g.incoming.findIndex(Boolean))
    }
    if([69,94,118,300,325,350].includes(j))qa.move(true,qa.state().game.tray.findIndex(Boolean))
    if(j>150&&j<220)qa.turn(.015)
    qa.frame()
   }
   if(record){
    const canvas=document.querySelector('canvas')
    return canvas.toDataURL('image/jpeg',.94).split(',')[1]
   }
  },[i,!!encoder])
  if(i===156)await page.screenshot({path:"/tmp/orbit.png"})
  if(encoder&&!encoder.stdin.write(Buffer.from(jpg,'base64')))await once(encoder.stdin,'drain')
 }
 if(encoder){encoder.stdin.end();assert.equal((await once(encoder,'close'))[0],0)}
 const state=await page.evaluate(()=>{
  const g=qa.state().game
  for(let tick=0;tick<240&&g.status==='playing';tick++){
   for(const stage of [true,false]){
    const i=(stage?g.tray:g.incoming).findIndex(Boolean)
    if(i>=0)qa.move(stage,i)
   }
   qa.advance(30)
  }
  return {status:g.status,cleared:g.cleared,total:g.total,t:qa.state().t}
 })
 assert.equal(state.status,'won')
 assert.equal(state.cleared,state.total)
 const audio=Buffer.from(await page.evaluate(()=>qa.audio()),'base64')
 assert.ok(audio.some(v=>v!==0))
 assert.ok(await page.evaluate(()=>vibrations.some(Array.isArray)))
 if(name){
  writeFileSync('/tmp/sand-audio.raw',audio)
  execFileSync('ffmpeg',['-loglevel','error','-y','-i','/tmp/sand-silent.mp4','-f','f32le','-ar','48000','-ac','1','-i','/tmp/sand-audio.raw','-c:v','copy','-c:a','aac','-movflags','+faststart','qa/'+name+'.mp4'])
 }
 if(name)writeFileSync('qa/'+name+'.json',JSON.stringify(state.t,null,2))
 await page.reload()
 await page.waitForFunction(()=>window.qa)
 await page.touchscreen.tap(220,703)
 const placed=await page.evaluate(()=>{
  qa.advance(40)
  const g=qa.state().game
  return {occupied:g.occupied,layer:g.layer,orbit:g.orbit}
 })
 assert.equal(placed.occupied,1)
 assert.equal(placed.layer,0)
 assert.ok(placed.orbit>0)
 const overflow=await page.evaluate(()=>{
  qa.start(-1,{name:'Overflow',rings:['P','GGG'],waves:['GGG','GGG','PP']})
  const g=qa.state().game
  const states=[]
  for(let j=0;j<6;j++){
   if(!qa.move(false,g.incoming.findIndex(Boolean)))throw Error('Delivery failed')
   qa.advance(900)
   if(j>=4)states.push([g.status,g.tray.filter(Boolean).length])
  }
  return states
 })
 assert.deepEqual(overflow,[['playing',5],['jam',5]])
 await page.reload()
 await page.waitForFunction(()=>window.qa)
 await page.touchscreen.tap(401,31)
 await page.getByText('Level designer').click()
 await page.fill('#rings','P MMMMMMMM')
 await page.click('#apply')
 assert.ok(await page.textContent('#error'))
 await page.fill('#rings','P MMMM MMMM')
 await page.fill('#waves','MMM MMM MM P')
 await page.click('#apply')
 assert.match(await page.textContent('#error'),/two matching bottles/)
 await page.fill('#rings','P M')
 await page.fill('#waves','MM PP')
 await page.click('#apply')
 await page.touchscreen.tap(401,31)
 await page.uncheck('#sound')
 await page.uncheck('#touch')
 await page.click('#resume')
 const result=await page.evaluate(async()=>{
  vibrations.length=0
  const g=qa.state().game
  qa.move(false,0);qa.move(false,2);qa.advance(900)
  const waiting=g.cleared
  for(let i=0;i<120&&g.status==='playing';i++){
   for(const stage of [true,false]){
    const src=stage?g.tray:g.incoming
    const j=src.findIndex(b=>b?.color===g.ring)
    if(j>=0)qa.move(stage,j)
   }
   qa.advance(30)
  }
  const pcm=Uint8Array.from(atob(await qa.audio()),s=>s.charCodeAt(0))
  return [waiting,g.status,vibrations.length,new Float32Array(pcm.buffer).every(sample=>sample===0)]
 })
 assert.deepEqual(result,[0,'won',0,true])
 await page.goto(new URL('../Sand Tide.html',import.meta.url).href)
 await page.mouse.click(112,703)
 await page.waitForTimeout(450)
 await page.mouse.click(401,31)
 await page.waitForSelector('dialog[open]',{timeout:3000})
 await page.click('#debug')
 await page.locator('#panel input').first().fill('0.33')
 await page.locator('#panel input').first().blur()
 assert.equal(await page.locator('#panel input').first().inputValue(),'0.33')
 await page.addInitScript(()=>{
  Object.defineProperty(window,'localStorage',{get(){throw new DOMException('Blocked','SecurityError')}})
 })
 await page.goto(server.resolvedUrls.local[0]+'?qa')
 await page.waitForFunction(()=>window.qa)
 await page.evaluate(()=>{
  window.dispatchEvent(new CustomEvent('sand-config',{detail:null}))
  qa.frame()
 })
 assert.deepEqual(errors,[])
 console.log('Verified win, audio, haptic pattern, blocked storage, direct delivery, staging overflow, editor, locked rings and both mute switches')
}finally{await browser.close();await server.close()}
