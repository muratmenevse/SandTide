// One letter is one full bottle of sand. Repeated letters are separate sectors.
export const palette:Record<string,string>={
 P:'#ff5285',G:'#ffbd32',M:'#27e5bc',B:'#41baff',V:'#b383ff',O:'#ff783b'
}
export const names:Record<string,string>={P:'pink',G:'gold',M:'mint',B:'blue',V:'violet',O:'orange'}
export type Level={name:string,rings:string[],waves:string[]}
// Level seeds keep every delivery sequence repeatable.
function random(seed:number){
 return ()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
}
function shuffle<T>(items:T[],next:()=>number){
 for(let i=items.length-1;i>0;i--){const j=Math.floor(next()*(i+1));[items[i],items[j]]=[items[j],items[i]]}
 return items
}
export function createLevel(number:number):Level{
 const next=random(7309+number*917)
 const colors='P B G M'.split(' ').slice(0,number<=5?2:number<=25?3:4)
 const depth=number<=5?1:number<=40?2:3
 const count=number<=5?2+Number(number>=4):colors.length+Number(number>60)+Number(number>85)
 const rings:string[]=[],waves:string[]=[]
 for(let layer=0;layer<depth;layer++){
  const sectors=[...colors]
  while(sectors.length<count)sectors.push(colors[Math.floor(next()*colors.length)])
  const ring=shuffle(sectors,next).join('')
  rings.push(ring)
  // Supply both bottles for every sector before introducing the next locked layer.
  const cards=shuffle([...ring,...ring],next)
  while(cards.length){
   const width=number<=2?1:1+Math.floor(next()*(number<=5?2:3))
   waves.push(cards.splice(0,width).join(''))
  }
 }
 return {name:number<=5?'First colors':number<=25?'Three colors':'Four colors',rings,waves}
}
export const levels:Level[]=Array.from({length:100},(_,i)=>createLevel(i+1))
export const slotCount=5, traySize=5
const sorted=(s:string)=>[...s].sort().join('')
export function validate(level:Level){
 if(!level||!Array.isArray(level.rings)||!Array.isArray(level.waves)||
    !level.rings.length||level.rings.length>3||level.waves.length>36||
    !level.rings.every(r=>typeof r==='string'&&/^[PGMBVO]{1,6}$/.test(r))||
    !level.waves.every(w=>typeof w==='string'&&/^[PGMBVO]{1,3}$/.test(w)))
  throw Error('Use 1–3 rings of 1–6 letters and batches of 1–3 letters.')
 if(sorted(level.rings.join('').repeat(2))!==sorted(level.waves.join('')))
  throw Error('Each sand sector needs two matching bottles.')

}
