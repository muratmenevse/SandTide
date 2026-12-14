import {Capacitor} from '@capacitor/core'
import {Haptics as Native, ImpactStyle, NotificationType} from '@capacitor/haptics'
import {t} from './tuning'
type Event='pourTick'|'rotateTick'|'tubePop'|'win'|'lose'

export class Haptics {
 enabled=true
 private next=0
 private degrees=0
 rotate(delta:number){
  this.degrees+=Math.abs(delta)
  if(this.degrees>=t.rotateDegrees){
   this.degrees%=t.rotateDegrees
   this.emit('rotateTick')
  }
 }
 emit(event:Event,flow=1){
  if(!this.enabled)return
  const now=performance.now()
  if(event==='pourTick'||event==='rotateTick'){
   if(now<this.next)return
   this.next=now+(event==='pourTick'?Math.max(50,t.pourGap)/Math.max(.1,Math.min(1,flow)):16)
  }else this.next=now+100
  if(Capacitor.isNativePlatform()){
   const style=event==='lose'?ImpactStyle.Heavy:event==='tubePop'?ImpactStyle.Medium:ImpactStyle.Light
   const result=event==='win'?Native.notification({type:NotificationType.Success}):Native.impact({style})
   void result.catch(()=>{})
  }else{
   const patterns={pourTick:t.pourMs,rotateTick:t.rotateMs,tubePop:t.popMs,
    win:[t.winMs,t.winGap,t.winMs,t.winGap,t.winMs*2],lose:t.loseMs}
   navigator.vibrate?.(patterns[event])
  }
 }
}
