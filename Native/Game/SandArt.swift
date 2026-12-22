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
    // In delivery order. Each color's total matches the sand in its regions.
    var elephantSizes:[Int] {
        switch self {
        case .flower:return [40,60,60,40,50]
        case .watermelon:return [50,40,60]
        case .butterfly:return [50,50,40,60,50]
        }
    }
    var layout:Tuning.Layout {
        switch self {
        case .flower:return .init(rings:["BPG"],waves:["BB","PP","G"])
        case .watermelon:return .init(rings:["MPP"],waves:["MP","P"])
        case .butterfly:return .init(rings:["BPMMG"],waves:["BP","MM","G"])
        }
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
        Campaign.names[number-1]
    }
    var artHint:String? {
        if let pattern {
            if mass[0]>0 {return pattern.split && released[1]<0 ? "Clear half the rim to open one side" : "Clear the outer sand first"}
            if pattern.split && mass[1]+mass[2]>0 {return "Clear both sides to unlock the center"}
            return released[colors.count-1]<0 ? "Follow the next open layer" : "Collect the center"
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

// Each ten-level chapter alternates new shapes, practice, and a finale.
struct Campaign {
    static let count = 50
    static let chapters = ["First Shore","Coral Gardens","Twilight Bay","Crystal Isles","Star Lagoon"]
    static let names = [
        "Tide","Dawn","Ripple","Drift","Twin Bay","Flower","Watermelon","Butterfly","Starfish","Pearl",
        "Clover","Pinwheel","Shell","Blossom","Kite","Sunbeam","Whirlpool","Lily","Jewel","Coral Crown",
        "Moonrise","Lotus","Firefly","Vortex","Frost","Daisy","Prism","Comet","Lantern","Eclipse",
        "Snowdrop","Opal","Spinner","Sea Glass","Orchid","Flare","Lagoon","Geode","Stardust","Aurora",
        "Breeze","Compass","Nova","Iris","Starburst","Orbit","Galaxy","Sunrise","Supernova","Sand Tide"]
    let number:Int
    let colors, units, sizes:[Int]
    let waves:[[Int]]
    let split:Bool
    let motif:Int
    let difficulty:Int

    private static func splitCapacity(_ amount:Int,maximum:Int,variation:Int)->[Int] {
        let count = max(1,(amount+maximum-1)/maximum)
        var pieces = Array(repeating:amount/count,count:count)
        for i in 0..<(amount%count) { pieces[i] += 1 }
        if count>1 {
            let shift = min(variation,maximum-pieces[0],pieces[count-1]-10)
            if shift>0 {
                pieces[0] += shift
                pieces[count-1] -= shift
            }
        }
        return pieces
    }

    // Split the tutorial and illustrated levels' original deliveries without
    // changing color totals or introducing locked colors earlier than before.
    static func splitDeliveries(_ waves:[[Int]],sizes:[Int],maximum:Int)->(waves:[[Int]],sizes:[Int]) {
        var newWaves = [[Int]]()
        var newSizes = [Int]()
        var serial = 0
        for wave in waves {
            let pieces = wave.map { _ in
                defer { serial += 1 }
                return splitCapacity(sizes[serial],maximum:maximum,variation:2)
            }
            let rounds = pieces.map(\.count).max() ?? 0
            for round in 0..<rounds {
                var colors = [Int]()
                for (i,color) in wave.enumerated() where round<pieces[i].count {
                    colors.append(color)
                    newSizes.append(pieces[i][round])
                }
                newWaves.append(colors)
            }
        }
        return (newWaves,newSizes)
    }

    init(_ n:Int, difficulty:Int) {
        number = n
        let chapter = (n-1)/10
        let finale = n%10 == 0
        let rest = n%10 == 1 || n%10 == 6
        let mode = n<11 || rest ? 0:difficulty
        self.difficulty = mode
        motif = [0,1,2,3,4,5,6,7,8,9,1,6,3,2,7,0,5,8,4,9,6,2,7,4,3,0,1,8,5,9,3,8,0,2,6,7,4,1,5,9,2,4,0,3,5,1,6,7,8,9][n-1]
        let divided = n>=12 && (n%3 != 1 || finale) && !rest
        split = divided
        let count = divided ? (chapter>=3 ? 5:4) : ((chapter>=2 && !rest) || finale ? 4:3)
        let palette = [[0,2,1,3],[3,1,2,0],[1,0,3,2],[2,3,0,1],[0,3,1,2]][(n+chapter)%5]
        colors = Array((palette+[palette[0]]).prefix(count))
        var amounts = [Int](), groups = [[(Int,Int)]]()
        // Keep the sand amount stable while reducing the amount each elephant
        // can hold. By the final chapter most elephants hold 18–25 units.
        let maximum = [40,35,30,25,22][chapter] + (mode<0 ? 5:mode>0 ? -2:0)
        for i in 0..<count {
            let amount = i==count-1 ? 40 : (i==0 ? 80 : (divided && i<=2 ? 50:70))
            amounts.append(amount)
            let pieces = Self.splitCapacity(amount,maximum:maximum,variation:2+(n+i)%3)
            let color = colors[i]
            groups.append(pieces.map { (color,$0) })
        }
        units = amounts
        // Advance some future tiles by one delivery group. A careful player can
        // save those elephants in staging until the wall opens, but careless
        // choices can overflow the five available spaces.
        var tiles = [(Int,Int)]()
        for i in groups.indices {
            if i+1<groups.count, mode>=0, !rest, groups[i+1].count>1 {
                let lookahead = min(groups[i+1].count-1,(chapter>=2 || mode>0 ? 2:1))
                let early = Array(groups[i+1].prefix(lookahead))
                groups[i+1].removeFirst(lookahead)
                let offset = max(0,groups[i].count-1)
                groups[i].insert(contentsOf:early,at:offset)
            }
            if chapter>=2 && mode>=0 && !rest && i+2<groups.count {
                // Add a more distant color too, but preserve one elephant for
                // every future layer so that no matching capacity is hidden.
                let future = (i+2..<groups.count).first {
                    groups[$0].count>1 && groups[$0][0].0 != groups[i][0].0
                }
                if let future {
                    groups[i].insert(groups[future].removeFirst(),at:min(1,groups[i].count))
                }
            }
            tiles.append(contentsOf:groups[i])
        }
        sizes = tiles.map{$0.1}
        let batch = mode<0 ? 1 : (mode>0 || finale || chapter>=3 ? 3:2)
        waves = stride(from:0,to:tiles.count,by:batch).map { start in
            tiles[start..<min(tiles.count,start+batch)].map{$0.0}
        }
    }
    func region(_ p:V)->Int {
        let r = hypot(p.x,p.y)
        let a = atan2(p.y,p.x)+Float(number%7)*0.24
        let blades = Float(3+number%5)
        let twist = Float(number/10)*0.003*r
        let edge:Float
        switch motif {
        case 0:edge = 88+22*cos(5*a)
        case 1:edge = 95+12*sin(3*a+twist)
        case 2:edge = 79+31*abs(cos(2*a))
        case 3:edge = 88+20*sin(blades*a+r*0.034)
        case 4:edge = 78/max(abs(sin(a)),abs(cos(a)))
        case 5:edge = 72+39*abs(sin(blades*a))
        case 6:edge = 93+14*sin(2*a)+6*cos(6*a)
        case 7:edge = 85+21*cos(3*a+twist)+6*cos(6*a)
        case 8:edge = 88+18*cos(6*a)+6*sin(12*a)
        default:edge = 92+16*cos(blades*a+twist)+6*sin(2*blades*a)
        }
        if r>=edge {return 0}
        let depth = r/edge
        if split {
            if depth<0.32 {return colors.count-1}
            if colors.count==5 && depth<0.62 {return 3}
            return sin(a*Float(1+number%3)+twist)>0 ? 1:2
        }
        if colors.count==3 {return depth<0.42 ? 2:1}
        return depth<0.3 ? 3:depth<0.66 ? 2:1
    }
}
