import UIKit

// The stream and the drawing share a moving mouth in bottle-local coordinates.
struct Sipper {
    static let choices = ["Mixed","Wave hose","Honeybee","Elephant"]
    let style:Int
    let power, phase:Float
    let tint:UIColor
    private let ink = UIColor(red:0.045,green:0.085,blue:0.19,alpha:1)
    private var beat:Float { (1+sin(phase))*0.5 }
    let aim:Float
    /// Eyes closed: this elephant has to wait for its wall to open.
    var sleepy = false
    /// 0 to 1 while it wakes up: the eyes pop wide, then settle.
    var wake:Float = 1
    private var tipY:Float {
        if style==2 {return -41-power*(2+5*beat)}
        return style==0 ? -43-5*power*beat : -36-power*(7+5*beat)
    }
    // Bend at the root while keeping the lip tangent to the beam.
    private func center(_ y:Float)->V {
        let root = SuctionBeam.trunkRoot
        guard aim != 0, y < -root else {return V(0,y)}
        let length = -tipY-root
        let u = clamp((-y-root)/length)
        let bend = u*u*(2-u)
        return V(length*sin(aim)*bend,y+length*(1-cos(aim))*bend)
    }
    var mouth:V {center(tipY)}
    private func oval(_ p:V,_ w:Float,_ h:Float,_ fill:UIColor,_ border:CGFloat=0) {
        let rect = CGRect(x:CGFloat(p.x-w/2),y:CGFloat(p.y-h/2),width:CGFloat(w),height:CGFloat(h))
        let path = UIBezierPath(ovalIn:rect)
        fill.setFill();path.fill()
        if border>0 { ink.setStroke();path.lineWidth = border;path.stroke() }
    }
    private let cream = UIColor(red:1,green:0.97,blue:0.88,alpha:1)
    private func face(_ happy:Bool) {
        if style==2 {
            for side:Float in [-1,1] {
                if sleepy {
                    let p = V(9*side,-10), lid = UIBezierPath()
                    lid.move(to:(p-V(3.6,1)).point)
                    lid.addQuadCurve(to:(p+V(3.6,-1)).point,controlPoint:(p+V(0,3.4)).point)
                    lid.lineWidth = 2.2;lid.lineCapStyle = .round;UIColor.black.setStroke();lid.stroke()
                } else {
                    let pop = 1+0.75*sin(.pi*min(1,wake/0.45))*(wake<0.45 ? 1:max(0,1-(wake-0.45)*4))
                    oval(V(9*side,-10),4.8*pop,(happy && wake>=1 ? 1.4:4.8)*pop,.black)
                    if pop>1.05 {oval(V(9*side-1.3*pop,-11.5*pop+1.5),1.6*pop,1.6*pop,.white)}
                }
            }
            return
        }
        for sign:Float in [-1,1] {
            let p = V(13*sign,-12)
            oval(p+V(3*sign,5),7,3.6,UIColor(red:1,green:0.58,blue:0.62,alpha:1))
            if happy {
                let arc = UIBezierPath()
                arc.move(to:(p-V(3,0)).point)
                arc.addQuadCurve(to:(p+V(3,0)).point,controlPoint:(p-V(0,5)).point)
                arc.lineWidth = 2.5;arc.lineCapStyle = .round;ink.setStroke();arc.stroke()
            } else {
                oval(p,6,7.5,ink)
                oval(p-V(0.9,1.5),2,2,.white)
            }
        }
    }
    // The bulge travels from the lip down the length of the hose.
    private func hose(){
        let tip = mouth
        var left = [V](),right = [V]()
        for i in 0...22 {
            let u = Float(i)/22
            let wave = max(0,cos(phase-u*tau))
            let y = tipY+(-SuctionBeam.trunkRoot-tipY)*u
            let base:Float = style==0 ? 6 : style==1 ? 4 : 4.5
            let radius = base+power*wave*wave*(style==0 ? 6:style==2 ? 2.5:4)
            let axis = center(y), offset = unit(aim*(1-u))*radius
            left.append(axis-offset);right.append(axis+offset)
        }
        let outline = UIBezierPath();outline.move(to:left[0].point)
        for p in left.dropFirst(){outline.addLine(to:p.point)}
        for p in right.reversed(){outline.addLine(to:p.point)}
        outline.close();tint.setFill();outline.fill()
        if style != 0 {
            // A single soft tube, with the inner channel visible only during a sip.
            let line = UIBezierPath()
            line.move(to:tip.point)
            for i in 1..<left.count {line.addLine(to:((left[i]+right[i])*0.5).point)}
            line.lineCapStyle = .round
            line.lineWidth = style==2 ? 9:8
            tint.setStroke();line.stroke()
            line.lineWidth = 6
            ink.withAlphaComponent(CGFloat(0.48*power)).setStroke();line.stroke()
            let c = UIGraphicsGetCurrentContext()!
            c.saveGState()
            c.translateBy(x:tip.point.x,y:tip.point.y)
            c.rotate(by:CGFloat(aim))
            let lip:Float = style==2 ? 12:11
            oval(.zero,lip+3*power,10,tint)
            oval(V(0,-1),lip*0.52+3*power,3+power,ink.withAlphaComponent(0.75))
            c.restoreGState()
            return
        }
        outline.lineWidth = 2;ink.setStroke();outline.stroke()
        let glint = UIBezierPath();glint.move(to:(left[0]+V(2,0)).point)
        for p in left.dropFirst(){glint.addLine(to:(p+V(2,0)).point)}
        glint.lineWidth = 2;UIColor.white.withAlphaComponent(0.7).setStroke();glint.stroke()
        let stream = UIBezierPath()
        stream.move(to:tip.point)
        for i in 1..<left.count {stream.addLine(to:((left[i]+right[i])*0.5).point)}
        stream.lineWidth = 6;ink.setStroke();stream.stroke()
        for i in 0..<3 {
            let f = (phase/tau+Float(i)/3).truncatingRemainder(dividingBy:1)
            oval(V(0,tip.y+(-7-tip.y)*f),4,7,.white.withAlphaComponent(CGFloat(power)))
        }
        let w:Float = 30+power*beat*5
        let context = UIGraphicsGetCurrentContext()!
        context.saveGState()
        context.translateBy(x:tip.point.x,y:tip.point.y)
        context.rotate(by:CGFloat(aim))
        oval(.zero,w,10,tint,2);oval(V(0,-1),w-6,5,ink)
        oval(V(-w*0.24,2),w*0.27,1.8,.white)
        context.restoreGState()
    }
    // Stable flecks in the pile keep the sand from flickering as the surface rises.
    private static let grains = UIGraphicsImageRenderer(size:CGSize(width:44,height:36)).image { renderer in
        let c = renderer.cgContext
        for j in 0..<18 { for i in 0..<22 {
            let seed = (i*157+j*73+i*j*37)%103
            c.setFillColor((seed<48 ? UIColor.black:UIColor.white).withAlphaComponent(CGFloat(seed%23)/100).cgColor)
            c.fillEllipse(in:CGRect(x:2*i,y:2*j,width:2,height:2))
        }}
    }
    private func belly(_ fill:Float,_ time:Float,_ b:Bottle?,_ flights:[Flight],_ duration:Float, size:V = V(1,1)) {
        let c = UIGraphicsGetCurrentContext()!
        c.saveGState()
        c.translateBy(x:0,y:-2)
        c.scaleBy(x:CGFloat(size.x),y:CGFloat(size.y))
        c.translateBy(x:0,y:2)
        let glass = UIBezierPath()
        if style==2 {
            // The striped arch expands with the belly.
            glass.move(to:CGPoint(x:-20,y:11))
            glass.addCurve(to:CGPoint(x:20,y:11),controlPoint1:CGPoint(x:-20,y:-6.3),controlPoint2:CGPoint(x:20,y:-6.3))
            glass.addLine(to:CGPoint(x:20,y:17))
            glass.addCurve(to:CGPoint(x:0,y:32),controlPoint1:CGPoint(x:20,y:28),controlPoint2:CGPoint(x:14,y:32))
            glass.addCurve(to:CGPoint(x:-20,y:17),controlPoint1:CGPoint(x:-14,y:32),controlPoint2:CGPoint(x:-20,y:28))
            glass.close()
        } else {
            glass.append(UIBezierPath(ovalIn:CGRect(x:-20,y:-2,width:40,height:34)))
        }
        cream.setFill();glass.fill()
        let height = 32-34*fill
        let age = time-(b?.last ?? -10)
        c.saveGState();glass.addClip()
        if style==2 {
            tint.withAlphaComponent(0.74).setStroke()
            let stripes = UIBezierPath()
            stripes.lineWidth = 1.5
            for i in -3...3 {
                let x = CGFloat(i)*5.4
                stripes.move(to:CGPoint(x:x,y:-2))
                stripes.addQuadCurve(to:CGPoint(x:x*0.84,y:33),controlPoint:CGPoint(x:x*1.13,y:18))
            }
            stripes.stroke()
        }
        if fill>0 {
            let surface = UIBezierPath()
            for i in -22...22 {
                let x = Float(i)
                let crest = 1.8*sin(x*0.23+time*15)*exp(-age*6)
                let y = height+crest-1.4*exp(-x*x/65)
                if i == -22 {surface.move(to:V(x,y).point)} else {surface.addLine(to:V(x,y).point)}
            }
            surface.addLine(to:V(22,34).point);surface.addLine(to:V(-22,34).point)
            tint.setFill();surface.fill()
            c.saveGState();surface.addClip()
            Self.grains.draw(at:CGPoint(x:-22,y:-3));c.restoreGState()
            surface.lineWidth = 1.6;UIColor.white.withAlphaComponent(0.85).setStroke();surface.stroke()
            if age<0.15 {
                let f = age/0.15
                oval(V(-3-6*f,height-6*sin(.pi*f)),2.6,2.6,tint)
                oval(V(4+5*f,height-4*sin(.pi*f)),2,2,.white)
            }
        }
        c.restoreGState()
        glass.lineWidth = 3.4
        ink.withAlphaComponent(0.85).setStroke()
        glass.stroke()
        glass.lineWidth = 1.4
        cream.setStroke()
        glass.stroke()
        c.restoreGState()
        guard let b else {return}
        // Continue the same flight from the lip through the trunk to the pile.
        for flight in flights where flight.b === b {
            let q = ((time-flight.at)/duration-Flight.trunkEntry)/(1-Flight.trunkEntry)
            guard q>=0 else {continue}
            let u = clamp(q/0.7)
            let wave = u+0.11*sin(phase-tau*u)*sin(.pi*u)
            let fall = clamp((q-0.7)/0.3)
            let point = center(tipY+(-2-tipY)*wave+(height+2)*size.y*fall*fall)
            let spread = 1.4+fall*5
            let x = sin(flight.at*81)*spread
            oval(point+V(x,0),3.8,4.2,tint)
            oval(point+V(x-0.5,-1),1.9,1.9,.white)
            oval(point+V(-x,-2),2,2,tint)
        }
    }
    // The ears keep their size throughout a ride. Only the tummy inflates.
    private func toy(_ fill:Float,_ capacity:Int,_ time:Float,_ b:Bottle?,_ flights:[Flight],_ duration:Float) {
        let tier = max(-1,min(1,Float(capacity-50)/10))
        let age = time-(b?.last ?? -10)
        let bounce = 0.04*sin(28*age)*exp(-10*age)
        var size = V(0.77+0.10*tier+0.70*fill+bounce,0.77+0.05*tier+0.42*fill-bounce)
        if style==2 {size.x = 0.90+0.10*tier+0.55*fill+bounce}
        let base = 34*size.y-2
        let bee = style==1
        let blink = (time+Float(b?.side ?? 0)).truncatingRemainder(dividingBy:4.3)
        // One continuous silhouette, with a small pair of ears or wings.
        let c = UIGraphicsGetCurrentContext()!
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:1.6),blur:2,color:ink.withAlphaComponent(0.36).cgColor)
        c.beginTransparencyLayer(in:CGRect(x:-46,y:-58,width:92,height:110),auxiliaryInfo:nil)
        if bee {
            for sign:Float in [-1,1] {
                let flap = 0.16*sin(time*14)
                c.saveGState()
                c.translateBy(x:CGFloat(sign*22),y:-5)
                c.rotate(by:CGFloat(sign*(0.65+flap)))
                oval(V(0,-8),19,30,UIColor(red:0.8,green:0.96,blue:1,alpha:1))
                c.restoreGState()
            }
            oval(V(0,base/2),40*size.x+10,base+12,tint)
            let head = UIBezierPath(roundedRect:CGRect(x:-24,y:-31,width:48,height:35),cornerRadius:17)
            tint.setFill();head.fill()
            cream.withAlphaComponent(0.32).setFill();head.fill()
            for sign:Float in [-1,1] {oval(V(10*sign,-28),5,9,ink.withAlphaComponent(0.65))}
            hose()
        } else {
            let sideLength = CGFloat(base)+28
            let half = sideLength/2
            for side:CGFloat in [-1,1] {
                c.saveGState()
                c.translateBy(x:side*(half-3),y:-12)
                c.scaleBy(x:side,y:1)
                c.rotate(by:CGFloat(0.08*power*sin(phase)))
                let ear = CGFloat(1+0.13*tier)
                c.scaleBy(x:ear,y:ear)
                let fan = UIBezierPath()
                fan.move(to:CGPoint(x:-3,y:-9))
                fan.addCurve(to:CGPoint(x:13,y:-8),controlPoint1:CGPoint(x:6,y:-16),controlPoint2:CGPoint(x:13,y:-14))
                fan.addCurve(to:CGPoint(x:0,y:11),controlPoint1:CGPoint(x:14,y:2),controlPoint2:CGPoint(x:10,y:14))
                fan.close()
                tint.setFill();fan.fill()
                oval(V(6,-1),8,15,UIColor(red:1,green:0.76,blue:0.73,alpha:1))
                c.restoreGState()
            }
            let body = UIBezierPath(roundedRect:CGRect(x:-half,y:-24,width:sideLength,height:sideLength),cornerRadius:8)
            tint.setFill();body.fill()
            hose()
        }
        face(blink>4.16 || fill>0.94)
        belly(fill,time,b,flights,duration,size:size)
        c.endTransparencyLayer()
        c.restoreGState()
    }
    func draw(_ image:UIImage, fill:Float,capacity:Int,time:Float,bottle:Bottle?,flights:[Flight],duration:Float) {
        let c = UIGraphicsGetCurrentContext()!
        if style != 0 {
            toy(fill,capacity,time,bottle,flights,duration)
        } else {
            c.saveGState()
            c.clip(to:CGRect(x:-28,y:-26,width:56,height:64))
            image.draw(in:CGRect(x:-36,y:-48,width:72,height:96))
            c.restoreGState()
            oval(V(0,-19),42,14,tint,2)
            hose()
        }
    }
}
