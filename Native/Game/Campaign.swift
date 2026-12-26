import Foundation

/// An `early` elephant arrives before its wall opens and has to wait for it.
struct Tile: Equatable {let color, size:Int;var early = false}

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
    /// How a board is dealt. Smaller capacity means more elephants to send.
    struct Deal {
        var capacity:Int
        let lanes:Int
        /// Inner-layer elephants that arrive early, and their spacing in tenths of a shift.
        var early = 0, gap = 1
        init(_ n:Int,mode:Int) {
            let chapter = (n-1)/Campaign.chapterLength
            lanes = min(3,n)
            capacity = n==1 ? 25 : chapter<1 ? 20 : chapter<2 ? 18 : chapter<5 ? 16
                : chapter<10 ? 14 : chapter<17 ? 12 : 10
            if n>1 {
                switch Campaign.tier(n) {
                case .relief: capacity += 2
                case .normal: break
                case .hard,.finale: if chapter>0 {capacity -= 1}
                }
            }
            // Easy boards send fewer, bigger elephants.
            if n<=2*Campaign.chapterLength || Campaign.tier(n) == .relief {capacity = capacity*14/10}
            // A loss gives a retry with fewer elephants. Clean wins add more.
            if mode<0 {capacity += 3}
            if mode>0 {capacity -= 1}
            // Tuned level by level. See Tuned.swift.
            let row = Array(Tuned.early[min(1,max(-1,mode))+1].utf8)
            early = Int(row[2*n-2])-48;gap = Int(row[2*n-1])-48
        }
    }

    enum Shape {case trio, twin}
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
        shape = chapter>=2 && (tier == .relief || (n/3+chapter)%2==0) ? .twin:.trio
        let count = shape == .twin || chapter>=2 && tier != .relief ? 5:4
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
        case .trio:
            units = count==5 ? [60,60,60,50,40]:[60,60,60,40]
            groups = count==5 ? [[0,1,2],[3],[4]]:[[0,1,2],[3]]
            needs = count==5 ? [[],[],[],[0],[1,2]]:[[],[],[],[0,1]]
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
        return needs[s].allSatisfy{mass[$0]*Self.openingShare<=initial[$0]}
    }

    /// `groups` lists regions in the order they can be cleared. Regions in one
    /// group are open together. Elephants total exactly `units` per region, and
    /// each group is shuffled so the columns offer a mix of its colors.
    static func deal(_ groups:[[Int]],colors:[Int],units:[Int],plan:Deal,seed:Int)->[[Tile]] {
        var state = UInt32(truncatingIfNeeded:seed) &* 2654435761 &+ 12345
        func random(_ upper:Int)->Int {
            state = state &* 1664525 &+ 1013904223
            return Int(state>>8)%upper
        }
        var layers = groups.map { regions -> [Tile] in
            var tiles = regions.flatMap { s in
                split(units[s],maximum:plan.capacity,variation:1+random(3)).map{Tile(color:colors[s],size:$0)}
            }
            for i in stride(from:tiles.count-1,to:0,by:-1) {tiles.swapAt(i,random(i+1))}
            return tiles
        }
        // Early elephants come from the inner layers, the next wall's first.
        var scouts = [Tile]()
        for g in layers.indices.dropFirst() {
            while scouts.count<plan.early && !layers[g].isEmpty {
                var tile = layers[g].removeLast();tile.early = true
                scouts.append(tile)
            }
        }
        var lanes = [[Tile]](repeating:[],count:plan.lanes)
        var lane = random(plan.lanes)
        for tile in layers.joined() {lanes[lane].append(tile);lane = (lane+1)%plan.lanes}
        // Spaced gap tenths of a shift apart; close spacing can fill a whole shift.
        let first = random(plan.lanes)
        for (k,tile) in scouts.enumerated() {
            let column = (first+k)%plan.lanes
            lanes[column].insert(tile,at:min(lanes[column].count,1+k*plan.gap/10))
        }
        return lanes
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
        let depth = r/edge
        if colors.count==5 {
            if depth<0.34 {return 4}
            if depth<0.66 {return 3}
        } else if depth<0.4 {return 3}
        let turn = (a+twist)/tau
        return min(2,Int((turn-turn.rounded(.down))*3))
    }
}
