import Foundation

struct Tile: Equatable {let color, size:Int}

/// Levels are deterministic, so every shipped board can be checked in advance.
///
/// Each board starts from a winning order that only ever uses open sand. That
/// order is dealt into lanes, so its next elephant is always at the front of a
/// lane. Difficulty comes from what stands next to it, never from missing supply.
struct Campaign {
    static let count = 250
    static let chapterLength = 10
    static let colorCount = 5
    static let chapters = [
        "First Shore","Coral Gardens","Twilight Bay","Crystal Isles","Star Lagoon",
        "Amber Coast","Misty Reef","Velvet Tide","Golden Dunes","Frozen Cove",
        "Ruby Canyon","Silver Falls","Jade Harbor","Ember Island","Cloud Atoll",
        "Indigo Deep","Sunset Strand","Thunder Cape","Opal Springs","Lunar Shoals",
        "Desert Mirage","Neon Reef","Aurora Bay","Cosmic Drift","Endless Tide"]
    private static let openingNames = [
        "Tide","Dawn","Ripple","Drift","Twin Bay","Flower","Watermelon","Butterfly","Starfish","Pearl",
        "Clover","Pinwheel","Shell","Blossom","Kite","Sunbeam","Whirlpool","Lily","Jewel","Coral Crown",
        "Moonrise","Lotus","Firefly","Vortex","Frost","Daisy","Prism","Comet","Lantern","Eclipse",
        "Snowdrop","Opal","Spinner","Sea Glass","Orchid","Flare","Lagoon","Geode","Stardust","Aurora",
        "Breeze","Compass","Nova","Iris","Starburst","Orbit","Galaxy","Sunrise","Supernova","Sand Tide"]
    // One adjective per later chapter and one noun per wheel shape.
    private static let adjectives = [
        "Amber","Misty","Velvet","Golden","Frozen","Ruby","Silver","Jade","Ember","Cloud",
        "Indigo","Sunset","Storm","Opal","Lunar","Desert","Neon","Aurora","Cosmic","Final"]
    private static let nouns = ["Star","Shell","Clover","Wheel","Gem","Bloom","Wave","Leaf","Flake","Crown"]
    private static let motifs = [
        0,1,2,3,4,5,6,7,8,9,1,6,3,2,7,0,5,8,4,9,6,2,7,4,3,0,1,8,5,9,
        3,8,0,2,6,7,4,1,5,9,2,4,0,3,5,1,6,7,8,9]
    static func motif(_ n:Int)->Int {
        if n<=motifs.count {return motifs[n-1]}
        // Three is coprime with ten, so each chapter shows all ten shapes once.
        let chapter = (n-1)/chapterLength
        return ((n-1)%chapterLength*3+chapter*7)%10
    }
    static func name(_ n:Int)->String {
        n<=openingNames.count ? openingNames[n-1]
            : adjectives[(n-1)/chapterLength-5]+" "+nouns[motif(n)]
    }

    /// Tension rises to a hard board, relaxes, then builds to the finale.
    enum Tier:String {case relief, normal, hard, finale}
    static func tier(_ n:Int)->Tier {
        switch n%chapterLength {
        case 0:return .finale
        case 1,6:return .relief
        case 5,8:return n>20 ? .hard:.normal
        default:return .normal
        }
    }
    /// How a board is dealt. `run` is the number of consecutive winning elephants
    /// that share a lane. Longer runs push later colors to the front of the others.
    /// `blockers` are elephants that must wait in staging for their wall to open.
    struct Deal {
        var capacity, run, blockers:Int
        let lanes:Int
        init(_ n:Int,mode:Int) {
            let chapter = (n-1)/Campaign.chapterLength
            lanes = min(3,n)
            capacity = n==1 ? 25 : chapter<1 ? 20 : chapter<2 ? 18 : chapter<5 ? 16
                : chapter<10 ? 14 : chapter<17 ? 12 : 10
            let runs = [1,2,3,4,4,5,5,5,6,6,6,6,6,7,7,7,7,7,7,8]
            run = runs[min(chapter,runs.count-1)]
            blockers = chapter<4 ? 0 : chapter<14 ? 1 : 2
            switch Campaign.tier(n) {
            case .relief: run = max(1,run-3);blockers = 0
            case .normal: break
            case .hard,.finale: if chapter>0 {run += chapter<8 ? 1:2}
            }
            // A loss makes the retry clearly gentler. Two clean wins do the opposite.
            if mode<0 {run = max(1,run-3);blockers = max(0,blockers-1)}
            if mode>0 {run += 1}
        }
    }

    enum Shape {case nested, split, twin}
    let number, motif, difficulty:Int
    let shape:Shape
    let colors, units:[Int]
    /// Regions that must be nearly clear before each region opens.
    let needs:[[Int]]
    let lanes:[[Tile]]

