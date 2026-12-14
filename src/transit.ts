import {entryGate,exitGate,mix,progress,type Point} from './game'
export function channel(side:number){
 const a=side>0?entryGate:exitGate,d={x:a.x+side*27,y:492}
 return [a,{x:a.x+side*26,y:a.y-15},{x:d.x,y:d.y-25},d]
}
export function bezier(points:Point[],u:number):Point{
 const [a,b,c,d]=points,v=1-u
 return {x:v*v*v*a.x+3*v*v*u*b.x+3*v*u*u*c.x+u*u*u*d.x,
 y:v*v*v*a.y+3*v*v*u*b.y+3*v*u*u*c.y+u*u*u*d.y}
}
const cache=new Map<number,{points:Point[],lengths:number[],total:number}>()
export function track(side:number,f:number){
 if(!cache.has(side)){
  const points=channel(side),lengths=[0]
  let total=0,last=points[0]
  for(let i=1;i<=100;i++){const p=bezier(points,i/100);total+=Math.hypot(p.x-last.x,p.y-last.y);lengths.push(total);last=p}
  cache.set(side,{points,lengths,total})
 }
 const {points,lengths,total}=cache.get(side)!
 const distance=progress(f)*total
 let i=1
 while(i<100&&lengths[i]<distance)i++
 const u=(i-1+(distance-lengths[i-1])/(lengths[i]-lengths[i-1]))/100
 return bezier(points,u)
}
export const ease=(f:number)=>{const q=progress(f);return q*q*(3-2*q)}
export function angleMix(a:number,b:number,q:number){
 return a+Math.atan2(Math.sin(b-a),Math.cos(b-a))*q
}
export function travel(a:Point,b:Point,f:number){
 return bezier([a,{x:a.x,y:a.y-35},{x:b.x,y:b.y+35},b],ease(f))
}
