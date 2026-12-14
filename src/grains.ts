import {palette} from './levels'
import {t} from './feel/tuning'

const N=168,mid=N/2,cell=1.55
const x=(i:number)=>(i%N-mid+.5)*cell
const y=(i:number)=>(Math.floor(i/N)-mid+.5)*cell
// The board rotates in the world. Gravity rotates the opposite way in this grid.
export class Grains {
 canvas=document.createElement('canvas')
 ctx=this.canvas.getContext('2d')!
 pixels=this.ctx.createImageData(N,N)
 region=new Uint8Array(N*N)
 grain=new Uint8Array(N*N)
 sectorCount=0
 order:number[][]=[]
 remaining:number[]=[]
 initial:number[]=[]
 rgb:number[][]=[]
 constructor(colors:string,depth:number){
  this.sectorCount=colors.length
  this.canvas.width=this.canvas.height=N
  const span=2*Math.PI/colors.length
  for(let s=0;s<colors.length;s++){
   const rgb=parseInt(palette[colors[s]].slice(1),16)
   this.rgb.push([rgb>>16,(rgb>>8)&255,rgb&255])
   const a=s*span-Math.PI/2
   const outletX=126*Math.cos(a),outletY=126*Math.sin(a)
   const list:number[]=[]
   for(let i=0;i<N*N;i++){
    const r=Math.hypot(x(i),y(i)),d=Math.atan2(y(i),x(i))-a
    if(r<131-108/depth||r>126||Math.abs(Math.atan2(Math.sin(d),Math.cos(d)))>span/2-.018)continue
    this.region[i]=s+1;list.push(i)
   }
   list.sort((i,j)=>y(j)-y(i))
   const count=Math.round(list.length*t.packing)
   for(let j=0;j<count;j++)this.grain[list[j]]=1+Math.floor(Math.random()*254)
   const dist=(i:number)=>(x(i)-outletX)**2+(y(i)-outletY)**2
   this.order.push(list.sort((i,j)=>dist(i)-dist(j)))
   this.remaining.push(count);this.initial.push(count)
  }
  this.paint(0)
 }
 nearby(s:number,rotation:number,angle:number){
  const local=angle-rotation
  const middle=s*2*Math.PI/this.sectorCount-Math.PI/2
  const difference=Math.abs(Math.atan2(Math.sin(local-middle),Math.cos(local-middle)))
  // A nozzle facing a section can reach the full pile, including its last inner grains.
  if(difference>Math.PI/this.sectorCount+t.pickupEdge)return []
  const nx=126*Math.cos(local),ny=126*Math.sin(local)
  return this.order[s].filter(i=>this.grain[i]).sort((a,b)=>
   (x(a)-nx)**2+(y(a)-ny)**2-((x(b)-nx)**2+(y(b)-ny)**2))

 }
 extract(s:number,rotation:number,angle:number,capacity=Infinity){
  const list=this.nearby(s,rotation,angle)
  const n=Math.min(this.remaining[s],Math.ceil(this.initial[s]/100))
  if(!n||!list.length)return null
  const take=Math.min(n,list.length,Math.ceil(capacity*this.initial[s]/100-1e-7))
  if(!take)return null
  const start=list[0]
  for(let j=0;j<take;j++)this.grain[list[j]]=0
  this.remaining[s]-=take
  return {amount:Math.min(capacity,take*100/this.initial[s]),x:220+x(start)*Math.cos(rotation)-y(start)*Math.sin(rotation),
          y:272+y(start)*Math.cos(rotation)+x(start)*Math.sin(rotation)}
 }
 step(rotation:number){
  const dx=Math.sin(rotation),dy=Math.cos(rotation),horizontal=Math.abs(dx)>Math.abs(dy)
  const down=horizontal?Math.sign(dx):Math.sign(dy)*N
  const side=horizontal?N:1
  const slope=horizontal?dy/Math.abs(dx):dx/Math.abs(dy)
  // Process the lower rows first so a falling grain moves once per step.
  for(let r=1;r<N-1;r++){
   const row=down>0?N-1-r:r,rev=Math.random()<.5
   for(let k=1;k<N-1;k++){
    const col=rev?N-1-k:k,i=horizontal?col*N+row:row*N+col
    if(!this.grain[i])continue
    let j=i+down+(Math.random()<Math.abs(slope)?Math.sign(slope)*side:0)
    if(this.grain[j]||this.region[j]!==this.region[i]){
     if(Math.random()>t.tumble)continue
     j=i+down+side*(Math.random()<(1+slope)/2?1:-1)
     if((this.grain[j]||this.region[j]!==this.region[i])&&Math.random()<Math.abs(slope)*t.slide)j=i+side*Math.sign(slope)
    }
    if(!this.grain[j]&&this.region[j]===this.region[i]){
     this.grain[j]=this.grain[i];this.grain[i]=0
    }
   }
  }
 }
 paint(rotation:number){
  const up=-Math.round(Math.sin(rotation))-N*Math.round(Math.cos(rotation))
  const data=this.pixels.data
  // Keep the simulation on its original grid, but render each grain as a
  // slightly larger soft pixel so the sand reads clearly on phone screens.
  for(let i=0;i<this.grain.length;i++)data[i*4+3]=0
  for(let i=0;i<this.grain.length;i++){
   const p=i*4,v=this.grain[i]
   if(!v)continue
   const rgb=this.rgb[this.region[i]-1]
   const light=210*((v/255-.5)*t.shade+(!this.grain[i+up]?t.highlight:0))
   const size=Math.max(1,Math.round(t.grainSize))
   const col=i%N,row=Math.floor(i/N)
   for(let dy=0;dy<size;dy++)for(let dx=0;dx<size;dx++){
    const x2=col+dx,y2=row+dy
    if(x2>=N||y2>=N)continue
    const q=(y2*N+x2)*4
    data[q]=rgb[0]+light;data[q+1]=rgb[1]+light;data[q+2]=rgb[2]+light;data[q+3]=255
   }
  }
  this.ctx.putImageData(this.pixels,0,0)
 }
 draw(c:CanvasRenderingContext2D,rotation:number,scale:number){
  this.paint(rotation)
  c.save();c.translate(220,272);c.rotate(rotation);c.scale(scale,scale)
  c.imageSmoothingEnabled=false;c.drawImage(this.canvas,-mid*cell,-mid*cell,N*cell,N*cell);c.restore()
 }
}
