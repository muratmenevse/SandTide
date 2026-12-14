import {chromium} from 'playwright-core'
import {createServer} from 'vite'
import {spawn} from 'node:child_process'
import {once} from 'node:events'
import assert from 'node:assert/strict'
const server=await createServer({server:{host:'127.0.0.1'}})
await server.listen()
const browser=await chromium.launch({channel:'chrome'})
try{
 const page=await browser.newPage({viewport:{width:440,height:800},hasTouch:true})
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 await page.goto(server.resolvedUrls.local[0]+'?qa')
 await page.waitForFunction(()=>window.qa)
 await page.screenshot({path:'/tmp/vacstart.png'})
 await page.touchscreen.tap(112,703)
 await page.touchscreen.tap(220,703)
 await page.evaluate(()=>{qa.advance(65);qa.frame()})
 await page.screenshot({path:'/tmp/vacplay.png'})
 const result=await page.evaluate(()=>{
  const g=qa.state().game
  const before=g.sand.remaining.slice()
  qa.advance(200)
  const after=g.sand.remaining.slice()
  const slots=g.occupied
  const tray=g.tray.filter(Boolean).length
  const old=g.sand.grain.slice()
  qa.turn(Math.PI/2);qa.advance(80)
  const moved=old.some((v,i)=>g.sand.grain[i]!==v)
  for(let j=0;j<6;j++){
   for(let i=0;i<3;i++)if(g.incoming[i])qa.move(false,i)
   qa.advance(310)
  }
  return {slots,tray,before,after,moved,status:g.status}
 })
 console.log(result)
 assert.equal(result.status,'won')
 assert.ok(result.moved&&result.slots===0&&result.tray===0)
 if(process.argv.includes('--record')){
  const encoder=spawn('ffmpeg',['-loglevel','error','-y','-f','image2pipe','-framerate','30','-i','-','-pix_fmt','yuv420p','-c:v','libx264','-crf','16','qa/vacuum.mp4'],{stdio:['pipe','inherit','inherit']})
  for(let i=0;i<180;i++){
   const data=await page.evaluate(i=>{
    if(!i)qa.start(0)
    if(i===8||i===28||i===50)qa.move(false,(i===8?0:i===28?1:2))
    if(i>65&&i<108)qa.turn(.038)
    if(i===110||i===132)qa.move(false,i===110?0:1)
    qa.frame();qa.frame()
    return document.querySelector('canvas').toDataURL('image/jpeg',.96).split(',')[1]
   },i)
   if(!encoder.stdin.write(Buffer.from(data,'base64')))await once(encoder.stdin,'drain')
  }
  encoder.stdin.end();assert.equal((await once(encoder,'close'))[0],0)
 }
 assert.deepEqual(errors,[])
}finally{await browser.close();await server.close()}
