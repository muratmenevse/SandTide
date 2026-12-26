import UIKit

/// The result card owns the entire screen while a run has ended, so taps cannot
/// reach the game controls behind its translucent backdrop.
final class ResultOverlay: UIView {
    var level: Level?
    var boardFrame = CGRect.zero
    var winCoins = 0
    var rescueCost = 75
    var canAffordRescue = false
    var rewardedRescueAvailable = false
    var rewardedWinAvailable = false
    var onTap: ((SIMD2<Float>) -> Void)?

    private let ink = Beach.ink
    private let amber = UIColor(red:0.72,green:0.40,blue:0.02,alpha:1)
    private let gold = UIColor(red:1,green:0.78,blue:0.27,alpha:1)

    override init(frame:CGRect) {
        super.init(frame:frame)
        isOpaque = false
        backgroundColor = .clear
        accessibilityViewIsModal = true
    }
    required init?(coder:NSCoder) {nil}

    var bonusCoins = 0
    var bonusAt: Float?
    var balance = 0
    var hearts = Hearts.max

    enum Action {case rescueCoins, rescueVideo, bonusVideo, next}
    private let header = SIMD2<Float>(290,17)

    /// Card layout in board points. The card rises from below as the run ends.
    private struct Layout {
        var top:Float, height:Float
        var rescue = false, bonus = false, coins = false
        var title:Float {top+(coins ? 36:rescue ? 70:70)}
        var coin:SIMD2<Float> {SIMD2(220,top+98)}
        var amount:Float {top+152}
        var bonusButton:Float {top+206}
        var rescueButton:Float {top+147}
        var rescueVideo:Float {top+188}
        var next:Float {top+height-40}
    }
    private func layout(_ g:Level)->Layout? {
        guard let ended = g.won ?? g.lost else {return nil}
        let f = clamp((g.time-ended-0.22)/g.t.cardTime)
        let y = 356+650*pow(1-f,3)-23*sin(.pi*f)
        let win = g.won != nil
        let coins = win && winCoins > 0
        let bonus = coins && bonusAt == nil && rewardedWinAvailable
        let rescue = !win && g.canRescue
        let height:Float = win ? (coins ? (bonus ? 316:246):150) : (rescue ? 284:170)
        return Layout(top:y-height/2,height:height,rescue:rescue,bonus:bonus,coins:coins)
    }

    /// The moment the first coin leaves the card for the balance at the top.
    private func flightStart(_ g:Level)->Float? {
        guard let won = g.won, winCoins > 0 else {return nil}
        return won+0.22+g.t.cardTime+0.55
    }
    private static let flightTime:Float = 0.7, stagger:Float = 0.07
    private func flights(_ amount:Int,from start:Float,_ time:Float)->[(k:Float,index:Int)] {
        let count = min(10,max(1,amount))
        return (0..<count).map {(clamp((time-start-Float($0)*Self.stagger)/Self.flightTime),$0)}
    }
    /// Coins already credited that have not reached the balance yet.
    func unlanded(_ g:Level)->Int {
        var waiting = 0
        if let start = flightStart(g) {
            let landed = flights(winCoins,from:start,g.time).filter{$0.k>=1}.count
            waiting += winCoins-winCoins*landed/min(10,max(1,winCoins))
        }
        if let at = bonusAt, bonusCoins > 0 {
            let landed = flights(bonusCoins,from:at+0.35,g.time).filter{$0.k>=1}.count
            waiting += bonusCoins-bonusCoins*landed/min(10,max(1,bonusCoins))
        }
        return waiting
    }
    /// How many coins have landed so far, for a tick on each.
    func landedCount(_ g:Level)->Int {
        var landed = 0
        if let start = flightStart(g) {landed += flights(winCoins,from:start,g.time).filter{$0.k>=1}.count}
        if let at = bonusAt, bonusCoins > 0 {landed += flights(bonusCoins,from:at+0.35,g.time).filter{$0.k>=1}.count}
        return landed
    }

