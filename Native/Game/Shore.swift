import UIKit

/// Colors shared by the beach board and its result card.
enum Beach {
    static let ink = UIColor(red:0.043,green:0.20,blue:0.28,alpha:1)
    static let sea = UIColor(red:0.05,green:0.44,blue:0.56,alpha:1)
    static let panel = UIColor(red:0.06,green:0.35,blue:0.43,alpha:1)
    static let foam = UIColor(red:0.50,green:0.89,blue:0.87,alpha:1)
    static let pale = UIColor(red:0.84,green:0.95,blue:0.96,alpha:1)
    static let pool = UIColor(red:0.047,green:0.29,blue:0.37,alpha:1)
    static let cream = UIColor(red:1,green:0.95,blue:0.85,alpha:1)
    static let shell = UIColor(red:1,green:0.91,blue:0.75,alpha:1)
    static let plank = UIColor(red:0.66,green:0.44,blue:0.25,alpha:1)
    static let plankDark = UIColor(red:0.44,green:0.27,blue:0.13,alpha:1)
    static let jetty = UIColor(red:0.36,green:0.215,blue:0.10,alpha:1)
    static let earth = UIColor(red:0.29,green:0.165,blue:0.063,alpha:1)
    static let coral = UIColor(red:1,green:0.49,blue:0.36,alpha:1)

    /// The return area sets the tide, so the water is a gauge and never a timer.
    static func tideLine(_ g:Level)->Float {
        if g.lost != nil {return 905}
        let parked = g.stage.lazy.filter{$0 != nil}.count
        return 462+180*Float(parked)/Float(max(1,g.stage.count))
    }

    /// The boardwalk, the pool's edge and the jetty that holds the trays.
    static func boardwalk(gap:Float)->UIImage {
        UIGraphicsImageRenderer(size:CGSize(width:440,height:800)).image { image in
            let c = image.cgContext
            c.translateBy(x:220,y:272)
            func ring(_ r:CGFloat,_ color:UIColor,y:CGFloat = 0){
                color.setFill()
                c.fillEllipse(in:CGRect(x:-r,y:y-r,width:2*r,height:2*r))
            }
            ring(211,ink.withAlphaComponent(0.35),y:6)
            ring(210,plankDark)
            ring(206,plank)
            ring(167,plankDark)
            ring(164,foam)
            ring(161,pool)
            let start = CGFloat(Level.bridge-gap/2), end = start+CGFloat(gap)
            let deck = UIBezierPath()
            deck.addArc(withCenter:.zero,radius:215,startAngle:start,endAngle:end,clockwise:true)
            deck.addArc(withCenter:.zero,radius:161,startAngle:end,endAngle:start,clockwise:false)
            deck.close()
            deck.lineJoinStyle = .round
            deck.lineWidth = 5
            jetty.setStroke();deck.stroke()
            jetty.setFill();deck.fill()
        }
    }

    /// The pool under the sand. It turns with the wheel.
    static func pool(hub:Bool)->UIImage {
        UIGraphicsImageRenderer(size:CGSize(width:440,height:800)).image { image in
            let c = image.cgContext
            c.translateBy(x:220,y:272)
            pool.setFill()
            c.fillEllipse(in:CGRect(x:-159,y:-159,width:318,height:318))
            guard hub else {return}
            foam.setStroke()
            c.setLineWidth(2.4)
            c.strokeEllipse(in:CGRect(x:-20,y:-20,width:40,height:40))
        }
    }

    /// A surfboard in the same place the round tray used to fill.
    static let surfboard = UIGraphicsImageRenderer(size:CGSize(width:72,height:96)).image { _ in
        let board = UIBezierPath(ovalIn:CGRect(x:9,y:22,width:54,height:64))
        cream.setFill();board.fill()
        coral.setStroke();board.lineWidth = 3;board.stroke()
        coral.setFill()
        UIBezierPath(roundedRect:CGRect(x:33.5,y:26,width:5,height:56),cornerRadius:2.5).fill()
    }
}

/// Beach behind the board. The sea is one pre-drawn layer that only slides,
/// so a moving tide costs no redrawing.
final class ShoreView:UIView {
    private let sea = CALayer()
    private let overhang:CGFloat = 120
    private var line:Float?
    private var drawnSize = CGSize.zero

