import {t} from './tuning'
export class Sound {
 private ctx?:BaseAudioContext
 private bus?:GainNode
 private hiss?:GainNode
 private nextTick=0
 enabled=true
 // QA can drive the same graph with an offline clock.
 offlineTime=0
 get now(){return this.ctx instanceof AudioContext?this.ctx.currentTime:this.offlineTime}
 start(context?:BaseAudioContext){
  if(this.ctx instanceof AudioContext&&this.ctx.state==='suspended')void this.ctx.resume()
  if(this.ctx||!this.enabled)return
  const a=this.ctx=context??new AudioContext()
  this.bus=a.createGain();this.bus.connect(a.destination)
  const buffer=a.createBuffer(1,a.sampleRate*2,a.sampleRate)
  const samples=buffer.getChannelData(0)
  for(let i=0;i<samples.length;i++)samples[i]=Math.random()*2-1
  const noise=a.createBufferSource(),filter=a.createBiquadFilter()
  noise.buffer=buffer;noise.loop=true
  filter.type='bandpass';filter.frequency.value=t.hissHz
  this.hiss=a.createGain();this.hiss.gain.value=0
  noise.connect(filter).connect(this.hiss).connect(this.bus);noise.start()
  this.filter=filter
 }
 private filter?:BiquadFilterNode
 mute(muted:boolean){
  if(!this.bus)return
  if(!this.enabled)this.bus.gain.setValueAtTime(0,this.now)
  else this.bus.gain.setTargetAtTime(muted?0:1,this.now,.009)
 }
 pour(count:number){
  if(!this.hiss)return
  this.filter!.frequency.setValueAtTime(t.hissHz,this.now)
  this.hiss.gain.setTargetAtTime(t.hiss*Math.min(1,count/32),this.now,t.hissFade)
 }
 private note(hz:number,volume:number,duration:number,end=hz,delay=0){
  if(!this.ctx||!this.bus||!this.enabled||!volume)return
  const a=this.ctx,o=a.createOscillator(),g=a.createGain(),at=this.now+delay
  o.frequency.setValueAtTime(hz,at)
  o.frequency.linearRampToValueAtTime(end,at+duration*.6)
  g.gain.setValueAtTime(0,at)
  g.gain.linearRampToValueAtTime(volume,at+Math.min(.005,duration/3))
  g.gain.exponentialRampToValueAtTime(.00001,at+duration)
  o.connect(g).connect(this.bus);o.start(at);o.stop(at+duration)
 }
 click(hz:number){this.note(hz,t.tick,t.tickTime*2,hz*1.3)}
 land(fill:number){
  if(this.now<this.nextTick)return
  this.nextTick=this.now+t.tickGap
  this.note(t.tickHz+fill*t.pitchRise,t.tick,t.tickTime)
 }
 pop(){
  this.note(t.popHz*.6,t.pop,t.popTimeSound,t.popHz*2)
  this.note(t.popHz*2,t.pop*.4,t.popTimeSound)
 }
 win(){
  ;[1,1.25,1.5,2].forEach((r,i)=>this.note(t.chimeHz*r,t.chime,t.chimeTime,t.chimeHz*r,i*t.chimeStep))
 }
}