    func action(at p:SIMD2<Float>, _ g:Level)->Action? {
        guard let ended = g.won ?? g.lost, g.time-ended>0.9, abs(p.x-220)<140, let l = layout(g) else {return nil}
        if l.rescue && abs(p.y-l.rescueButton)<24 {return .rescueCoins}
        if l.rescue && rewardedRescueAvailable && abs(p.y-l.rescueVideo)<19 {return .rescueVideo}
        if l.bonus && abs(p.y-l.bonusButton)<30 {return .bonusVideo}
        if abs(p.y-l.next)<24 {return .next}
        return nil
    }

    override func draw(_ rect:CGRect) {
        guard let g = level, let ended = g.won ?? g.lost, let l = layout(g),
              boardFrame.width > 0, let context = UIGraphicsGetCurrentContext() else {return}
        let f = CGFloat(clamp((g.time-ended-0.22)/g.t.cardTime))
        UIColor(red:0.02,green:0.12,blue:0.16,alpha:0.62*f).setFill()
        context.fill(bounds)
        let scale = boardFrame.width/440
        context.saveGState()
        context.translateBy(x:boardFrame.minX,y:boardFrame.minY)
        context.scaleBy(x:scale,y:scale)
        defer {context.restoreGState()}
        let win = g.won != nil
        let top = CGFloat(l.top)
        rounded(context,CGRect(x:58,y:top,width:324,height:CGFloat(l.height)),28,Beach.cream)
        drawWater(context,CGRect(x:58,y:top,width:324,height:CGFloat(l.height)),g.time)
        if l.coins {drawPrize(context,g,l)}
        if win {
            line(g.number==Campaign.count ? "Journey complete!" : Level.title(g.number)+" clear!",
                 x:220,y:CGFloat(l.title),size:g.art == .watermelon ? 24:26,color:ink)
            if !l.coins {line("Well played!",x:220,y:CGFloat(l.title)+34,size:16,color:Beach.sea)}
        } else {
            line("Return area full  ·  \(g.stage.count) / \(g.stage.count)",x:220,y:top+36,size:16,color:amber)
            line("The tide came in!",x:220,y:CGFloat(l.title),size:27,color:ink)
        }
        if l.rescue {
            line("+1 return space for this run",x:220,y:top+103,size:15,color:ink)
            rounded(context,CGRect(x:91,y:CGFloat(l.rescueButton)-24,width:258,height:48),15,gold)
            coinLine(canAffordRescue ? "Continue  ·  🪙 \(rescueCost)" : "Get 🪙 \(rescueCost) to continue",
                     x:220,y:CGFloat(l.rescueButton),size:16,color:ink)
            if rewardedRescueAvailable {
                line("Free video rescue",x:220,y:CGFloat(l.rescueVideo),size:15,color:Beach.sea)
            }
        }
        if l.bonus {
            let b = CGFloat(l.bonusButton)
            let glow = 0.5+0.5*sin(CGFloat(g.time)*5)
            rounded(context,CGRect(x:84-3*glow,y:b-30-3*glow,width:272+6*glow,height:60+6*glow),18,gold.withAlphaComponent(0.35))
            rounded(context,CGRect(x:84,y:b-30,width:272,height:60),18,gold)
            line("▶  WATCH VIDEO · DOUBLE IT",x:220,y:b-12,size:12,color:ink)
            coinLine("🪙 \(winCoins)  →  🪙 \(winCoins*2)",x:220,y:b+11,size:20,color:ink)
            // A ×2 badge on the corner.
            context.saveGState()
            context.translateBy(x:342,y:b-28);context.rotate(by:0.25)
            rounded(context,CGRect(x:-22,y:-13,width:44,height:26),13,.systemPink)
            line("×2",x:0,y:0,size:15,color:.white)
            context.restoreGState()
        }
        rounded(context,CGRect(x:102,y:CGFloat(l.next)-24,width:236,height:48),18,ink)
        let retry = hearts < Hearts.max && g.number > Hearts.freeThrough ? "Try again  ·  ♥ \(hearts)" : "Try again"
        line(win ? (g.number==Campaign.count ? "Replay finale":"Next level"):retry,
             x:220,y:CGFloat(l.next),size:20,color:.white)
        drawFlights(context,g,l)
    }

