import UIKit

extension SIMD2 where Scalar==Float {
    var point: CGPoint {CGPoint(x:CGFloat(x),y:CGFloat(y))}
}
let hub = V(220,272)
let palette = [UIColor(red:0.255,green:0.73,blue:1,alpha:1),UIColor(red:1,green:0.322,blue:0.522,alpha:1),
               UIColor(red:1,green:0.74,blue:0.18,alpha:1),UIColor(red:0.14,green:0.89,blue:0.61,alpha:1),
               UIColor(red:0.64,green:0.43,blue:1,alpha:1)]
final class Board: UIView {
    private let hub = V(220,272)
    var level: Level! {didSet {wallRevision = -1}}
    static let logicalHeight:CGFloat = 882
    /// Centers of the three power squares under Up Next.
    static func powerCenter(_ i:Int)->V {V(Float(112+108*i),844)}
    struct PowerSlot {
        var unlocked = false, used = false, free = false, selected = false
        var cost = 0, unlockLevel = 0
    }
    var powers = [PowerSlot](repeating:PowerSlot(),count:3)
    var hearts = Hearts.max
    var heartTimer:String?
    /// A short orange line after a tap that did nothing, then it fades.
    private(set) var warning:(text:String,at:Float)?
    func warn(_ text:String){warning = (text,level.time)}
    private var hintShown:(text:String,at:Float)?
    private var wallRevision = -1
    var coinBalance = 0
    var winCoins = 0
    var rescueCost = 75
    var rewardedRescueAvailable = false
    var rewardedWinAvailable = false
    var canAffordRescue:Bool {coinBalance >= rescueCost}
    private let gold = UIColor(red:1,green:0.78,blue:0.27,alpha:1)
    private let dockInk = Beach.ink
    /// How far the tide has reached over the return area, 0 to 1.
    var wet:Float = 0
    private let dockEdge = Beach.foam
    private let steel = Beach.pale
    static let previewY:Float = 775
    private var walls:UIImage?
    private func dividerPath(_ g:Level)->UIBezierPath {
        let path = UIBezierPath()
        path.lineCapStyle = .round
        if g.illustrated {
            // Join crossings between adjacent cells, keeping junctions connected.
            let n = Level.n
            let offsets = [V(0,-0.775),V(0.775,0),V(0,0.775),V(-0.775,0)]
            for i in 0..<(g.chamber.count-n-1) where g.chamber[i]>0 {
                let a = g.chamber[i]
                if a==g.chamber[i+1] && a==g.chamber[i+n] && a==g.chamber[i+n+1] {continue}
                let ids = [a,g.chamber[i+1],g.chamber[i+n+1],g.chamber[i+n],a]
                let center = Level.point(i)+V(repeating:0.775)
                let edges = (0..<4).filter {ids[$0] != ids[$0+1] && ids[$0+1]>0 && ids[$0]>0}
                if edges.count==2 {
                    path.move(to:(center+offsets[edges[0]]).point)
                    path.addLine(to:(center+offsets[edges[1]]).point)
                } else {
                    for e in edges {
                        path.move(to:center.point)
                        path.addLine(to:(center+offsets[e]).point)
                    }
                }
            }
        } else {
            for side in g.colors.indices {
                let radial = unit((Float(side)+0.5)*g.span-tau/4)
                path.move(to:(radial*23).point)
                path.addLine(to:(radial*126).point)
            }
        }
        return path
    }
    private func drawWalls(_ g:Level) {
        if wallRevision != g.wallRevision {
            wallRevision = g.wallRevision
            let path = dividerPath(g)
            walls = path.isEmpty ? nil : UIGraphicsImageRenderer(size:CGSize(width:264,height:264)).image { image in
                let context = image.cgContext
                context.translateBy(x:132,y:132)
                Beach.ink.setStroke()
                path.lineWidth = 7
                path.stroke()
                UIColor(red:0.72,green:0.58,blue:0.40,alpha:1).setStroke()
                path.lineWidth = 5.2
                path.stroke()

                context.addPath(path.cgPath.copy(strokingWithWidth:3.3,lineCap:.round,lineJoin:.round,miterLimit:2))
                context.clip()
                let silver = [
                    Beach.cream.cgColor,
                    UIColor(red:0.93,green:0.82,blue:0.64,alpha:1).cgColor,
                    UIColor.white.cgColor,
                    Beach.shell.cgColor
                ]
                if let sheen = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                                          colors:silver as CFArray,locations:[0,0.39,0.61,1]) {
                    context.drawLinearGradient(sheen,start:CGPoint(x:-100,y:-120),end:CGPoint(x:100,y:120),
                                               options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                }
            }
        }
        local(hub,g.rotation,(18+g.t.sandSpan)/126){walls?.draw(in:box(.zero,264,264))}
    }
    var quick = true
    private let art = ["B","P"].map { prefix in (0...10).map { UIImage(named:prefix+String($0))! } }
    private let tray = Beach.surfboard
    private var ctx:CGContext {UIGraphicsGetCurrentContext()!}
    private func box(_ p:V,_ w:Float,_ h:Float)->CGRect {
        CGRect(x:CGFloat(p.x-w/2),y:CGFloat(p.y-h/2),width:CGFloat(w),height:CGFloat(h))
    }
    private func pill(_ p:V,_ w:Float,_ h:Float,_ color:UIColor,_ radius:CGFloat=3){
        color.setFill();UIBezierPath(roundedRect:box(p,w,h),cornerRadius:radius).fill()
    }
    private func text(_ s:String,_ p:V,_ size:Float,_ color:UIColor = .white){
        let attrs:[NSAttributedString.Key:Any] = [.font:UIFont.monospacedDigitSystemFont(ofSize:CGFloat(size),weight:.heavy),.foregroundColor:color]
        let str = s as NSString, bounds = str.size(withAttributes:attrs)
        str.draw(at:CGPoint(x:p.point.x-bounds.width/2,y:p.point.y-bounds.height/2),withAttributes:attrs)
    }
    /// White text with an ink edge, readable over both sand and water.
    private func outlined(_ s:String,_ p:V,_ size:Float,_ color:UIColor = .white){
        for k in 0..<8 {text(s,p+unit(Float(k)*tau/8)*size*0.12,size,Beach.ink)}
        text(s,p,size,color)
    }
    private func local(_ p:V,_ angle:Float,_ scale:Float = 1,_ draw:()->Void){
        ctx.saveGState();ctx.translateBy(x:CGFloat(p.x),y:CGFloat(p.y));ctx.rotate(by:CGFloat(angle))
        ctx.scaleBy(x:CGFloat(scale),y:CGFloat(scale));draw();ctx.restoreGState()
    }
    var look = UserDefaults.standard.object(forKey:"animalStyle") as? Int ?? 3
    func sipper(_ s:Int,_ design:Int,_ b:Bottle?,sleepy:Bool = false,wake:Float = 1)->Sipper {
        Sipper(style:2,power:b?.suction ?? 0,
               phase:(b?.age ?? 0)*tau*level.t.suctionHz,tint:palette[s],aim:b?.aim ?? 0,sleepy:sleepy,wake:wake)
    }
    /// Sleeps while its sand is behind a wall, and wakes with a hop when it opens.
    private func bottle(_ s:Int,_ left:Int,_ p:V,_ scale:Float,_ a:Float=0,_ b:Bottle?=nil,design:Int=0,capacity:Int?=nil){
        let t = level.t
        let sleepy = level.asleep(s), wake = sleepy ? nil:level.waking(s)
        let still = UIAccessibility.isReduceMotionEnabled
        local(p,a,scale){
            if let k = wake, !still {
                // A startled hop with a squash on landing.
                let hop = k<0.5 ? sin(.pi*k/0.5):0
                let squash = k>=0.5 && k<0.75 ? 0.12*sin(.pi*(k-0.5)/0.25):0
                ctx.translateBy(x:0,y:CGFloat(-16*hop))
                ctx.scaleBy(x:CGFloat(1+squash),y:CGFloat(1-squash))
            }
            let total = b?.capacity ?? capacity ?? left
            let fill = b?.fill ?? clamp(1-Float(left)/Float(total))
            let image = art[s%2][Int(fill*10)]
            let shape = sipper(s,b?.design ?? design,b,sleepy:sleepy,wake:still ? 1:wake ?? 1)
            let now = level.time
            shape.draw(image,fill:fill,capacity:total,time:now,bottle:b,flights:level.flights,duration:t.flightTime)
            // Count one display unit at the trunk and one when the flight lands.
            var displayedLeft = left*2
            if let b, b.pending>0 {
                displayedLeft += b.pending*2
                for flight in level.flights where flight.b === b && now-flight.at>=t.flightTime*Flight.trunkEntry {
                    displayedLeft -= 1
                }
            }
            let age = level.time-(b?.last ?? -10)
            let pulse = 1+t.pulse*sin(.pi*clamp(age/t.pulseTime))
            if age<0.11 {text("✦",shape.mouth+V(10,0),12)}
            if shape.style != 0 {
                local(V(33,5),-a) {
                    pill(.zero,displayedLeft>=100 ? 34:26,19,palette[s],9.5)
                    pill(.zero,displayedLeft>=100 ? 31:23,16,UIColor(red:0.035,green:0.08,blue:0.18,alpha:1),8)
                    text(String(displayedLeft),.zero,13*pulse)
                }
                return
            }
            local(V(0,12),-a){
                ctx.setShadow(offset:.zero,blur:4,color:UIColor.black.cgColor)
                text(String(displayedLeft),.zero,18*pulse)
            }
        }
    }
    var showBeam = false
    private func drawBeams(_ g:Level) {
        guard showBeam, g.illustrated, !g.ended else {return}
        let scale = (18+g.t.sandSpan)/126
        for b in g.belt where b.launchWait<=0 && b.age>=g.t.jumpTime && b.left>0 && b.angle<g.departure {
            local(hub,b.angle,scale) {
                UIBezierPath(ovalIn:box(.zero,252,252)).addClip()
                let pivot = CGFloat(g.beam.pivot)
                ctx.translateBy(x:pivot,y:0)
                ctx.rotate(by:CGFloat(b.aim))
                ctx.translateBy(x:-pivot,y:0)
                let tint = palette[b.side]
                // Use the pickup coordinate system with the positive X axis toward the trunk.
                for fraction:Float in [1,0.7,0.4,0.15] {
                    let near = g.beam.width(at:g.beam.pivot)
                    let path = UIBezierPath()
                    path.move(to:V(g.beam.pivot,-near).point)
                    let angle = CGFloat(atan(g.beam.slope))
                    let radius = CGFloat(g.beam.radius)
                    path.addArc(withCenter:CGPoint(x:CGFloat(g.beam.capCenter),y:0),radius:radius,
                                startAngle:angle - .pi/2,endAngle:.pi/2-angle,clockwise:false)
                    path.addLine(to:V(g.beam.pivot,near).point)
                    path.close()
                    path.apply(CGAffineTransform(scaleX:1,y:CGFloat(fraction)))
                    tint.withAlphaComponent(fraction==1 ? 0.16:0.08).setFill()
                    path.fill()
                    if fraction==1 {
                        UIColor.black.withAlphaComponent(0.55).setStroke()
                        path.lineWidth = 2.6
                        path.stroke()
                        UIColor.white.withAlphaComponent(0.95).setStroke()
                        path.lineWidth = 1.1
                        path.stroke()
                    }
                }
            }
        }
        local(hub,g.rotation,scale) {
            for p in g.pickups {pill(p,2.6,2.6,.white)}
        }
    }
    private func drawStaging(_ g:Level){
        let slotWidth:Float = min(82,Level.stageSpacing(g.stage.count)-8)
        for i in g.stage.indices {
            let position = g.stagePosition(i)
            let reserved = i>=Level.spaces
            let outline = UIBezierPath(roundedRect:box(position,slotWidth,82),cornerRadius:16)
            Beach.jetty.setFill()
            outline.fill()
            Beach.panel.withAlphaComponent(CGFloat(wet)).setFill()
            outline.fill()
            (reserved ? gold:Beach.shell.withAlphaComponent(0.6)).setStroke()
            outline.lineWidth = 1.6
            if g.stage[i]==nil {outline.setLineDash([3,4],count:2,phase:0)}
            outline.stroke()
        }
    }
    private func drawDeliveryRows(_ g:Level){
        let incoming = g.upcoming
        text(incoming.isEmpty ? "LAST ELEPHANTS":"UP NEXT  ·  \(g.waitingCount) LEFT",V(220,743),12,
             Beach.earth)
        if incoming.isEmpty {
            text("—",V(220,Self.previewY),16,Beach.earth)
            return
        }
        // The next ones pop in once the moving shift has left their spots.
        let refill = ease((g.time-g.shiftAt-Level.shiftPause-0.18)/0.35)
        for item in incoming {
            let p = V(Level.dock(item.slot).x,Self.previewY+6)
            ctx.saveGState()
            ctx.setAlpha(0.82*CGFloat(refill))
            let waits = !g.isOpen(item.color)
            bottle(item.color,item.capacity,p,0.72*(0.6+0.4*refill))
            ctx.restoreGState()
            if refill>=1 {drawWake(g,color:item.color,at:p,size:0.72)}
        }
        text("↑",V(390,Self.previewY+4),18,Beach.earth)
    }

