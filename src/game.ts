import {Grains} from './grains'
import {slotCount,traySize,type Level} from './levels'
import {t} from './feel/tuning'
export type Point={x:number,y:number}
export const tau=Math.PI*2,center={x:220,y:272},radius=t.beltRadius
export function polar(a:number,r:number):Point{return{x:center.x+Math.cos(a)*r,y:center.y+Math.sin(a)*r}}
export function row(i:number,stage:boolean):Point{
 return {x:stage?62+i*79:220+(i-1)*108,y:stage?572:703}
}
export const progress=(x:number)=>Math.min(1,Math.max(0,x))
export function mix(a:Point,b:Point,f:number){return{x:a.x+(b.x-a.x)*f,y:a.y+(b.y-a.y)*f}}
export const entryAngle=Math.PI/3,exitAngle=2*Math.PI/3
export const entryGate=polar(entryAngle,radius),exitGate=polar(exitAngle,radius)
export type Bottle={boardAt:number,exitAt:number,color:string,fill:number,sector:number,from:Point,at:number,pop:number,launched:number,credit:number,rate:number,last:number,charge:number,quota:number,returning:boolean,targetLayer:number,targetSector:number}
type Slot=Bottle|null
type Flight={sector:number,amount:number,arc:number,b:Bottle,from:Point,index:number,age:number,bend:number,light:boolean}
export type Cue='stage'|'send'|'land'|'pop'|'unlock'|'win'|'lose'|'blocked'|'empty'|'trayBack'
export class Game{
 clock=0;freeze=0;orbit=0;rotation=0;layer=0;batch=0;cleared=0;unlocked=-10;ended=0
 status:'playing'|'won'|'jam'='playing'
 phases=Array.from({length:slotCount},(_,i)=>Math.PI/2+i*tau/slotCount)
 belt:Slot[]=Array(slotCount).fill(null);tray:Slot[]=Array(traySize).fill(null);incoming:Slot[]=[];flights:Flight[]=[];left:number[]=[];total:number
 returningTrays:number[]=[]
 get availableTrays(){return slotCount-this.occupied-this.returningTrays.length}
 recoverTray(b:Bottle,i:number){
  this.returningTrays.push(this.clock+t.trayReturnTime);this.cue('trayBack',b,i)
 }
 completed=new Set<number>()
 sands:Grains[]
 get sand(){return this.sands[this.layer]}
 constructor(public level:Level,public cue:(event:Cue,b?:Bottle,index?:number)=>void){this.sands=level.rings.map((colors,i)=>new Grains(colors,level.rings.length-i));this.total=level.rings.join('').length;this.left=Array(this.ring.length).fill(1);this.deliver()}
 get ring(){return this.level.rings[this.layer]}
 get occupied(){return this.belt.filter(Boolean).length}
 get ready(){return this.clock-this.unlocked>=t.unlockTime}
 pos(i:number){return polar(this.orbit+this.phases[i],radius)}
 angle(i:number){return this.rotation-Math.PI/2+i*tau/this.ring.length}
 deliver(){
  this.incoming=[null,null,null]
  const colors=this.level.waves[this.batch]||'',positions=colors.length===2?[0,2]:colors.length===1?[1]:[0,1,2]
  ;[...colors].forEach((color,j)=>{const i=positions[j];this.incoming[i]={boardAt:0,exitAt:0,color,fill:0,sector:-1,from:{x:row(i,false).x,y:840},at:this.batch?this.clock:-1,pop:-1,launched:0,credit:0,rate:0,last:-10,charge:0,quota:0,returning:false,targetLayer:-1,targetSector:-1}})
 }
 move(stage:boolean,i:number,preferred?:number){
  if(this.status!=='playing')return false
  const src=stage?this.tray:this.incoming,b=src[i]
  const omega=t.beltSpeed*tau/360
  const free=this.belt.map((b,i)=>b?-1:i).filter(i=>i>=0)
  const dest=preferred??free[0]??-1
  if(!b||stage&&this.clock-b.at<t.returnTime)return false
  if(this.availableTrays<=0||dest<0||dest>=slotCount||this.belt[dest]){this.cue('blocked');return false}
  src[i]=null;this.belt[dest]=b;b.from=row(i,stage);b.at=this.clock;b.sector=-1;b.launched=0;b.credit=0;b.rate=0;b.returning=false
  b.quota=stage?b.charge:Math.round(t.suctionMin+Math.random()*(t.suctionMax-t.suctionMin))
  b.charge=b.quota
  b.boardAt=this.clock+t.jumpTime
  // Board downstream of OUT, with enough room for bottles selected together.
  let offset=t.landingOffset
  for(let n=0;n<630;n++){
   const angle=exitAngle+offset
   const blocked=this.belt.some((other,j)=>other&&j!==dest&&
    Math.abs(Math.atan2(Math.sin(angle-this.orbit-omega*t.jumpTime-this.phases[j]),Math.cos(angle-this.orbit-omega*t.jumpTime-this.phases[j])))<t.bottleSpacing)
   if(!blocked)break
   offset+=.01
  }
  this.phases[dest]=exitAngle+offset-this.orbit-omega*t.jumpTime
  b.exitAt=b.boardAt+(tau-offset)/omega
  this.cue('send',b,dest)
  if(!stage&&!src.some(Boolean)){this.batch++;this.deliver()}
  return true
 }
 claim(b:Bottle,angle:number){
  // Match the grains beside this nozzle, including another sector of the same color.
  let nearest=-1,distance=Infinity
  this.ring.split('').forEach((color,i)=>{
   if(color!==b.color||this.left[i]<=0)return
   const grains=this.sand.nearby(i,this.rotation,angle)
   for(const cell of grains){
    const x=(cell%168-83.5)*1.55,y=(Math.floor(cell/168)-83.5)*1.55
    const local=angle-this.rotation
    const d=(x-126*Math.cos(local))**2+(y-126*Math.sin(local))**2
    if(d<distance){distance=d;nearest=i}
   }
  })
  b.sector=nearest
 }
 returnToStage(i:number,b:Bottle){
  const free=this.tray.indexOf(null)
  if(free<0){this.status='jam';this.ended=this.clock;this.cue('lose');return}
  this.recoverTray(b,i);this.belt[i]=null;this.tray[free]=b;b.from=exitGate;b.at=this.clock;b.sector=-1;b.returning=false;this.cue('stage',b,free)
 }
 step(dt:number){
  this.orbit=(this.orbit+dt*t.beltSpeed*tau/360)%tau
  if(this.freeze>0){
   this.belt.forEach(b=>{if(b){b.boardAt+=dt;b.exitAt+=dt}})
   this.freeze=Math.max(0,this.freeze-dt);return
  }
  this.clock+=dt
  this.returningTrays=this.returningTrays.filter(at=>at>this.clock)
  if(this.status!=='playing'){
   if(this.status==='won'&&this.clock-this.ended>=t.popTime)
    this.belt.forEach((b,i)=>{if(b){this.recoverTray(b,i);this.belt[i]=null}})
   return
  }
  for(let i=this.layer;i<this.sands.length;i++)this.sands[i].step(this.rotation)
  if(!this.ready)return
  this.belt.forEach((b,i)=>{
   if(!b||this.clock<b.boardAt)return
   if(b.pop>=0){if(this.clock-b.pop>=t.popTime){this.recoverTray(b,i);this.belt[i]=null};return}
   if(b.returning){if(!this.flights.some(f=>f.b===b)){if(b.charge===0){this.recoverTray(b,i);this.belt[i]=null;this.cue('empty',b,i)}else if(this.clock>=b.exitAt)this.returnToStage(i,b)}return}
   if(this.clock>=b.exitAt){b.returning=true;return}
   if(b.launched>=b.quota)return
   const p=this.pos(i),angle=Math.atan2(p.y-center.y,p.x-center.x)
   this.claim(b,angle)
   if(b.sector<0){b.credit=0;b.rate=0;return}
   b.rate=Math.min(1,b.rate+dt/t.ramp);b.credit+=dt*t.flow*b.rate
   while(b.credit>=1&&b.launched<b.quota){
    const from=this.sand.extract(b.sector,this.rotation,angle,b.quota-b.launched)
    if(!from){b.credit=0;break}
    const sourceScale=(18+t.sandSpan)/126
    from.x=center.x+(from.x-center.x)*sourceScale
    from.y=center.y+(from.y-center.y)*sourceScale
    b.credit--;b.launched=Math.min(b.quota,b.launched+from.amount);b.charge=b.quota-b.launched<1e-7?0:b.quota-b.launched
    this.left[b.sector]=this.sand.remaining[b.sector]/this.sand.initial[b.sector]
    // Capacity smaller than one grain cannot collect another physical grain.
    if(this.left[b.sector]===0&&b.charge<=100/this.sand.initial[b.sector]+1e-7){
     b.launched=b.quota;b.charge=0
    }
    const delta=Math.atan2(p.y-center.y,p.x-center.x)-Math.atan2(from.y-center.y,from.x-center.x)
    this.flights.push({sector:b.sector,amount:from.amount,b,index:i,from,arc:Math.atan2(Math.sin(delta),Math.cos(delta)),age:0,bend:(Math.random()-.5)*t.streamWidth,light:Math.random()<t.sparkle})
   }
   if(b.charge===0)b.returning=true
  })
  for(let i=this.flights.length-1;i>=0;i--){
   const f=this.flights[i],b=f.b;f.age+=dt
   if(f.age<t.flightTime)continue
   this.flights.splice(i,1);b.fill+=f.amount;b.last=this.clock;this.cue('land',b,f.index)
   if(this.left[f.sector]===0&&!this.completed.has(f.sector)&&!this.flights.some(other=>other.sector===f.sector)){
    this.completed.add(f.sector);this.cleared++
   }
   if(b.charge===0&&b.pop<0&&!this.flights.some(other=>other.b===b)){
    b.pop=this.clock;b.returning=false;this.freeze=t.freeze;this.cue('pop',b,f.index)
   }
  }
  if(this.left.every(n=>n===0)&&!this.flights.length){
   if(this.layer===this.level.rings.length-1){this.status='won';this.ended=this.clock;this.cue('win')}
   else{this.layer++;this.completed.clear();this.unlocked=this.clock;this.left=Array(this.ring.length).fill(1);this.belt.forEach(b=>{if(b)b.sector=-1});this.cue('unlock')}
  }
 }
}