    /// Shallow water along the bottom of the card.
    private func drawWater(_ context:CGContext,_ card:CGRect,_ time:Float) {
        context.saveGState()
        UIBezierPath(roundedRect:card,cornerRadius:28).addClip()
        let drift = UIAccessibility.isReduceMotionEnabled ? 0:CGFloat(time)*0.9
        for (lift,color) in [(CGFloat(56),Beach.foam.withAlphaComponent(0.55)),(48,Beach.foam)] {
            let water = UIBezierPath()
            water.move(to:CGPoint(x:card.minX,y:card.maxY))
            for x in stride(from:card.minX,through:card.maxX+4,by:4) {
                water.addLine(to:CGPoint(x:x,y:card.maxY-lift+5*sin(x/22+drift+lift)))
            }
            water.addLine(to:CGPoint(x:card.maxX+4,y:card.maxY));water.close()
            color.setFill();water.fill()
        }
        context.restoreGState()
    }

    /// A big shining coin that pops in, then pays out to the balance at the top.
    private func drawPrize(_ context:CGContext,_ g:Level,_ l:Layout) {
        guard let won = g.won else {return}
        let still = UIAccessibility.isReduceMotionEnabled
        let since = g.time-won-0.22-g.t.cardTime*0.55
        let pop = clamp(since/0.35)
        let overshoot = pop<1 ? 1+0.25*sin(.pi*pop) : 1
        let c = CGPoint(x:CGFloat(l.coin.x),y:CGFloat(l.coin.y))
        guard pop>0 else {return}
        context.saveGState()
        context.translateBy(x:c.x,y:c.y)
        // Slow rays behind the coin.
        let turn = still ? 0:CGFloat(g.time)*0.6
        UIColor(red:1,green:0.76,blue:0.22,alpha:0.5*CGFloat(pop)).setFill()
        for k in 0..<12 {
            let a = turn+CGFloat(k)*(.pi/6)
            let ray = UIBezierPath()
            ray.move(to:.zero)
            ray.addLine(to:CGPoint(x:cos(a-0.13)*64,y:sin(a-0.13)*64))
            ray.addLine(to:CGPoint(x:cos(a+0.13)*64,y:sin(a+0.13)*64))
            ray.close();ray.fill()
        }
        let r = CGFloat(34*overshoot*Float(pop))
        context.setShadow(offset:.zero,blur:18,color:gold.withAlphaComponent(0.8).cgColor)
        Coin.draw(in:CGRect(x:-r,y:-r,width:2*r,height:2*r),context:context)
        context.setShadow(offset:.zero,blur:0,color:nil)
        // A glint sweeps across every 1.6 seconds.
        if !still {
            let sweep = CGFloat((g.time-won).truncatingRemainder(dividingBy:1.6)/0.5)
            if sweep<1 {
                context.saveGState()
                context.addEllipse(in:CGRect(x:-r,y:-r,width:2*r,height:2*r));context.clip()
                context.rotate(by:-0.6)
                UIColor.white.withAlphaComponent(0.55).setFill()
                context.fill(CGRect(x:-r*1.6+sweep*r*3.2,y:-r*1.5,width:r*0.35,height:r*3))
                context.restoreGState()
            }
            // Twinkles around the coin.
            for k in 0..<5 {
                let t = (g.time*0.9+Float(k)/5).truncatingRemainder(dividingBy:1)
                let a = CGFloat(k)*1.26+0.4
                let p = CGPoint(x:cos(a)*CGFloat(46+10*t),y:sin(a)*CGFloat(46+10*t))
                let s = CGFloat(6*sin(.pi*t))
                UIColor.white.withAlphaComponent(0.9).setFill()
                UIBezierPath(ovalIn:CGRect(x:p.x-s/2,y:p.y-s/2,width:s,height:s)).fill()
            }
        }
        context.restoreGState()
        let total = winCoins+(bonusAt == nil ? 0:bonusCoins)
        coinLine("+\(total)",x:220,y:CGFloat(l.amount),size:30,color:amber)
        if bonusAt != nil {
            context.saveGState()
            context.translateBy(x:290,y:CGFloat(l.amount)-6);context.rotate(by:0.2)
            rounded(context,CGRect(x:-22,y:-13,width:44,height:26),13,.systemPink)
            line("×2",x:0,y:0,size:15,color:.white)
            context.restoreGState()
        }
    }