    override init(frame:CGRect) {
        super.init(frame:frame)
        clipsToBounds = true
        contentMode = .redraw
        backgroundColor = Beach.sea
        layer.addSublayer(sea)
    }
    required init?(coder:NSCoder) {nil}

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != drawnSize, bounds.width>0 else {return}
        drawnSize = bounds.size
        let size = CGSize(width:bounds.width+overhang,height:bounds.height+60)
        sea.contents = Self.seaImage(size).cgImage
        sea.bounds = CGRect(origin:.zero,size:size)
        sea.anchorPoint = CGPoint(x:0,y:1)
    }

    /// Eases toward the tide line. `top` and `scale` place board points on screen.
    func update(target:Float,time:Float,top:CGFloat,scale:CGFloat,snap:Bool) {
        let still = UIAccessibility.isReduceMotionEnabled
        let y = snap || line == nil ? target : line!+(target-line!)*0.045
        line = y
        let swell = still ? 0:3*sin(time*1.1), sway = still ? 0:sin(time*0.45)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // The picture's still water ends 46 points above its lower edge.
        sea.position = CGPoint(x:-overhang/2+CGFloat(sway)*24,y:top+CGFloat(y+swell)*scale+46)
        CATransaction.commit()
    }
    /// 0 while the return area is dry, 1 once the water covers it.
    var wet:Float {clamp(((line ?? 0)-515)/45)}

    private static func wave(_ size:CGSize,_ y:CGFloat,_ height:CGFloat,_ phase:CGFloat)->UIBezierPath {
        let path = UIBezierPath()
        path.move(to:.zero)
        path.addLine(to:CGPoint(x:0,y:y))
        for x in stride(from:CGFloat(0),through:size.width+4,by:4) {
            path.addLine(to:CGPoint(x:x,y:y+height*sin(x/27+phase)))
        }
        path.addLine(to:CGPoint(x:size.width+4,y:0))
        path.close()
        return path
    }

    private static func seaImage(_ size:CGSize)->UIImage {
        UIGraphicsImageRenderer(size:size).image { image in
            let c = image.cgContext, edge = size.height-46
            UIColor(red:0.47,green:0.29,blue:0.14,alpha:0.75).setFill()
            wave(size,edge+32,7,0.5).fill()
            UIColor.white.setFill()
            wave(size,edge+8,5.5,0).fill()
            Beach.foam.setFill()
            wave(size,edge,5.5,0.12).fill()
            c.saveGState()
            wave(size,edge-10,5.5,0.3).addClip()
            let colors = [UIColor(red:0.04,green:0.36,blue:0.48,alpha:1).cgColor,
                          UIColor(red:0.08,green:0.53,blue:0.65,alpha:1).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,1])!
            c.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:0,y:edge),options:[])
            UIColor.white.withAlphaComponent(0.055).setStroke()
            for k in 1...9 {
                let line = wave(size,edge-CGFloat(k*k)*9-30,5,CGFloat(k)*0.9)
                line.lineWidth = 5;line.stroke()
            }
            c.restoreGState()
        }
    }

    override func draw(_ rect:CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else {return}
        let colors = [UIColor(red:0.76,green:0.53,blue:0.29,alpha:1).cgColor,
                      UIColor(red:0.90,green:0.71,blue:0.46,alpha:1).cgColor] as CFArray
        let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors,locations:[0,1])!
        c.drawLinearGradient(gradient,start:CGPoint(x:0,y:bounds.height*0.45),end:CGPoint(x:0,y:bounds.height),
                             options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        var seed:UInt32 = 913
        func random()->CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed>>8)/16777216
        }
        for i in 0..<Int(bounds.width*bounds.height/90) {
            let p = CGPoint(x:random()*bounds.width,y:random()*bounds.height), size = 0.7+random()*1.1
            (i%2==0 ? UIColor.white.withAlphaComponent(0.16):Beach.earth.withAlphaComponent(0.14)).setFill()
            c.fillEllipse(in:CGRect(x:p.x,y:p.y,width:size,height:size))
        }
        drawCastle(c,CGPoint(x:bounds.width-42,y:bounds.height-52))
        drawShell(c,CGPoint(x:42,y:bounds.height-56))
    }

    private func drawCastle(_ c:CGContext,_ p:CGPoint) {
        c.saveGState();c.translateBy(x:p.x,y:p.y)
        let light = UIColor(red:0.98,green:0.83,blue:0.58,alpha:1), shade = UIColor(red:0.80,green:0.57,blue:0.33,alpha:1)
        Beach.earth.withAlphaComponent(0.2).setFill()
        c.fillEllipse(in:CGRect(x:-28,y:11,width:56,height:9))
        for (x,y,w) in [(-23.0,-10.0,14.0),(9.0,-10.0,14.0),(-9.0,-24.0,18.0)] {
            light.setFill();c.fill(CGRect(x:x,y:y,width:w,height:15-y))
            shade.setFill();c.fill(CGRect(x:x+w-4,y:y,width:4,height:15-y))
            light.setFill()
            for k in 0..<3 {c.fill(CGRect(x:x+Double(k)*(w-3.4)/2,y:y-4,width:3.4,height:5))}
        }
        light.setFill();c.fill(CGRect(x:-14,y:0,width:28,height:15))
        Beach.earth.withAlphaComponent(0.75).setFill()
        UIBezierPath(roundedRect:CGRect(x:-4.5,y:3,width:9,height:12),byRoundingCorners:[.topLeft,.topRight],
                     cornerRadii:CGSize(width:4.5,height:4.5)).fill()
        c.fill(CGRect(x:-0.7,y:-42,width:1.4,height:15))
        Beach.coral.setFill()
        let flag = UIBezierPath()
        flag.move(to:CGPoint(x:0.7,y:-42));flag.addLine(to:CGPoint(x:12,y:-37.5));flag.addLine(to:CGPoint(x:0.7,y:-33))
        flag.close();flag.fill()
        c.restoreGState()
    }

    private func drawShell(_ c:CGContext,_ p:CGPoint) {
        c.saveGState();c.translateBy(x:p.x,y:p.y);c.rotate(by:-0.3)
        let fan = UIBezierPath()
        fan.move(to:CGPoint(x:0,y:12))
        fan.addCurve(to:CGPoint(x:0,y:-14),controlPoint1:CGPoint(x:-24,y:0),controlPoint2:CGPoint(x:-14,y:-16))
        fan.addCurve(to:CGPoint(x:0,y:12),controlPoint1:CGPoint(x:14,y:-16),controlPoint2:CGPoint(x:24,y:0))
        UIColor(red:1,green:0.85,blue:0.78,alpha:1).setFill();fan.fill()
        UIColor(red:0.85,green:0.56,blue:0.47,alpha:1).setStroke()
        for x in [-8.0,0,8] {
            let rib = UIBezierPath()
            rib.move(to:CGPoint(x:0,y:10));rib.addLine(to:CGPoint(x:x,y:-10));rib.lineWidth = 1.3;rib.stroke()
        }
        c.restoreGState()
    }
}