    init(_ n:Int,difficulty:Int) {
        number = n
        let chapter = (n-1)/Self.chapterLength
        let tier = Self.tier(n)
        let mode = n<=Self.chapterLength || tier == .relief ? 0:difficulty
        self.difficulty = mode
        motif = Self.motif(n)
        if n<12 || tier == .relief || n%3==1 && tier != .finale {shape = .nested}
        else {shape = chapter>=2 && (n/3+chapter)%2==0 ? .twin:.split}
        let count:Int
        switch shape {
        case .nested: count = (chapter>=2 && tier != .relief) || tier == .finale ? 4:3
        case .split: count = chapter>=3 ? 5:4
        case .twin: count = 5
        }
        // A color never repeats on a board, so an open color always has room for
        // its elephants. Violet joins in the third chapter's five-layer boards.
        if count==Self.colorCount || chapter>=3 {
            // Five is prime, so every step visits each color once.
            colors = (0..<count).map{(n*3+chapter+$0*(1+n/5%4))%Self.colorCount}
        } else {
            colors = Array([[0,2,1,3],[3,1,2,0],[1,0,3,2],[2,3,0,1],[0,3,1,2]][(n+chapter)%5].prefix(count))
        }
        let groups:[[Int]]
        switch shape {
        case .nested:
            units = [80]+Array(repeating:70,count:count-2)+[40]
            groups = (0..<count).map{[$0]}
            needs = (0..<count).map{$0==0 ? []:[$0-1]}
        case .split:
            units = [80,50,50]+Array(repeating:70,count:count-4)+[40]
            groups = [[0],[1,2]]+(3..<count).map{[$0]}
            needs = [[],[0],[0]]+(3..<count).map{$0==3 ? [1,2]:[$0-1]}
        case .twin:
            units = [60,60,50,50,40]
            groups = [[0,1],[2,3],[4]]
            needs = [[],[],[0],[1],[2,3]]
        }
        lanes = Self.deal(groups,colors:colors,units:units,plan:Deal(n,mode:mode),seed:n)
    }

    /// A wall gives way when a little of the sand in front of it remains. The
    /// next layer opens while riders finish, instead of after an idle wait.
    static let openingShare = 4
    func isReady(_ s:Int,mass:[Int],initial:[Int])->Bool {
        // The first side of a split board opens halfway through the rim.
        if shape == .split && s==1 {return mass[0]*2<=initial[0]+1}
        return needs[s].allSatisfy{mass[$0]*Self.openingShare<=initial[$0]}
    }

    /// `groups` lists regions in the order they can be cleared. Regions in one
    /// group are open together. Lane elephants total exactly `units` per region.
    static func deal(_ groups:[[Int]],colors:[Int],units:[Int],plan:Deal,seed:Int)->[[Tile]] {
        var state = UInt32(truncatingIfNeeded:seed) &* 2654435761 &+ 12345
        func random(_ upper:Int)->Int {
            state = state &* 1664525 &+ 1013904223
            return Int(state>>8)%upper
        }
        var order = [(tile:Tile,group:Int)]()
        for (g,regions) in groups.enumerated() {
            let pieces = regions.map { s in
                split(units[s],maximum:plan.capacity,variation:1+random(3)).map{Tile(color:colors[s],size:$0)}
            }
            for round in 0..<(pieces.map(\.count).max() ?? 0) {
                for tiles in pieces where round<tiles.count {order.append((tiles[round],g))}
            }
        }
        var lanes = [[(tile:Tile,group:Int)]](repeating:[],count:plan.lanes)
        var lane = random(plan.lanes), i = 0
        while i<order.count {
            let length = plan.run==1 ? 1 : max(1,plan.run-1+random(3))
            lanes[lane] += order[i..<min(order.count,i+length)]
            i += length
            lane = (lane+1)%plan.lanes
        }
        // Put a later color in front of an open one. Each blocker is freed when
        // the very next group opens, and one per wall keeps them from piling up.
        // On a split board the first side opens early, so its rim keeps clear lanes.
        let walls = (0..<groups.count-1).filter{groups[$0].count>=groups[$0+1].count}
        for g in walls.prefix(plan.blockers) {
            let target = random(plan.lanes)
            guard let l = (0..<plan.lanes).map({($0+target)%plan.lanes}).first(where:{ l in
                lanes[l].contains{$0.group==g} && lanes[l].contains{$0.group==g+1}
            }), let from = lanes[l].firstIndex(where:{$0.group==g+1}),
                let to = lanes[l].firstIndex(where:{$0.group==g}), to<from else {continue}
            lanes[l].insert(lanes[l].remove(at:from),at:to+(from-to)/2)
        }
        return lanes.map{$0.map(\.tile)}
    }

    private static func split(_ amount:Int,maximum:Int,variation:Int)->[Int] {
        let count = max(1,(amount+maximum-1)/maximum)
        var pieces = (0..<count).map{amount/count+($0<amount%count ? 1:0)}
        if count>1 {
            let shift = min(variation,maximum-pieces[0],pieces[count-1]-6)
            if shift>0 {pieces[0] += shift;pieces[count-1] -= shift}
        }
        return pieces
    }

    func region(_ p:V)->Int {
        let r = hypot(p.x,p.y)
        let a = atan2(p.y,p.x)+Float(number%7)*0.24
        let blades = Float(3+number%5)
        let twist = Float(number/10%5)*0.003*r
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
        if shape == .twin {
            let half = sin(a+twist)>0 ? 0:1
            return r>=edge ? half : r/edge<0.36 ? 4 : 2+half
        }
        if r>=edge {return 0}
        let depth = r/edge
        if shape == .split {
            if depth<0.32 {return colors.count-1}
            if colors.count==5 && depth<0.62 {return 3}
            return sin(a*Float(1+number%3)+twist)>0 ? 1:2
        }
        if colors.count==3 {return depth<0.42 ? 2:1}
        return depth<0.3 ? 3:depth<0.66 ? 2:1
    }
}