    /// Coins fly from the card to the balance, which counts up as each one lands.
    private func drawFlights(_ context:CGContext,_ g:Level,_ l:Layout) {
        guard let start = flightStart(g) else {return}
        var trips = flights(winCoins,from:start,g.time).map{($0.k,$0.index)}
        if let at = bonusAt, bonusCoins > 0 {trips += flights(bonusCoins,from:at+0.35,g.time).map{($0.k,$0.index)}}
        guard g.time >= start-0.1 else {return}
        // The balance sits above the dimmed board while it fills.
        let shown = balance-unlanded(g)
        let pulse = CGFloat(1+0.12*sin(Float.pi*pulsePhase(g)))
        context.saveGState()
        context.translateBy(x:321,y:17);context.scaleBy(x:pulse,y:pulse)
        rounded(context,CGRect(x:-46,y:-14,width:92,height:28),14,ink)
        gold.setStroke()
        let edge = UIBezierPath(roundedRect:CGRect(x:-46,y:-14,width:92,height:28),cornerRadius:14)
        edge.lineWidth = 1.5;edge.stroke()
        Coin.draw(in:CGRect(x:-40,y:-10,width:20,height:20),context:context)
        line("\(shown)",x:8,y:0,size:16,color:gold)
        context.restoreGState()
        let from = l.coin, to = header
        let control = SIMD2<Float>(from.x+120,min(from.y,to.y)+40)
        for (k,index) in trips where k>0 && k<1 {
            let e = k*k*(3-2*k)
            let a = (1-e)*(1-e), b = 2*(1-e)*e, c = e*e
            let p = from*a+control*b+to*c+SIMD2(Float(index%3-1)*8,0)*(1-e)
            let size = CGFloat(30-12*e)
            Coin.draw(in:CGRect(x:CGFloat(p.x)-size/2,y:CGFloat(p.y)-size/2,width:size,height:size),context:context)
        }
    }
    private func pulsePhase(_ g:Level)->Float {
        guard let start = flightStart(g) else {return 0}
        var landings = flights(winCoins,from:start,g.time).map{start+Float($0.index)*Self.stagger+Self.flightTime}
        if let at = bonusAt, bonusCoins > 0 {
            landings += flights(bonusCoins,from:at+0.35,g.time).map{at+0.35+Float($0.index)*Self.stagger+Self.flightTime}
        }
        guard let last = landings.filter({$0<=g.time}).max() else {return 0}
        return clamp((g.time-last)/0.18)
    }

    private func rounded(_ context:CGContext,_ rect:CGRect,_ radius:CGFloat,_ color:UIColor) {
        color.setFill()
        UIBezierPath(roundedRect:rect,cornerRadius:radius).fill()
    }
    private func line(_ value:String,x:CGFloat,y:CGFloat,size:CGFloat,color:UIColor) {
        let attributes:[NSAttributedString.Key:Any] = [
            .font:UIFont.monospacedDigitSystemFont(ofSize:size,weight:.heavy),
            .foregroundColor:color
        ]
        let text = value as NSString
        let bounds = text.size(withAttributes:attributes)
        text.draw(at:CGPoint(x:x-bounds.width/2,y:y-bounds.height/2),withAttributes:attributes)
    }
    private func coinLine(_ value:String,x:CGFloat,y:CGFloat,size:CGFloat,color:UIColor) {
        let text = Coin.text(value,font:.monospacedDigitSystemFont(ofSize:size,weight:.heavy),color:color)
        let bounds = text.size()
        text.draw(at:CGPoint(x:x-bounds.width/2,y:y-bounds.height/2))
    }

    override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?) {
        guard let touch = touches.first, boardFrame.width > 0 else {return}
        let point = touch.location(in:self)
        let scale = 440/boardFrame.width
        let p = SIMD2<Float>(Float((point.x-boardFrame.minX)*scale),
                             Float((point.y-boardFrame.minY)*scale))
        onTap?(p)
    }
}
