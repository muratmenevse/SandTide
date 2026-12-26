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

    private let ink = UIColor(red:0.09,green:0.16,blue:0.32,alpha:1)
    private let gold = UIColor(red:1,green:0.78,blue:0.27,alpha:1)
    private let mint = UIColor.systemMint

    override init(frame:CGRect) {
        super.init(frame:frame)
        isOpaque = false
        backgroundColor = .clear
        accessibilityViewIsModal = true
    }
    required init?(coder:NSCoder) {nil}

    override func draw(_ rect:CGRect) {
        guard let g = level, let ended = g.won ?? g.lost,
              boardFrame.width > 0, let context = UIGraphicsGetCurrentContext() else {return}
        let f = CGFloat(clamp((g.time-ended-0.22)/g.t.cardTime))
        UIColor.black.withAlphaComponent(0.64*f).setFill()
        context.fill(bounds)
        let scale = boardFrame.width/440
        context.saveGState()
        context.translateBy(x:boardFrame.minX,y:boardFrame.minY)
        context.scaleBy(x:scale,y:scale)
        defer {context.restoreGState()}

        let y = CGFloat(356+650*pow(1-Float(f),3)-23*sin(.pi*Float(f)))
        let win = g.won != nil
        let rescue = !win && g.canRescue
        let bonus = win && winCoins > 0 && rewardedWinAvailable
        let extra = rescue || bonus
        let height:CGFloat = extra ? 294:238
        rounded(context,CGRect(x:58,y:y-height/2,width:324,height:height),28,ink)
        line(win ? "✦   ★   ✦" : "\(g.stage.count) / \(g.stage.count)",
             x:220,y:y-(extra ? 105:82),size:27,color:win ? .systemYellow:.systemOrange)
        line(win ? (g.number==Campaign.count ? "Journey complete!" : Level.title(g.number)+" clear!") : "Staging full",
             x:220,y:y-(extra ? 68:47),size:g.art == .watermelon ? 24:27,color:.white)

        if win && winCoins > 0 {
            coinLine(context,text:"+\(winCoins)",x:220,y:y-(extra ? 29:11),size:18,color:gold)
        }
        if rescue {
            line("+1 staging slot for this run",x:220,y:y-29,size:15,color:.white)
            rounded(context,CGRect(x:91,y:y-4,width:258,height:48),15,gold)
            coinLine(context,text:canAffordRescue ? "Continue  ·  \(rescueCost)" : "Get \(rescueCost) to continue",
                     x:220,y:y+20,size:16,color:ink,iconColor:.systemOrange)
            if rewardedRescueAvailable {
                line("Free video rescue",x:220,y:y+61,size:15,color:mint)
            }
        } else if bonus {
            rounded(context,CGRect(x:91,y:y+1,width:258,height:48),15,gold)
            coinLine(context,text:"Watch video  ·  +\(winCoins)",x:220,y:y+25,size:17,color:ink,iconColor:.systemOrange)
        }
        let nextY = y+(extra ? 100:59)
        rounded(context,CGRect(x:102,y:nextY-24,width:236,height:48),18,mint)
        line(win ? (g.number==Campaign.count ? "Replay finale":"Next level"):"Try again",
             x:220,y:nextY,size:20,color:.black)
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
    private func coinLine(_ context:CGContext,text value:String,x:CGFloat,y:CGFloat,size:CGFloat,color:UIColor,iconColor:UIColor? = nil) {
        let attributes:[NSAttributedString.Key:Any] = [
            .font:UIFont.monospacedDigitSystemFont(ofSize:size,weight:.heavy),
            .foregroundColor:color
        ]
        let string = value as NSString
        let width = string.size(withAttributes:attributes).width
        let coinSize:CGFloat = 17
        let start = x-(width+coinSize+7)/2
        (iconColor ?? gold).setFill()
        context.fillEllipse(in:CGRect(x:start,y:y-coinSize/2,width:coinSize,height:coinSize))
        UIColor(red:0.75,green:0.42,blue:0.04,alpha:1).setStroke()
        context.strokeEllipse(in:CGRect(x:start+2,y:y-coinSize/2+2,width:coinSize-4,height:coinSize-4))
        string.draw(at:CGPoint(x:start+coinSize+7,y:y-size*0.62),withAttributes:attributes)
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