    /// Carries an elephant from Up Next into its dock with a hop and a squash.
    private func drawArrival(_ g:Level,slot i:Int,color s:Int,dock:V){
        let t = level.t, a = g.arrival(i)
        if a>=1 {
            // A short ring of sparks marks each landing.
            let after = clamp((g.time-g.shiftAt-Level.shiftPause-Float(i)*Level.shiftStagger-Level.shiftRise)/0.3)
            let landing:Float = after<1 ? sin(.pi*after):0
            local(dock,0){
                ctx.scaleBy(x:CGFloat(1+0.12*landing),y:CGFloat(1-0.12*landing))
                bottle(s,g.sizes[i],.zero,t.deliveryScale,design:g.designs[i])
            }
            if after<1 && g.shiftAt>0 && !UIAccessibility.isReduceMotionEnabled {
                for k in 0..<7 {
                    let q = dock+unit(Float(k)*tau/7)*(30+24*after)
                    pill(q,6*(1-after),6*(1-after),k%2==0 ? palette[s]:.white)
                }
            }
            return
        }
        // Until it moves, it waits where it sat in Up Next.
        let start = V(dock.x,Self.previewY+6)
        if UIAccessibility.isReduceMotionEnabled {
            ctx.saveGState();ctx.setAlpha(CGFloat(a))
            bottle(s,g.sizes[i],dock,t.deliveryScale,design:g.designs[i])
            ctx.restoreGState();return
        }
        // Overshoot a little past the dock, then settle back.
        let u = a-1, f = 1+2.7*u*u*u+1.7*u*u
        let p = start+(dock-start)*f
        ctx.saveGState()
        ctx.setAlpha(CGFloat(0.64+0.36*a))
        local(p,0.14*sin(.pi*a)*(i==0 ? -1:i==2 ? 1:0)){
            ctx.scaleBy(x:CGFloat(1-0.1*sin(.pi*a)),y:CGFloat(1+0.14*sin(.pi*a)))
            bottle(s,g.sizes[i],.zero,0.72+(t.deliveryScale-0.72)*a,design:g.designs[i])
        }
        ctx.restoreGState()
    }
    /// A "!" and a ring of sparks in its color as it wakes up.
    private func drawWake(_ g:Level,color s:Int,at p:V,size:Float = 1){
        guard let k = g.waking(s), !g.asleep(s) else {return}
        let pop = ease(min(1,k/0.25)), fade = 1-clamp((k-0.7)/0.3)
        ctx.saveGState();ctx.setAlpha(CGFloat(fade))
        let mark = p+V(0,-52-10*pop)*size
        pill(mark,22*pop*size,26*pop*size,palette[s],CGFloat(11*pop*size))
        if pop>0.3 {text("!",mark+V(0,1)*size,19*pop*size,.white)}
        if !UIAccessibility.isReduceMotionEnabled {
            let r = 22+36*sqrt(k)
            for j in 0..<8 {
                let q = p+V(0,-8)*size+unit(Float(j)*tau/8+0.3)*r*size
                pill(q,6*(1-k)*size,6*(1-k)*size,j%2==0 ? palette[s]:.white,3)
            }
        }
        ctx.restoreGState()
    }
    /// Letters drift up from a sleeping elephant's head and fade.
    private func drawSnore(_ g:Level,at p:V,size:Float = 1){
        for k in 0..<3 {
            let f = (g.time*0.55+Float(k)/3).truncatingRemainder(dividingBy:1)
            let q = p+V(20+10*f+4*sin(f*6+Float(k)),-30-26*f)*size
            ctx.saveGState();ctx.setAlpha(CGFloat(sin(.pi*f)))
            outlined("z",q,(10+5*f)*size)
            ctx.restoreGState()
        }
    }
    /// Hints show for a few seconds and fade. A failed tap shows an orange warning instead.
    private func drawHint(_ g:Level,_ hint:String){
        if let warning, g.time-warning.at<2.4 {
            let fade = 1-clamp((g.time-warning.at-1.8)/0.6)
            let pop = ease(clamp((g.time-warning.at)/0.12))
            local(V(220,506),0,0.85+0.15*pop){
                ctx.saveGState();ctx.setAlpha(CGFloat(fade))
                let width = Float((warning.text as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:15,weight:.heavy)]).width)+34
                pill(.zero,width,30,UIColor.systemOrange,15)
                text(warning.text,.zero,15,dockInk)
                ctx.restoreGState()
            }
            return
        }
        if hintShown?.text != hint {hintShown = (hint,g.time)}
        let age = g.time-(hintShown?.at ?? 0)
        let fade = clamp(age/0.25)*(1-clamp((age-4)/0.6))
        guard fade>0 else {return}
        ctx.saveGState();ctx.setAlpha(CGFloat(fade))
        outlined(hint,V(220,506),15)
        ctx.restoreGState()
    }
    private func drawHearts(_ p:V){
        let red = UIColor(red:1,green:0.36,blue:0.45,alpha:1)
        pill(p,83,24,dockInk,12)
        if let heart = UIImage(systemName:"heart.fill")?.withTintColor(red,renderingMode:.alwaysOriginal) {
            heart.draw(in:box(p+V(-31,0),16,15))
        }
        let label = hearts>=Hearts.max ? "Full" : heartTimer.map{"\(hearts) · \($0)"} ?? String(hearts)
        text(hearts>=Hearts.max ? "\(hearts)" : label,p+V(7,0),hearts>=Hearts.max ? 14:12,hearts>0 ? .white:.systemOrange)
    }
    /// Three squares under Up Next. Each power works once, for this level only.
    private func drawPowers(_ g:Level){
        guard g.illustrated else {return}
        let icons = ["tray.full.fill","square.stack.3d.down.forward.fill","bolt.circle.fill"]
        let names = ["TRAY","SPACE","GIANT"]
        for (i,slot) in powers.enumerated() {
            let p = Self.powerCenter(i)
            let selected = slot.selected
            let pulse:Float = selected ? 1+0.05*sin(g.time*9):1
            local(p,0,pulse){
                pill(.zero,88,58,Beach.panel,16)
                let outline = UIBezierPath(roundedRect:box(.zero,88,58),cornerRadius:16)
                outline.lineWidth = selected ? 2.4:1.4
                (selected ? gold:slot.unlocked && !slot.used ? dockEdge:dockEdge.withAlphaComponent(0.4)).setStroke()
                outline.stroke()
                ctx.saveGState()
                if !slot.unlocked || slot.used {ctx.setAlpha(0.38)}
                let tint = slot.unlocked ? (i==2 ? gold:UIColor.systemMint):steel
                if let icon = UIImage(systemName:icons[i])?.withTintColor(tint,renderingMode:.alwaysOriginal) {
                    let size = icon.size, k = 22/max(size.width,size.height)
                    icon.draw(in:box(V(-24,-6),Float(size.width*k),Float(size.height*k)))
                }
                if i<2 {text("+1",V(12,-14),13,slot.unlocked ? .white:steel)}
                text(names[i],V(12,i<2 ? 0:-7),10,slot.unlocked ? .white:steel)
                ctx.restoreGState()
                // Price, free, used or the level that unlocks it.
                if !slot.unlocked {
                    pill(V(0,18),66,17,dockInk,8.5)
                    text("LEVEL \(slot.unlockLevel)",V(0,18),10,steel)
                } else if slot.used {
                    pill(V(0,18),66,17,dockInk,8.5)
                    text("✓ USED",V(0,18),10,.systemMint)
                } else if slot.free {
                    pill(V(0,18),66,17,.systemMint,8.5)
                    text("FREE",V(0,18),11,dockInk)
                } else {
                    pill(V(0,18),66,17,dockInk,8.5)
                    Coin.draw(in:box(V(-14,18),12,12),context:ctx)
                    text(String(slot.cost),V(6,18),11,gold)
                }
            }
        }
        if let burst = g.giantAt, g.time-burst.time<0.9, !UIAccessibility.isReduceMotionEnabled {
            let k = (g.time-burst.time)/0.9
            let u = unit(g.rotation), q = burst.at*((18+g.t.sandSpan)/126)
            let center = hub+u*q.x+V(-u.y,u.x)*q.y
            ctx.saveGState();ctx.setAlpha(CGFloat(1-k))
            for j in 0..<14 {
                let d = center+unit(Float(j)*tau/14)*(20+90*sqrt(k))
                pill(d,9*(1-k)+2,9*(1-k)+2,j%2==0 ? palette[burst.color]:gold,5)
            }
            ctx.restoreGState()
        }
    }
    /// Says why the row is empty: the shift is done, or nothing is unlocked yet.
    private func drawShiftNotice(_ g:Level){
        let since = g.time-g.shiftAt
        let changing = since<Level.shiftPause+0.12
        let waiting = !g.ended && g.waitingCount>0 && g.delivered.allSatisfy{$0==nil}
        guard changing || waiting else {return}
        let pop = changing ? ease(since/0.14)*(1-ease((since-Level.shiftPause)/0.12)) : 1
        guard pop>0.01 else {return}
        local(V(220,680),0,0.7+0.3*pop){
            ctx.saveGState();ctx.setAlpha(CGFloat(pop))
            pill(.zero,292,38,changing ? gold:dockInk,19)
            text(changing ? "All sent!  Next up  ↑":"Clear sand to unlock more",.zero,16,changing ? dockInk:.white)
            ctx.restoreGState()
        }
    }

    override func draw(_ rect:CGRect) {
        let g = level!,t = g.t
        ctx.scaleBy(x:bounds.width/440,y:bounds.height/Self.logicalHeight)
        drawBeams(g)
        drawWalls(g)
        let end = Level.bridge-t.beltGap/2
        for i in 0..<80 {
            let a = g.orbit+Float(i)*tau/80
            let delta = wrapped(a-end)
            if delta > -0.03 && delta<t.beltGap+0.03 {continue}
            local(hub+unit(a)*t.beltRadius,a){
                if i%4==0 {
                    for sign:Float in [-1,1] {
                        local(V(2.6*sign,0),-sign*0.65){pill(.zero,7.8,2.6,Beach.shell)}
                    }
                } else {pill(V(-3,0),37,1.5,Beach.plankDark.withAlphaComponent(0.75))}
            }
        }
        func slot(_ i:Int)->Float {end+t.beltGap*(Float(i)+0.5)/Float(g.plates)}
        for i in 0..<g.plates {
            let a = slot(i)
            local(hub+unit(a)*184.5,a) {
                pill(.zero,44,9,UIColor.black.withAlphaComponent(0.23))
                if i<g.available {
                    pill(.zero,44,10,Beach.cream,5);pill(.zero,34,2.6,Beach.coral,1.3)
                }
            }
        }
        for (i,item) in g.returns.enumerated(){
            let f = ease((g.time-item.at)/t.trayReturnTime),a = slot(g.available+i)
            let pos = hub+unit(item.angle)*t.beltRadius*(1-f)+unit(a)*184.5*f
            local(pos,a){tray.draw(in:box(.zero,56,76-63*f))}
        }
        text("LEVEL  "+String(g.number),V(111,22),15,steel)
        text(String(g.mass.filter{$0==0}.count)+" / "+String(g.mass.count),V(111,44),18)
        if g.illustrated {
            let tier = Campaign.tier(g.number), marked = tier == .hard || tier == .finale
            text(Level.title(g.number),V(216,marked ? 24:31),16,.white)
            if marked {text(tier == .hard ? "HARD":"FINALE",V(216,43),11,gold)}
        } else {for i in 1...t.campaign.count {
            let active = i==g.number
            pill(V(220+Float(i-3)*17,32),active ? 13:9,active ? 13:9,
                 active ? .systemYellow : i<g.number ? .systemMint : steel.withAlphaComponent(0.42),7)
        }}
        // Free trays, beside the trays themselves.
        let trayLabel = hub+unit(Level.bridge-0.13)*238
        pill(trayLabel,58,36,dockInk.withAlphaComponent(0.9),12)
        text(String(g.available)+"/"+String(g.plates),trayLabel+V(0,-5),15,g.available>0 ? .systemMint:.systemOrange)
        text("TRAYS",trayLabel+V(0,10),8,steel)
        pill(V(321,17),83,24,dockInk,12)
        Coin.draw(in:box(V(290,17),17,17),context:ctx)
        text(String(coinBalance),V(327,17),14,gold)
        drawHearts(V(321,44))
        drawStaging(g)
        drawDeliveryRows(g)
        for (i,item) in g.delivered.enumerated() {
            let dock = Level.dock(i)
            guard let s = item else {
                let outline = UIBezierPath(roundedRect:box(dock,82,72),cornerRadius:17)
                Beach.plankDark.withAlphaComponent(0.45).setFill();outline.fill()
                outline.setLineDash([3,4],count:2,phase:0)
                Beach.shell.withAlphaComponent(0.6).setStroke();outline.stroke()
                continue
            }
            pill(dock,82,72,Beach.plankDark,17)
            drawArrival(g,slot:i,color:s,dock:dock)
            if g.arrival(i)>=1 {
                if g.asleep(s) {drawSnore(g,at:dock)}
                drawWake(g,color:s,at:dock)
            }
        }
        drawShiftNotice(g)
        for (i,item) in g.stage.enumerated(){
            guard let b = item else {continue}
            let f = ease(b.age/t.returnTime)
            let start = hub+unit(b.angle)*t.beltRadius
            let target = g.stagePosition(i)
            let pos = start+(target-start)*f-V(0,22*sin(.pi*f))
            let scale = (t.beltBottleScale+(t.storageScale-t.beltBottleScale)*f)
            bottle(b.side,b.left,pos,scale,wrapped(b.angle-tau/4)*(1-f),design:b.design,capacity:b.capacity)
            if f>=1 {
                if g.asleep(b.side) {drawSnore(g,at:pos,size:0.8)}
                drawWake(g,color:b.side,at:pos,size:0.8)
            }
        }
        for b in g.belt {
            if b.launchWait>0 {
                bottle(b.side,b.left,b.origin,0.55,design:b.design,capacity:b.capacity)
                continue
            }
            let f = ease(b.age/t.jumpTime),u = unit(b.angle)
            let p = b.origin*(1-f)+(hub+u*t.beltRadius)*f-V(0,16*sin(.pi*f))
            let angle = wrapped(b.angle-tau/4)*f
            let pop = b.pop<0 ? 0 : clamp((g.time-b.pop)/t.popTime)
            let originScale:Float = b.origin.y==498 ? 0.55 : t.deliveryScale
            let scale = (originScale*(1-f)+t.beltBottleScale*f)*(1-ease((pop-0.44)/0.56))
            ctx.saveGState()
            if g.underBridge(b.angle) {
                // Occlude the rider and its tray together behind the fixed plates.
                let visible = UIBezierPath(rect:CGRect(x:0,y:0,width:440,height:800))
                visible.move(to:hub.point)
                visible.addLine(to:(hub+unit(end)*320).point)
                visible.addLine(to:(hub+unit(end+t.beltGap)*320).point)
                visible.close()
                visible.usesEvenOddFillRule = true
                visible.addClip()
            }
            if scale>0.01 {
                local(p,angle,scale){tray.draw(in:box(.zero,72,96))}
                let d = 0.17*sin(2*tau*min(pop,0.5))
                local(p,0){ctx.scaleBy(x:CGFloat(1+d),y:CGFloat(1-d));bottle(b.side,b.left,.zero,scale,angle,b)}
            }
            ctx.restoreGState()
            if pop>0 {
                let r = (g.won==nil ? Float(40):65)*sqrt(pop)
                for i in 0..<Int(t.sparks) {
                    let q = p+unit(Float(i)*2.4)*r*(1+0.22*sin(Float(i)*17))
                    let size:Float = (i%3==0 ? 8:4)*(1-pop)
                    pill(q,size,size,i%2==0 ? .systemYellow : .white)
                }
            }
        }
        for f in g.flights {
            let b = f.b, a = b.angle, u = unit(a), v = V(-u.y,u.x)
            let from = atan2(f.from.y,f.from.x), delta = wrapped(a-from)
            let progress = (g.time-f.at)/t.flightTime
            let shape = sipper(b.side,b.design,b)
            let tip = shape.mouth*t.beltBottleScale
            for j in -2...2 {
                let q = clamp(progress+Float(j)*0.016*sin(.pi*progress))
                if q>=Flight.trunkEntry {continue}
                let travel = q/Flight.trunkEntry
                let length = hypot(f.from.x,f.from.y)
                let mouthRadius = t.beltRadius+tip.y
                // Accelerate along the arc while lifting toward the lip.
                // Keep the stream narrow where it meets the trunk.
                let lift = ease(travel*1.32)
                let sweep = travel*travel*(2-travel)
                let fan = sin(.pi*travel)
                let theta = from+delta*sweep-0.09*fan
                let spread = Float(j)*1.3+1.4*sin(7*q+f.at*37)
                let depth = length+(mouthRadius-length)*lift+spread*fan
                let pos = hub+unit(theta)*depth-v*(tip.x*sweep)
                let size = 2.4*t.grainScale
                pill(pos,size,size,j==0 ? .white:palette[b.side])
            }
        }
        drawPowers(g)
        let hint:String
        if powers[2].selected {hint = "Tap an awake elephant for the giant"}
        else if let i = powers.prefix(2).firstIndex(where:{$0.selected}) {
            hint = "Tap again: \(i==0 ? "+1 tray":"+1 space") for \(powers[i].cost) coins"
        }
        else if g.available==0 {hint = "Wait for a tray to return"}
        else if g.delivered.contains(where:{$0.map{g.asleep($0)} ?? false}) {hint = "Sleepy elephants wait until their sand opens"}
        else if let artHint = g.artHint {hint = artHint}
        else if g.stage.contains(where:{$0 != nil}) {hint = "Tap a parked elephant to send it again"}
        else if g.delivered.compactMap({$0}).count>1 {hint = "Choose an elephant"}
        else if g.belt.isEmpty {hint = g.number==1 ? "Tap the elephant to start" : "Tap an elephant or turn the wheel"}
        else {hint = "Turn the wheel to match the sand"}
        if !g.ended {drawHint(g,hint)}

    }
}
