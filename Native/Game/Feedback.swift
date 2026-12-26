import AVFoundation
import CoreHaptics
import UIKit

final class Feedback {
    let t:Tuning
    private let audio = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
    private var players = [AVAudioPlayerNode]()
    private let hiss = AVAudioPlayerNode()
    private var sounds = [AVAudioPCMBuffer]()
    private var engine: CHHapticEngine?
    private var voice = 0
    private var lastTap: Double = -1, lastTick: Double = -1, lastTurn: Double = -1, accentUntil:Double = -1
    var sound = !UserDefaults.standard.bool(forKey:"silent") {
        didSet {UserDefaults.standard.set(!sound,forKey:"silent");audio.mainMixerNode.outputVolume = sound ? 1:0}
    }
    var touch = !UserDefaults.standard.bool(forKey:"noTouch") {
        didSet {UserDefaults.standard.set(!touch,forKey:"noTouch")}
    }
    init(_ t:Tuning) {
        self.t = t
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for i in 0...6 {
            let p = i==0 ? hiss : AVAudioPlayerNode()
            audio.attach(p);audio.connect(p,to:audio.mainMixerNode,format:format)
            if i>0 {players.append(p)}
        }
        for i in 0...10 {sounds.append(tone(t.tickHz+t.pitchRise*Float(i)/10,0.075,0.09))}
        sounds.append(tone(t.popHz,0.2,0.32))
        sounds.append(tone(250,0.065,0.13))
        for ratio:Float in [1,1.25,1.5] {sounds.append(tone(t.chimeHz*ratio,0.32,0.23))}
        if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.resetHandler = { [weak self] in DispatchQueue.main.async { self?.resume() } }
            engine?.stoppedHandler = { [weak self] _ in
                DispatchQueue.main.async { if UIApplication.shared.applicationState == .active {self?.resume()} }
            }
        }
        resume()
    }
    func resume(){
        if !audio.isRunning {try? audio.start()}
        audio.mainMixerNode.outputVolume = sound ? 1:0
        if audio.isRunning && !hiss.isPlaying {
            hiss.volume = 0
            hiss.scheduleBuffer(tone(0,1,1),at:nil,options:.loops)
            hiss.play()
        }
        try? engine?.start()
    }
    func pause(){hiss.volume = 0;audio.pause();engine?.stop(completionHandler:nil)}
    private func tone(_ hz:Float,_ length:Float,_ volume:Float)->AVAudioPCMBuffer {
        let n = Int(length*44100)
        let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(n))!
        buffer.frameLength = AVAudioFrameCount(n)
        let samples = buffer.floatChannelData![0]
        var noise:Float = 0
        for i in 0..<n {
            let x = Float(i)/44100, phase = tau*hz*x
            noise = noise*0.65+Float.random(in:-0.35...0.35)
            let envelope = min(1,x*700)*exp(-6*x/length)
            samples[i] = hz==0 ? noise : volume*envelope*(sin(phase)+0.25*sin(2*phase))
        }
        return buffer
    }
    private func play(_ i:Int){
        guard sound,audio.isRunning else {return}
        let p = players[voice];voice = (voice+1)%players.count
        p.scheduleBuffer(sounds[i],at:nil,options:.interrupts);p.play()
    }
    enum Haptic {case pourTick,rotateTick,tubePop,win,lose}
    private func tap(_ kind:Haptic){
        guard touch,let engine else {return}
        let strength:Float, sharpness:Float
        switch kind {
        case .pourTick: strength = 0.18;sharpness = 0.45
        case .rotateTick: strength = 0.13;sharpness = 0.78
        case .tubePop: strength = 0.65;sharpness = 0.65
        case .win: strength = 0.77;sharpness = 0.7
        case .lose: strength = 0.72;sharpness = 0.15
        }
        let times = kind == .win ? [0,Double(t.winGap)/1000,Double(t.winGap)*2/1000] : [0]
        let events = times.map { CHHapticEvent(eventType:.hapticTransient,parameters:[
            CHHapticEventParameter(parameterID:.hapticIntensity,value:strength),
            CHHapticEventParameter(parameterID:.hapticSharpness,value:sharpness)],relativeTime:$0) }
        do {
            let pattern = try CHHapticPattern(events:events,parameters:[])
            try engine.makePlayer(with:pattern).start(atTime:CHHapticTimeImmediate)
        } catch {try? engine.start()}
    }
    func flow(_ count:Int){
        let f = min(1,Float(count)/28)
        hiss.volume += (t.hiss*f-hiss.volume)*0.15
        let now = CACurrentMediaTime()
        if count>0 && now>accentUntil && now-lastTap>max(Double(t.pourGap)/1000,1/Double(6+10*f)) {
            lastTap = now;tap(.pourTick)
        }
    }
    /// A bright tick for each coin that reaches the balance.
    func coin(){tap(.pourTick);play(10)}
    func handle(_ cue:Cue){
        let now = CACurrentMediaTime()
        switch cue {
        case .lose: tap(.lose);play(12)
        case .send,.stage: play(12)
        case .rotate: if now-lastTurn>0.055 && now>accentUntil {tap(.rotateTick);lastTurn = now}
        case .land(let f): if now-lastTick>Double(t.tickGap) {play(Int(clamp(f)*10));lastTick = now}
        case .pop: accentUntil = now+0.16;tap(.tubePop);play(11)
        case .win:
            accentUntil = now+0.4;tap(.win);play(11)
            for i in 0..<3 {
                DispatchQueue.main.asyncAfter(deadline:.now()+Double(t.chimeStep)*Double(i+1)){[weak self] in self?.play(13+i)}
            }
        }
    }
}
