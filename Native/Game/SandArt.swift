import Foundation

enum SandArt:Int, CaseIterable {
    case flower = 6, watermelon, butterfly
    var name:String {
        switch self {
        case .flower:return "Flower"
        case .watermelon:return "Watermelon"
        case .butterfly:return "Butterfly"
        }
    }
    var colors:[Int] {
        switch self {
        case .flower:return [0,1,2]
        case .watermelon:return [3,1,1]
        case .butterfly:return [0,1,3,3,2]
        }
    }
    /// Regions in clearing order. Regions in one group are open together.
    var groups:[[Int]] {
        self == .butterfly ? [[0,1],[2,3],[4]] : [[0],[1],[2]]
    }
    var capacity:[Int] {
        switch self {
        case .flower:return [100,100,50]
        case .watermelon:return [50,50,50]
        case .butterfly:return [50,50,50,50,50]
        }
    }
    // The silhouette only determines the initial sand and divider layout.
    func sample(_ p:V)->(region:Int,shade:Float)? {
        let r = hypot(p.x,p.y), a = atan2(p.y,p.x)
        guard r<=126 else {return nil}
        switch self {
        case .flower:
            if r<31 {return (2,r>27 ? -0.14:0.06)}
            let lobe = cos(8*a)
            let edge = 52+61*sqrt(max(0,(1+lobe)/2))
            if r<edge {return (1,r>edge-4 ? 0.17 : -0.14+0.2*r/110)}
            return (0,-0.1+0.07*cos(a*8))
        case .watermelon:
            if r>=98 {
                if r<105 {return (0,0.39)}
                return (0,-0.19+0.09*sin(a*17+r*0.08))
            }
            let slice = p.x < 0 ? 1 : 2
            for (radius,count) in [(Float(39),6),(Float(77),11)] {
                let d = wrapped(a*Float(count)+radius)/Float(count)
                let x = d*radius/4.4, y = (r-radius)/8
                if x*x+y*y<1 {return (slice,-0.72)}
            }
            return (slice,r>92 ? 0.17:0)
        case .butterfly:
            let x = abs(p.x),y = p.y
            if (x*x/109+y*y/4900<1) || hypot(x,y+66)<13 ||
                (y < -67 && y > -97 && abs(x+(y+67)*0.68)<2) ||
                hypot(x-20,y+97)<5 {return (4,0)}
            guard x>12 else {return nil}
            func ellipse(_ dx:Float,_ dy:Float,_ w:Float,_ h:Float,_ angle:Float)->Float {
                let u = ((x-dx)*cos(angle)+(y-dy)*sin(angle))/w
                let v = ((y-dy)*cos(angle)-(x-dx)*sin(angle))/h
                return u*u+v*v
            }
            let upper = ellipse(59,-40,69,39,-0.69)
            let lower = ellipse(46,41,54,34,0.95)
            let wing = min(upper,lower)
            guard wing<1 else {return nil}
            let side = p.x<0 ? 0:1
            if wing<0.43 {return (side+2,wing<0.26 ? 0.04:-0.13)}
            let pearl = hypot(x-93,y+42)<6 || hypot(x-61,y-79)<5 || hypot(x-48,y+81)<5
            return (side,pearl ? 0.46 : wing>0.87 ? -0.17:0)
        }
    }
}

extension Level {
    static func title(_ number:Int)->String {
        Campaign.name(number)
    }
    var artHint:String? {
        if let pattern {
            let last = colors.count-1
            if released[last]>=0 {return "Collect the center"}
            switch pattern.shape {
            case .twin:
                return released[2]<0 && released[3]<0 ? "Clear either rim color to open its side" : "Clear both sides to unlock the center"
            case .split:
                if mass[0]>0 {return released[1]<0 ? "Clear half the rim to open one side" : "Finish the rim to open the other side"}
                return mass[1]+mass[2]>0 ? "Clear both sides to go deeper" : "Follow the next open layer"
            case .nested:
                return mass[0]>0 ? "Clear the outer sand first" : "Follow the next open layer"
            }
        }
        switch art {
        case .flower:
            return mass[0]>0 ? "Clear the blue sky to unlock the petals" : mass[1]>0 ? "Clear the petals to open the center" : "Collect the golden center"
        case .watermelon:
            if mass[0]==0 {return "Collect the remaining pink sand"}
            return released[1]<0 ? "Clear half the rind to open the first slice" : "Finish the rind to open the other slice"
        case .butterfly:
            if mass[0]>0 && mass[1]>0 {return "Clear blue or pink to open a wing"}
            if mass[0]>0 || mass[1]>0 {return "Clear the other color to open both wings"}
            return mass[2]+mass[3]>0 ? "Empty both wings to free the body" : "Collect the golden butterfly body"
        case nil:return nil
        }
    }
    func buildArt(_ art:SandArt) {
        let outerCount = art == .butterfly ? 2 : 1
        for s in 0..<outerCount {released[s] = 0}
        for i in cells.indices {
            let p = Self.point(i)
            guard hypot(p.x,p.y)<=126 else {continue}
            chamber[i] = 1
            guard let sample = art.sample(p) else {continue}
            let s = sample.region
            if s>=outerCount {chamber[i] = UInt8(s+1)}
            region[i] = UInt8(s+1)
            cells[i] = UInt8(1+254*random())
            accents[i] = sample.shade
            mass[s] += 1
        }
        initial = mass
    }
    func openChamber(_ s:Int) {
        guard released[s]<0 else {return}
        for i in chamber.indices where chamber[i]==s+1 {chamber[i] = 1}
        released[s] = time
        wallRevision += 1
    }
    func updateWalls(_ art:SandArt, after s:Int) {
        switch art {
        case .flower:
            if s<2 && mass[s]==0 {openChamber(s+1)}
        case .watermelon:
            if s==0 && mass[0]*2<=initial[0]+1 {openChamber(1)}
            if mass[0]==0 {openChamber(2)}
        case .butterfly:
            if s<2 && mass[s]==0 {openChamber(s+2)}
            if mass[2]+mass[3]==0 {openChamber(4)}
        }
    }
}
