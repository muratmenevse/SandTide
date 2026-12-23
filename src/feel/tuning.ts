// Durations in seconds except haptic timings (ms). Distances in 440 × 800 game units.
export const defaults = {
 beltGap:0.38, beltShadow:25,
 packing:0.82, pickupEdge:0.08, suctionHz:1.44, suctionGlow:11, shade:0.22, highlight:0.24, tumble:0.39, slide:0.24,
 flow:25.2, ramp:1.5, spread:9, gravity:990, sparkle:0.18,
 bounce:0.16, wobble:3, dust:0.23, glint:0.14, pulse:0.12,
 freeze:0.06, squash:0.20, stretch:0.16, popTime:0.59, sparks:30,
 shake:2.1, finalBoost:1.45, cardTime:0.65, cardBounce:1.8,
 sandSpan:135, wheelRadius:160, beltRadius:190, beltEdge:209, storageScale:0.85, deliveryScale:1.08, beltWidth:22, beltBottleScale:0.8, beltSpeed:29.9, suctionMin:50, suctionMax:50, maxRide:12, landingOffset:0.38, bottleSpacing:0.5, jumpTime:0.38, trayReturnTime:0.65, exitFade:0.9, returnTime:0.7, transferTime:0.85, flightTime:0.966667, unlockTime:0.65, rotationSpeed:155,
 grainSpeed:45, grainSize:2, streamWidth:10, dustSpeed:45, dustTime:0.23, dustSize:3,
 scatterSpeed:65, scatterTime:0.22, sparkSpeed:200, sparkSize:5,
 wobbleSpeed:17, wobbleDecay:6, shakeTime:0.28, pulseTime:0.1,
 hiss:0.12, hissHz:3200, hissFade:0.055, tick:0.056, tickHz:560,
 pitchRise:570, tickTime:0.075, tickGap:0.073, pop:0.2, popHz:520,
 popTimeSound:0.19, chime:0.125, chimeHz:660, chimeStep:0.115,
 chimeTime:0.42, 
 pourMs:6, pourGap:50, rotateMs:4, rotateDegrees:5, popMs:32,
 winMs:25, winGap:55, loseMs:65
}
export const t={...defaults}
export function configure(config:unknown){
 if(!config || typeof config!=='object' || Array.isArray(config))return
 for(const key of Object.keys(t) as (keyof typeof t)[]){
  if(!Object.prototype.hasOwnProperty.call(config,key))continue
  const value=(config as Record<string,unknown>)[key]
  if(typeof value==='number' && Number.isFinite(value))
   t[key]=key==='packing'?Math.min(1,Math.max(.25,value)):Math.max(['popTime','cardTime','ramp','flow','beltSpeed','transferTime','flightTime','unlockTime','rotationSpeed','rotateDegrees','shakeTime','pulseTime','hissFade','tickTime','popTimeSound','chimeTime'].includes(key)?0.01:0,Math.min(value,defaults[key]*4))
 }
}
