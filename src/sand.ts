import {t} from './feel/tuning'
const size=166, origin=83
// Each chamber has a rotating gravity vector and one occupancy byte per grain.
export class Sand {
 canvas=document.createElement('canvas')
 ctx=this.canvas.getContext('2d')!
 image=this.ctx.createImageData(size,origin)
 cells=new Uint8Array(size*origin)
 moved=new Uint32Array(size*origin)
 frame=0
 remaining=0
 order:number[]=[]
 surface:number[]=[]
 constructor(public rgb:number[]){
  this.canvas.width=size;this.canvas.height=origin
  for(let y=0;y<origin;y++)for(let x=-origin;x<origin;x++){
   const i=y*size+x+origin
   const r=Math.hypot(x,y)
   if(r>15 && r<81 && Math.abs(x)<1.732*y-2){
    this.order.push(i)
    if(y>34 && Math.random()<0.92)this.cells[i]=1+Math.floor(Math.random()*254)
   }else this.cells[i]=255
  }
  this.remaining=this.order.filter(i=>this.cells[i]).length
  // Lower the visible surface toward the outlet without carving an empty tunnel.
  const height=(i:number)=>Math.floor(i/size)+.18*Math.abs(i%size-origin)
  this.surface=[...this.order].sort((a,b)=>height(a)-height(b))
  this.order.sort((a,b)=>this.distance(a)-this.distance(b))
 }
 distance(i:number){return Math.hypot(i%size-origin,81-Math.floor(i/size))}
 // One stream particle represents a share of the chamber's finer sand.
 drain(shares:number){
  let count=Math.ceil(this.remaining/shares)
  for(const i of this.surface)if(this.cells[i]){
   this.cells[i]=0
   this.remaining--
   if(--count===0)return true
  }
  return false
 }
 step(angle:number){
  const dx=-Math.sin(angle),dy=Math.cos(angle)
  const major=Math.abs(dx)>Math.abs(dy)
  const down=major?Math.sign(dx):size*Math.sign(dy)
  const side=major?size:1
  const slope=major?dy/Math.abs(dx):dx/Math.abs(dy)
  this.frame++
  const rev=Math.random()<0.5
  for(let k=0;k<this.order.length;k++){
   const i=this.order[rev?this.order.length-1-k:k]
   if(!this.cells[i]||this.moved[i]===this.frame)continue
   let j=i+down+(Math.random()<Math.abs(slope)?Math.sign(slope)*side:0)
   if(this.cells[j]!==0){
    if(Math.random()>t.tumble)continue
    const dir=Math.random()<(1+slope)/2?1:-1
    j=i+down+dir*side
    if(this.cells[j]!==0 && Math.random()<Math.abs(slope)*t.slide)j=i+side*Math.sign(slope)
   }
   if(this.cells[j]===0){
    this.cells[j]=this.cells[i];this.cells[i]=0;this.moved[j]=this.frame
   }
  }
  const data=this.image.data
  for(const i of this.order){
   const v=this.cells[i],p=i*4
   if(!v){data[p+3]=0;continue}
   const light=(v/255-0.5)*t.shade+(this.cells[i-down]===0?t.highlight:0)
   for(let c=0;c<3;c++)data[p+c]=this.rgb[c]+light*230
   data[p+3]=255
  }
  this.ctx.putImageData(this.image,0,0)
 }
}
