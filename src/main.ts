import {travel,ease,angleMix} from './transit'
import {Sound} from './feel/audio'
import {Haptics} from './feel/haptics'
import {t,configure,defaults} from './feel/tuning'
import {entryGate,exitGate,entryAngle,exitAngle,radius,Game,center,polar,progress,mix,row,tau,type Bottle,type Point,type Cue} from './game'
import {levels,validate,palette,type Level} from './levels'
const sound=new Sound(), haptics=new Haptics()
const canvas=document.querySelector('canvas')!, c=canvas.getContext('2d')!
c.scale(2,2)
const dialog=document.querySelector('dialog')!
const el=(id:string)=>document.getElementById(id) as HTMLInputElement
const pi=Math.PI,rad=pi/180,rand=()=>Math.random()-.5
// Storage can be unavailable in private contexts or when opening the standalone file.
function readSetting(key:string){
 try{return localStorage.getItem(key)}catch{return null}
}
function saveSetting(key:string,value:string){
 try{localStorage.setItem(key,value)}catch{/* Keep playing with in-memory settings. */}
}
let index=Number(readSetting('orbit-level'))||0
if(!levels[index])index=0
let game:Game, key=0, drag:number|undefined, shake=-2, intensity=1
let held:{i:number,stage:boolean,start:Point,pos:Point}|undefined
let message='',until=0
const trayReturns:{from:Point,at:number}[]=[]
const effects:{x:number,y:number,u:number,v:number,life:number,color:string,ttl:number,spark:boolean}[]=[]
function burst(p:Point,n:number,color:string,speed:number,ttl:number,spark=false){
 for(let i=0;i<n;i++){
  const a=Math.random()*tau,s=speed*(.4+Math.random()*.6)
  effects.push({...p,u:Math.cos(a)*s,v:Math.sin(a)*s-.32*speed,life:0,color,ttl,spark})
 }
}
function say(text:string){message=text;until=game.clock+1.6}
function cue(event:Cue,b?:Bottle,i=0){
 switch(event){
 case 'trayBack':trayReturns.push({from:game.pos(i),at:game.clock});break
 case 'empty':
  burst(game.pos(i),8,palette[b!.color],70,.25,true);sound.click(260);break
 case 'stage':case 'send':
  sound.click(event==='stage'?430:680);haptics.emit('rotateTick');until=0;break
 case 'blocked':
  say(game.availableTrays===0?'Wait for an empty tray to return.':'Choose an open belt slot.');break
 case 'land':
  sound.land(b!.fill/100)
  if(Math.random()<t.dust){
   const pos=game.pos(i)
   burst(polar(Math.atan2(pos.y-272,pos.x-220)+rand()*.06,radius+(t.beltBottleScale*(32-43*b!.fill/b!.quota))),2,palette[b!.color],t.dustSpeed,t.dustTime)
  }
  if(b!.charge>0)haptics.emit('pourTick',b!.rate)
  break
 case 'pop':
  intensity=game.cleared===game.total?t.finalBoost:1;shake=game.clock
  sound.pop();haptics.emit('tubePop')
  break
 case 'unlock':
  burst(center,26,'#fff2a9',170,.6,true);sound.click(960);say('New ring unlocked!');break
 case 'win':sound.win();haptics.emit('win');break
 case 'lose':sound.click(110);haptics.emit('lose');break
 }
}
function start(n:number,level=levels[n]){
 index=n;game=new Game(level,cue)
 if(n>=0)saveSetting('orbit-level',String(n))
 trayReturns.length=0;effects.length=0;until=0;shake=-2;key=0;held=undefined;drag=undefined
 sound.pour(0)
 el('rings').value=level.rings.join(' ')
 el('waves').value=level.waves.join(' ')
 el('error').textContent=''
}
function turn(delta:number){
 if(game.status!=='playing'||dialog.open)return
 game.rotation+=delta;haptics.rotate(delta/rad)
}
function update(dt:number){
 if(dialog.open)return
 if(key)turn(key*dt*t.rotationSpeed*rad)
 const old=game.clock
 game.step(dt)
 if(game.clock===old)return
 sound.pour(game.flights.length)
 game.belt.forEach((b,i)=>{
  if(b&&b.pop>=0&&game.clock-b.pop>=t.popTime*.23&&old-b.pop<t.popTime*.23)
   burst(game.pos(i),t.sparks*intensity,'#ffe879',t.sparkSpeed*intensity,t.popTime,true)
 })
 for(let i=effects.length-1;i>=0;i--){
  const p=effects[i];p.life+=dt;p.x+=p.u*dt;p.y+=p.v*dt;p.v+=t.gravity*.22*dt
  if(p.life>=p.ttl)effects.splice(i,1)
 }
}
function fill(style:string|CanvasGradient){c.fillStyle=style;c.fill()}
function stroke(style:string|CanvasGradient,w:number){c.strokeStyle=style;c.lineWidth=w;c.stroke()}
function circle(x:number,y:number,r:number,color:string|CanvasGradient){
 c.beginPath();c.arc(x,y,r,0,pi*2);fill(color)
}
function rect(x:number,y:number,w:number,h:number,r:number,color:string|CanvasGradient){
 c.beginPath();c.roundRect(x,y,w,h,r);fill(color)
}
function grad(x:number,y:number,w:number,h:number,...colors:string[]){
 const g=c.createLinearGradient(x,y,x+w,y+h)
 colors.forEach((v,i)=>g.addColorStop(i/(colors.length-1),v));return g
}
function label(s:string,x:number,y:number,size:number,color='white'){
 c.textAlign='center';c.textBaseline='middle';c.font='900 '+size+'px system-ui';c.fillStyle=color;c.fillText(s,x,y)
}
function star(x:number,y:number,r:number,color:string,n=5){
 c.beginPath()
 for(let i=0;i<n*2;i++){
  const a=i*pi/n,d=i%2?r*.45:r
  c.lineTo(x+Math.sin(a)*d,y-Math.cos(a)*d)
 }
 c.closePath();fill(color)
}
const sky=Array.from({length:96},()=>[Math.random()*440,Math.random()*800,Math.random()*1.6])
function arc(r:number,a:number,b:number,color:string|CanvasGradient,w:number){
 c.beginPath();c.arc(220,272,r,a,b);stroke(color,w)
}
function chevron(x:number,y:number,color:string){
 c.beginPath();c.moveTo(x-5,y+3);c.lineTo(x,y-2);c.lineTo(x+5,y+3);stroke(color,2.4)
}
// Locked rings and collected sand use a cached grain texture.
const textures=new Map<string,CanvasPattern>()
function sand(color:string){
 const key=color+t.shade
 if(!textures.has(key)){
  if(textures.size>18)textures.clear()
  const tile=document.createElement('canvas');tile.width=tile.height=96
  const brush=tile.getContext('2d')!
  brush.fillStyle=palette[color];brush.fillRect(0,0,96,96)
  for(let y=0;y<96;y+=2)for(let x=0;x<96;x+=2){
   brush.globalAlpha=Math.random()*t.shade
   brush.fillStyle=rand()<0?'#0d1530':'white';brush.fillRect(x,y,2,2)
  }
  textures.set(key,c.createPattern(tile,'repeat')!)
 }
 return textures.get(key)!
}
function wheel(){
 const {layer,level,clock}=game
 const opening=progress((clock-game.unlocked)/t.unlockTime)
 const count=level.rings.length-layer
 const width=t.sandSpan/count
 const oldWidth=t.sandSpan/(count+1)
 const band=oldWidth+(width-oldWidth)*(1-(1-opening)**3)
 circle(220,272,t.wheelRadius,'#080f27');stroke('#769dd7',2)
 for(let l=0;l<count;l++){
  const ring=level.rings[layer+l],step=tau/ring.length
  const outer=20+(count-l)*band-2,inner=outer-band+5
  for(let i=0;i<ring.length;i++){
   const color=ring[i],a=game.rotation-pi/2+i*step
   const half=step/2-.018
   const amount=l?1:game.left[i]
   arc((outer+inner)/2,a-half,a+half,'#18284c',outer-inner)
   if(!amount)continue

  }
 }
 for(let l=count-1;l>=0;l--){
  const outer=20+(count-l)*band-2,inner=outer-band+5
  c.save();c.beginPath();c.arc(220,272,outer,0,tau);c.arc(220,272,Math.max(20,inner),tau,0,true);c.clip()
  game.sands[layer+l].draw(c,game.rotation,outer/126)
  c.restore()
 }
 circle(220,272,21,'#101c3e');stroke('#97acdc',2)
 if(count>1){
  c.beginPath();c.arc(220,269,6,pi,0);stroke('#ffe58b',3)
  rect(211,269,18,13,4,'#ffe58b');circle(220,275,2,'#54423c')
 }else star(220,272,13,'#ffdc67',4)
}
function conveyor(){
 c.save();clipTrack()
 const rim=grad(0,65,0,412,'#bbdeff','#4166b1','#243971','#7b9ee4')
 circle(220,278,t.beltEdge,'#080e25')
 circle(220,272,t.beltEdge,rim);circle(220,272,t.beltEdge-4,'#121e3f')
 arc(radius,0,tau,'#243960',t.beltWidth)
 arc(radius,0,tau,'#0f1932',t.beltWidth-4)
 arc(radius,0,tau,'#1e3157',t.beltWidth-7)
 for(let i=0;i<80;i++){
  c.save();c.translate(220,272);c.rotate(game.orbit+i*tau/80)
  rect(-1,-radius-t.beltWidth/2+3,2,t.beltWidth-6,1,'#51679666')
  if(i%4===0){
   c.rotate(pi/2);chevron(-radius,0,'#7495d7')
  }
  c.restore()
 }
 c.restore()
}
function trayShape(pos:Point,scale=1,heading=0){
 c.save();c.translate(pos.x,pos.y);c.rotate(heading);c.scale(scale,scale)
 c.beginPath();c.ellipse(0,6,27,32,0,0,tau)
 fill('#7897b4');stroke('#a3bdd6',1)
 c.beginPath();c.ellipse(0,6,22,27,0,0,tau);fill('#7897b4');stroke('#aac1d5',1)
 c.restore()
}
function shelvedTray(p:Point,angle:number,full:boolean){
 c.save();c.translate(p.x,p.y);c.rotate(angle)
 const half=(t.beltEdge-t.wheelRadius)/2-2
 if(full){
  rect(-half,-5,half*2,11,4,'#0b162f')
  rect(-half,-5,half*2,9.5,4,'#52729d')
  rect(-half,-5,half*2,7,3.5,'#91b4da')
  rect(-half+3,-4,half*2-6,1.5,.75,'#d3eaff')
 }else{
  rect(-half,-2,half*2,4,2,'#14254699')
 }
 c.restore()
}
function renderTrays(){
 const {start,end}=trackEnds()
 const slots=game.belt.length
 const angle=(i:number)=>end+(start-end)*(i+.5)/slots
 const shelf=(i:number)=>polar(angle(i),(t.beltEdge+t.wheelRadius)/2)
 const count=Math.max(0,game.availableTrays)
 for(let i=0;i<slots;i++)shelvedTray(shelf(i),angle(i),i<count)
 let slot=count+game.returningTrays.length
 for(let i=trayReturns.length-1;i>=0;i--){
  const item=trayReturns[i],q=progress((game.clock-item.at)/t.trayReturnTime)
  if(q>=1){trayReturns.splice(i,1);continue}
  const target=shelf(--slot),a=angle(slot)
  const p=mix(item.from,target,ease(q))
  p.y-=Math.min(16,Math.abs(item.from.x-target.x)*.2)*Math.sin(pi*q)
  c.save();c.globalAlpha=ease(q*3)
  const fold=ease((q-.55)/.45)
  c.save();c.translate(p.x,p.y);c.rotate((a-pi)*fold);c.scale(1,1-.7*fold)
  c.globalAlpha*=1-fold
  trayShape({x:0,y:-4},t.beltBottleScale);c.restore()
  c.globalAlpha*=fold;shelvedTray(p,a,true);c.restore()
 }
}
// Leave room for half a tray on either side of the hidden segment.
function trackEnds(){
 const clearance=Math.atan2(30*t.beltBottleScale,radius)
 const end=exitAngle-clearance
 return {end,start:end+Math.min(t.beltGap,t.landingOffset)}
}
function clipTrack(){
 const {start,end}=trackEnds()
 const edge=t.beltEdge-17
 const point=(a:number,r:number):[number,number]=>[220+r*Math.cos(a),272+r*Math.sin(a)]
 c.beginPath();c.moveTo(220,272);c.lineTo(...point(start,edge))
 c.quadraticCurveTo(...point(start,t.beltEdge+3),...point(start+.12,t.beltEdge+4))
 c.arc(220,272,360,start+.12,end+tau-.12)
 c.lineTo(...point(end-.12,t.beltEdge+4))
 c.quadraticCurveTo(...point(end,t.beltEdge+3),...point(end,edge))
 c.closePath();c.clip()
}
function gates(){
 const {start,end}=trackEnds()
 if(start===end)return
 c.save();clipTrack()
 for(const [a,dir] of [[end,-1],[start,1]]){
  c.save();c.translate(220,272);c.rotate(a);c.scale(1,dir)
  const depth=t.beltShadow
  const shade=c.createLinearGradient(0,0,0,depth)
  shade.addColorStop(0,'#03091cf5');shade.addColorStop(.35,'#050d2399');shade.addColorStop(1,'#050d2300')
  c.beginPath();c.arc(0,0,t.beltEdge+6,0,pi/2);c.arc(0,0,t.wheelRadius+1,pi/2,0,true)
  c.closePath();fill(shade)
  c.restore()
 }
 c.restore()
}
function bottle(b:Bottle,pos:Point,mounted:boolean,scale=1,heading?:number){
 const age=game.clock-b.last,p=b.pop<0?0:(game.clock-b.pop)/t.popTime
 const d=p<.2?-t.squash*Math.sin(pi*p/.2):t.stretch*Math.sin(pi*progress((p-.2)/.32))
 const size=scale*(1-progress((p-.52)/.48)**2)
 const tint=palette[b.color]
 c.save();c.translate(pos.x,pos.y);if(heading!==undefined)c.rotate(heading);else if(mounted)c.rotate(Math.atan2(272-pos.y,220-pos.x)+Math.PI/2);c.scale(size*(1-d),size*(1+d))
 c.shadowBlur=8;c.shadowColor='#040d22'
 rect(-23,-27,46,62,15,'#101b39');c.shadowBlur=0;stroke(tint,2.5)
 c.save();c.clip()
 const y=32-43*b.fill/Math.max(1,b.quota)
 if(b.fill){
  c.beginPath();c.moveTo(-24,36)
  for(let x=-24;x<=24;x++)c.lineTo(x,y+t.wobble*Math.sin(x*.14+game.clock*t.wobbleSpeed)*Math.exp(-age*t.wobbleDecay))
  c.lineTo(24,36);c.fillStyle=sand(b.color);c.fill();stroke('#ffffffaa',1.5)
  if(age<.18){
   const u=age/.18
   circle(6*Math.sin(b.fill)+u*3,y-4*t.bounce*32*u*(1-u),1.3,tint)
  }
 }
 rect(-23,-27,46,62,15,grad(-23,0,46,0,'#ffffff50','#ffffff0a','#00021722','#ffffff30'))
 c.restore()
 rect(-19,-19,3,37,2,'#ffffff63')
 // The flared intake points along local -Y. Its throat stays open through the glass.
 const sucking=mounted&&game.flights.some(f=>f.b===b)
 const pulse=sucking?.5+.5*Math.sin(game.clock*t.suctionHz*tau):0
 c.save()
 c.shadowColor=tint;c.shadowBlur=pulse*t.suctionGlow
 c.beginPath();c.moveTo(-17,-41);c.lineTo(-8,-27);c.lineTo(-8,-19)
 c.lineTo(8,-19);c.lineTo(8,-27);c.lineTo(17,-41);c.closePath()
 fill(grad(-17,0,34,0,tint,'#d5f7ff','#426689',tint));stroke('#071831',1.7)
 rect(-19,-44,38,8,4,tint);stroke('#0a1431',1.5)
 rect(-14,-42,28,4,2,'#081636')
 rect(-6,-38,12,20,4,'#11233d')
 rect(-14,-23,28,5,2,tint)
 if(sucking){
  for(let n=0;n<3;n++){
   const f=(game.clock*t.suctionHz+n/3)%1
   c.globalAlpha=.5*Math.sin(pi*f)
   c.beginPath();c.ellipse(0,-59+17*f,19-8*f,3,0,0,tau)
   stroke(n===0?'white':tint,1.6)
  }
 }
 c.restore()
 if(mounted){
  for(const f of game.flights){
   if(f.b!==b)continue
   for(let k=-3;k<=3;k++){
   const age=f.age/t.flightTime
   const q=progress((age+.013*k*Math.sin(pi*age)-.68)/.32)
   if(!q)continue
   const u=q<.45?q/.45:1
   const v=progress((q-.45)/.55)
   circle(f.bend*(.5+.75*v)+k*.72,-44+26*u+(y+18)*v*v,1,k===0&&f.light?'#fff6cd':tint)
  }
  }
  const s=1+t.pulse*Math.sin(pi*progress(age/t.pulseTime))
  c.save();c.translate(0,13);c.scale(s,s);c.shadowBlur=5;c.shadowColor='#05102e'
  label(String(Math.ceil(b.charge)),0,0,17);c.restore()
  if(age<t.glint)star(14,-41,7*(1-age/t.glint),'white',4)
 }else{
  if(b.quota>0)label(String(Math.ceil(b.charge)),0,18,13)
  else label('50',0,18,13)
 }
 c.restore()
}
function renderRows(){
 const stageY=row(0,true).y
 rect(23,stageY-46,394,92,24,'#283e70');stroke('#5779b3',1.5)
 game.tray.forEach((b,i)=>{
  const p=row(i,true)
  rect(p.x-33.5,p.y-39,67,78,17,'#132449')
  if(!b){c.save();c.setLineDash([4,5]);stroke('#6783b6',1.5);c.restore()}
 })
 const y=row(0,false).y
 rect(23,y-46,394,92,24,'#0c1734');stroke('#324668',1.5)
 game.incoming.forEach((_,i)=>{
  const p=row(i,false)
  rect(p.x-41,y-39,82,78,17,'#1c2c50')
 })
 for(const stage of [false,true]){
  const items=stage?game.tray:game.incoming
  items.forEach((b,i)=>{
   if(!b||held&&held.stage===stage&&held.i===i)return
   const elapsed=game.clock-b.at
   if(stage&&elapsed<t.returnTime){
    const q=ease((elapsed/t.returnTime-.28)/.72)
    const p=row(i,true)
    c.save();c.globalAlpha=q
    bottle(b,{x:p.x,y:p.y+9*(1-q)},false,t.storageScale)
    c.restore()
   }else{
    const f=ease(elapsed/t.transferTime)
    bottle(b,stage?row(i,true):mix(b.from,row(i,false),f),false,stage?t.storageScale:t.deliveryScale)
   }
  })
 }
}
function renderBelt(){
 for(const f of game.flights){
  for(let k=-3;k<=3;k++){
  const age=f.age/t.flightTime
  const q=(age+.013*k*Math.sin(pi*age))/.68
  if(q>=1)continue
  const target=game.pos(f.index)
  const start=Math.atan2(f.from.y-272,f.from.x-220)
  const end=Math.atan2(target.y-272,target.x-220)
  const delta=end-start
  const sweep=delta+tau*Math.round((f.arc-delta)/tau)
  const r0=Math.hypot(f.from.x-220,f.from.y-272)
  const lift=progress(q/.33),curl=progress((q-.16)/.73),tip=progress((q-.89)/.11)
  const skim=18+t.sandSpan+5
  const r=r0+(skim-r0)*lift*lift+(radius-44*t.beltBottleScale-skim)*tip+(f.bend*.65+1.6*Math.sin(k*17))*Math.sin(pi*q)
  const a=start+sweep*curl*curl*(3-2*curl)+f.bend*.004*(1-q)
  const p=polar(a+k*(1-q)*.005,r)
  const sag=t.gravity*t.flightTime**2*.012*Math.sin(pi*q)
  rect(p.x-1,p.y+sag-1,2,2,.45,k===0&&f.light?'#fffbd8':palette[f.b.color])
  }
 }
 game.belt.forEach((b,i)=>{
  if(!b)return
  let p=game.pos(i),scale=t.beltBottleScale,heading=Math.atan2(272-p.y,220-p.x)+pi/2
  if(game.clock<b.boardAt){
   const q=ease((game.clock-b.at)/t.jumpTime)
   const end=game.pos(i)
   p=mix(b.from,end,q)
   p.y-=16*Math.sin(pi*q)
   heading=angleMix(0,Math.atan2(272-end.y,220-end.x)+pi/2,q)
   scale=t.deliveryScale+(t.beltBottleScale-t.deliveryScale)*q
  }
  c.save()
  const leaving=b.pop<0&&b.charge>0&&game.clock>=b.boardAt
  if(leaving){
   clipTrack()
   if(game.clock>=b.exitAt)c.globalAlpha=0
  }
  trayShape(p,scale,heading)
  bottle(b,p,game.clock>=b.boardAt,scale,heading)
  c.restore()
 })
}
function hint(){
 if(until>game.clock)return message
 if(game.occupied===5)return 'Belt full · Bottles return to staging'
 if(game.occupied===4)return 'Last slot! Match the outer ring'
 if(game.tray.every(Boolean))return 'Staging full · Make room before a return'
 if(game.belt.some(b=>b&&b.sector<0&&game.clock-b.at>.5))return game.tray.some(Boolean)?'Send a nearby outer color first':'Choose a nearby outer color first'
 if(game.tray.some(Boolean))return 'Tap a staged bottle to send it up'
 if(game.incoming.some(Boolean))return game.batch===0?'Tap a delivery to send it to the belt':'Send a color from the outer ring'
 return 'Turn the wheel to bring sand to the nozzle'
}
function draw(){
 const bg=c.createRadialGradient(220,260,40,220,260,550)
 bg.addColorStop(0,'#2f4989');bg.addColorStop(.8,'#111b3e');bg.addColorStop(1,'#0d142f')
 c.fillStyle=bg;c.fillRect(0,0,440,800)
 for(const [x,y,r] of sky)star(x,y,r*1.6,'#c0d6ff70',4)
 c.save()
 const s=t.shake*intensity*(1-progress((game.clock-shake)/t.shakeTime))
 c.translate(rand()*2*s,rand()*2*s)
 conveyor();wheel();renderRows();renderBelt();gates();renderTrays()
 if(held){
  const b=(held.stage?game.tray:game.incoming)[held.i]
  if(b)bottle(b,held.pos,false,1.1)
 }
 for(const p of effects){
  c.globalAlpha=1-p.life/p.ttl
  if(p.spark)star(p.x,p.y,t.sparkSize,p.color,4)
  else circle(p.x,p.y,t.dustSize,p.color)
 }
 c.restore()
 for(const x of [39,401]){
  rect(x-22,9,44,44,15,'#304778');stroke('#5977ae',1)
  label(x===39?'↻':'⚙︎',x,30,27)
 }
 label(index<0?'CUSTOM':('LEVEL  '+(index+1)),111,22,15,'#b9ceff')
 label(game.cleared+' / '+game.total,111,44,19)
 label('RING  '+(game.layer+1)+' / '+game.level.rings.length,219,31,14,'#fff0bb')
 label('BELT',321,22,14,'#b9ceff')
 label(game.occupied+' / 5',321,44,19,game.occupied>=4?'#ff996d':'#8affda')
 label(hint(),220,774,16,'#dce8ff')
 if(game.status!=='playing'){
  const q=progress((game.clock-game.ended)/t.cardTime)
  const win=game.status==='won'
  c.save();c.fillStyle='rgba(4,8,30,'+q*.73+')';c.fillRect(0,0,440,800)
  c.translate(0,560*(1-q)**2*(1-(t.cardBounce+1)*q))
  rect(32,258,376,284,34,grad(0,258,0,284,'#344e94','#162350'));stroke('#8db4f7',2)
  if(win)for(let i=-1;i<=1;i++)star(220+i*55,310+12*Math.abs(i),i?19:28,'#ffda56')
  else label('5 / 5',220,309,26,'#ffb36a')
  label(win?(index===levels.length-1?'All levels clear!':'Level clear!'):'Staging overflow',220,364,32)
  label(win?game.level.name:'No room for a returning bottle.',220,408,17,'#c2d6ff')
  rect(94,451,252,60,22,'#48e4cd')
  label(win?(index<0||index===levels.length-1?'Play again':'Next level'):'Retry level',220,481,21,'#14234a')
  c.restore()
 }
}
function point(e:PointerEvent){
 const b=canvas.getBoundingClientRect(),x=(e.clientX-b.left)*440/b.width,y=(e.clientY-b.top)*800/b.height
 return {x,y,a:Math.atan2(y-272,x-220)}
}
function settings(){picker.value=String(index);key=0;drag=undefined;held=undefined;sound.mute(true);dialog.showModal()}
function restart(){start(index,game.level)}
function nearest(p:Point){
 let closest=-1,d=Infinity
 game.belt.forEach((b,i)=>{
  const pos=game.pos(i),dist=Math.hypot(pos.x-p.x,pos.y-p.y)
  if(!b&&dist<d){d=dist;closest=i}
 })
 return closest
}
canvas.onpointerdown=e=>{
 if(!e.isPrimary)return
 sound.start()
 const p=point(e)
 if(p.y<62&&p.x>360)return settings()
 if(p.y<62&&p.x<78)return restart()
 if(game.status!=='playing'){
  if(p.y>445&&p.y<520&&p.x>90&&p.x<350){
   if(game.status==='won'&&index>=0)start((index+1)%levels.length)
   else restart()
  }
  return
 }
 canvas.setPointerCapture(e.pointerId)
 for(const stage of [true,false]){
  const items=stage?game.tray:game.incoming
  const i=items.findIndex((b,i)=>b&&Math.abs(row(i,stage).x-p.x)<(stage?37:50)&&Math.abs(row(i,stage).y-p.y)<49)
  if(i>=0){held={stage,i,start:p,pos:row(i,stage)};return}
 }
 if(Math.hypot(p.x-220,p.y-272)<t.wheelRadius)drag=p.a
}
canvas.onpointermove=e=>{
 if(!e.isPrimary)return
 const p=point(e)
 if(held)held.pos=p
 if(drag!==undefined){
  turn(Math.atan2(Math.sin(p.a-drag),Math.cos(p.a-drag)));drag=p.a
 }
}
canvas.onpointerup=e=>{
 if(!e.isPrimary)return
 if(held){
  const p=point(e),{stage,i,start}=held
  const tap=Math.hypot(start.x-p.x,start.y-p.y)<14
  if(tap)game.move(stage,i)
  else if(stage&&p.y<510)game.move(true,i,nearest(p))
  else if(!stage&&p.y<510)game.move(false,i,nearest(p))
 }
 held=undefined;drag=undefined
}
canvas.onlostpointercapture=e=>{if(e.isPrimary){drag=undefined;held=undefined}}
window.onkeydown=e=>{
 if(dialog.open||e.target instanceof HTMLInputElement||e.repeat)return
 sound.start()
 if(e.key==='Escape'||e.code==='Space'){e.preventDefault();settings()}
 if(['1','2','3'].includes(e.key))game.move(false,Number(e.key)-1)
 const i='qwert'.indexOf(e.key.toLowerCase())
 if(i>=0)game.move(true,i)
 if(e.key.startsWith('Arrow'))key=e.key==='ArrowLeft'?-1:1
}
window.onkeyup=()=>key=0
document.onvisibilitychange=()=>{if(document.hidden&&game.occupied&&game.status==='playing'&&!dialog.open)settings()}
for(const [id,service] of [['sound',sound],['touch',haptics]] as const){
 const input=el(id)
 service.enabled=input.checked=readSetting(id)!=='off'
 input.onchange=()=>{
  service.enabled=input.checked;saveSetting(id,input.checked?'on':'off')
  if(id==='touch'&&!input.checked)navigator.vibrate?.(0)
 }
}
dialog.onclose=()=>{sound.mute(false)}
el('debug').onclick=()=>{dialog.close();el('debugPanel').hidden=false}
el('hide').onclick=()=>el('debugPanel').hidden=true
window.addEventListener('sand-config',event=>{configure((event as CustomEvent).detail);controls()})
el('resume').onclick=()=>dialog.close()
el('restart').onclick=()=>{restart();dialog.close()}
function controls(){
 el('panel').replaceChildren()
 for(const [name,val] of Object.entries(t)){
  const label=document.createElement('label'),input=document.createElement('input')
  input.type='number';input.step=String(10**Math.floor(Math.log10(val/5)));input.value=String(val)
  input.onchange=()=>{configure({[name]:input.valueAsNumber});input.value=String(t[name as keyof typeof t])}
  label.append(name,input);el('panel').append(label)
 }
}
controls()
el('reset').onclick=()=>{configure(defaults);controls()}
const picker=document.querySelector('select')!
levels.forEach((l,i)=>picker.add(new Option((i+1)+' · '+l.name,String(i))))
dialog.addEventListener('beforetoggle',()=>picker.value=String(index))
picker.onchange=()=>{start(Number(picker.value));dialog.close()}
el('apply').onclick=()=>{
 const list=(id:string)=>el(id).value.trim().toUpperCase().split(/[ ,]+/)
 const custom={name:'Custom layout',rings:list('rings'),waves:list('waves')}
 try{validate(custom);start(-1,custom);dialog.close()}
 catch(err){el('error').textContent=(err as Error).message}
}
start(index)
const step=1/60
let prev=performance.now(),acc=0
function frame(now:number){
 acc+=Math.min(.1,(now-prev)/1000);prev=now
 while(acc>=step){update(step);acc-=step}
 draw();requestAnimationFrame(frame)
}
if(import.meta.env.DEV&&location.search.includes('qa')){
 const offline=new OfflineAudioContext(1,48000*11,48000)
 sound.start(offline)
 Object.assign(window,{qa:{turn,start,levels,move:(stage:boolean,i:number)=>game.move(stage,i),advance(n:number){while(n--)update(step)},async audio(){
  const samples=(await offline.startRendering()).getChannelData(0)
  const bytes=new Uint8Array(samples.buffer)
  let str=''
  for(let i=0;i<bytes.length;i+=8192)str+=String.fromCharCode(...bytes.subarray(i,i+8192))
  return btoa(str)
 },frame(){update(step);draw();sound.offlineTime+=step},state:()=>({game,t})}})
 draw()
}else requestAnimationFrame(frame)
