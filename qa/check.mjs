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
 const state=await page.evaluate(()=>qa.state())
 console.log(state.game.status,state.game.cleared)
 assert.equal(state.game.status,'won')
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
 const advance=async n=>page.evaluate(n=>{qa.advance(n);qa.frame();return qa.state().game},n)
 await page.touchscreen.tap(112,700)
 assert.equal((await advance(23)).tray[0].color,'P')
 await page.mouse.move(112,572);await page.mouse.down()
 await page.mouse.move(380,320,{steps:10});await page.mouse.up()
 const placed=await advance(40)
 assert.equal(placed.belt[4].color,'P')
 assert.equal(placed.layer,0)
 assert.ok(placed.orbit>0)
 const results=await page.evaluate(()=>qa.levels.map((level,n)=>{
  qa.start(n)
  const g=qa.state().game,route=qa.solve(level)
  if(!route)throw Error('No route for '+level.name)
  for(const step of route){
   const [action,c]=step.split(' '),send=action==='send'
   const i=(send?g.tray:g.incoming).findIndex(b=>b?.color===c)
   if(!qa.move(send,i))throw Error('Cannot '+step+' in '+level.name)
   if(send)qa.advance(500)
  }
  return [g.status,g.cleared,g.total,g.layer]
 }))
 console.log(results)
 results.forEach(([status,cleared,total])=>{assert.equal(status,'won');assert.equal(cleared,total)})
 const tests=await page.evaluate(()=>{
  function run(colors){
   qa.start(-1,{name:'QA',waves:[colors.slice(0,3),colors.slice(3)],rings:['P','MMBBB']})
   const g=qa.state().game
   for(let j=0;j<5;j++){
    qa.move(false,g.incoming.findIndex(Boolean))
    qa.move(true,0)
   }
   qa.advance(40)
   const first=g.status
   qa.advance(800)
   return [first,g.status,g.cleared]
  }
  return [run('MMBBB'),run('MMBBP')]
 })
 assert.deepEqual(tests,[['jam','jam',0],['playing','playing',5]])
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
 assert.match(await page.textContent('#error'),/jam/)
 await page.fill('#rings','P M')
 await page.fill('#waves','M P')
 await page.click('#apply')
 await page.touchscreen.tap(401,31)
 await page.uncheck('#sound')
 await page.uncheck('#touch')
 await page.click('#resume')
 const result=await page.evaluate(async()=>{
  vibrations.length=0
  qa.move(false,1);qa.move(true,0);qa.advance(300)
  const g=qa.state().game,waiting=g.cleared
  qa.move(false,1);qa.move(true,0);qa.advance(800)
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
 assert.deepEqual(errors,[])
 console.log('Verified win, audio, haptic pattern, untimed play, all levels, blocked belt, recoverable belt, editor, locked rings and both mute switches')
}finally{await browser.close();await server.close()}
