import Foundation

typealias V = SIMD2<Float>
let tau = Float.pi * 2
func unit(_ a: Float) -> V { V(cos(a),sin(a)) }
func wrapped(_ a: Float) -> Float { a - tau * (a/tau).rounded() }
func clamp(_ f: Float) -> Float { min(1,max(0,f)) }
func ease(_ x: Float) -> Float { let f = clamp(x); return f*f*(3-2*f) }

struct Tuning: Decodable {
    struct Layout: Decodable {let rings, waves:[String]}
    let arcDegrees, gravity, beamDegrees, beamHalfWidth, beamEdge, beamFlow:Float
    let aimDegrees, aimTime, aimReturn, hubReach:Float
    let artSettleCells:UInt8
    let fallSteps:Int
    let campaign: [Layout]
    let beltSpeed, beltRadius, bottleSpacing, jumpTime, returnTime, trayReturnTime: Float
    let pickupEdge, ramp, flow, flightTime, popTime, freeze, packing, tumble, slide: Float
    let beltGap, beltBottleScale, storageScale, deliveryScale, sandSpan, suctionMin, shade, highlight: Float
    let grainSize: Float
    var grainScale: Float { grainSize / 2 }
    let cardTime, tickGap, hiss, tickHz, pitchRise, suctionHz, rotateDegrees, pourGap: Float
    let shake, shakeTime, sparks, pulse, pulseTime, winGap, popHz, chimeHz, chimeStep: Float
}

final class Bottle {
    var aim:Float = 0
    var design = 0
    var suction:Float = 0
    let side, capacity: Int
    var fill:Float {clamp(1-Float(left+pending)/Float(capacity))}
    var left: Int
    var angle: Float = 0, age: Float = 0, credit: Float = 0, rate: Float = 0
    var launchWait: Float = 0
    var origin = V(220,703)
    var pending = 0
    var last: Float = -10, pop: Float = -1
    init(_ side: Int,_ capacity: Int) { self.side = side; self.capacity = capacity; left = capacity }
}

struct Flight {
    static let trunkEntry: Float = 0.68
    let b: Bottle, at: Float, from: V
}
enum Cue { case send, land(Float), pop, win, rotate, stage, lose }

struct SuctionBeam {
    static let angles:ClosedRange<Float> = 5...25
    static let trunkRoot:Float = 7
    let origin, opening, pivot, overrun:Float
    var degrees:Float {
        didSet {
            degrees = min(Self.angles.upperBound,max(Self.angles.lowerBound,degrees))
            slope = tan(degrees*tau/720)
        }
    }
    var power:Float
    private(set) var slope:Float
    init(_ t:Tuning) {
        origin = t.beltRadius*126/(18+t.sandSpan)
        pivot = (t.beltRadius-Self.trunkRoot*t.beltBottleScale)*126/(18+t.sandSpan)
        opening = t.beamHalfWidth
        overrun = t.hubReach
        degrees = min(Self.angles.upperBound,max(Self.angles.lowerBound,t.beamDegrees))
        power = t.beamFlow
        slope = tan(degrees*tau/720)
    }
    // Extend the rounded tip past the hub without widening the sides.
    var radius:Float {(opening+(origin+overrun)*slope)/(sqrt(1+slope*slope)+slope)}
    var capCenter:Float {radius-overrun}
    var join:Float {capCenter+radius*slope/sqrt(1+slope*slope)}
    func width(at along:Float)->Float {
        if along<join {return sqrt(max(0,radius*radius-(along-capCenter)*(along-capCenter)))}
        return opening+(origin-along)*slope
    }
}

final class Level {
    static let dt: Float = 1/60, bridge = tau*56/360, n = 168
    // Clockwise angles increase toward the left at the bottom of the wheel.
    var landing:Float {Self.bridge+t.beltGap/2+tau*11/360}
    var departure:Float {landing+tau+tau*12/360}
    func underBridge(_ angle:Float)->Bool {
        angle>Self.bridge+tau-t.beltGap && angle<landing+tau
    }
    let t: Tuning
    let art:SandArt?
    let pattern:Campaign?
    /// One queue per dock. Taking its front elephant reveals the next.
    let lanes:[[Tile]]
    var illustrated:Bool {art != nil || pattern != nil}
    var beam:SuctionBeam
    var adaptive = true {
        didSet {if !adaptive {for b in belt {b.aim = 0}}}
    }
    private(set) var pickups = [V]()
    // Chamber belongs to a location. Region and shade belong to a grain.
    var chamber = [UInt8](repeating:0,count:n*n)
    // Negative space in the artwork is stable. Only a vacated cell removes
    // support from packed grains above it.
    private var gap = [UInt8](repeating:0,count:n*n)
    private var speed = [Float](repeating:0,count:n*n)
    var wallRevision = 0
    var accents = [Float](repeating:0,count:n*n)
    var released = [Float](repeating:-10,count:5)
    let number:Int, colors:[Int], span:Float
    /// The elephants that can be tapped. Only colors with open sand enter.
    private(set) var docked = [Tile?](repeating:nil,count:3)
    /// Elephants still waiting in each column, including locked ones.
    private(set) var queued = [[Tile]]()
    private var dockDesigns = [0,1,2]
    private var served = 0
    /// When the latest shift left Up Next. The board animates it from here.
    private(set) var shiftAt: Float = -10
    static let shiftPause:Float = 0.35, shiftRise:Float = 0.42, shiftStagger:Float = 0.09
    /// 0 until this dock's elephant starts moving up, 1 once it has landed.
    func arrival(_ i:Int)->Float {clamp((time-shiftAt-Self.shiftPause-Float(i)*Self.shiftStagger)/Self.shiftRise)}
    var lost:Float?
    var ended:Bool { won != nil || lost != nil }
    private var blockedRider:Bottle?
    private var rescueGraceUntil:Float = -1
    /// Trays on the belt, and places in the return area, before any power.
    static let plates = 4, spaces = 4
    /// Powers bought for this run only. Each one can be used once per run.
    private(set) var plates = Level.plates
    private(set) var rescued = false, extraTray = false, extraSpace = false, giantUsed = false
    /// Where a giant elephant cleared sand, for the board's burst.
    private(set) var giantAt:(time:Float,color:Int,at:V)?
    var canRescue:Bool { lost != nil && !rescued && blockedRider != nil && stage.allSatisfy { $0 != nil } }
    @discardableResult func rescue()->Bool {
        guard canRescue,let rider = blockedRider,let index = belt.firstIndex(where: { $0 === rider }) else { return false }
        rescued = true
        stage.append(rider)
        rider.age = 0
        returns.append((time,rider.angle))
        belt.remove(at:index)
        blockedRider = nil
        rescueGraceUntil = time+2
        lost = nil
        return true
    }
    var time: Float = 0, rotation: Float, orbit: Float = 0, freeze: Float = 0
    var won: Float?
    var belt = [Bottle](), stage = [Bottle?](repeating:nil,count:Level.spaces)
    var flights = [Flight](), returns = [(at:Float,angle:Float)]()
    var available: Int { plates-belt.count-returns.count }
    var canAddTray:Bool {!ended && !extraTray}
    var canAddSpace:Bool {!ended && !extraSpace}
    @discardableResult func addTray()->Bool {
        guard canAddTray else {return false}
        extraTray = true; plates += 1; return true
    }
    @discardableResult func addSpace()->Bool {
        guard canAddSpace else {return false}
        extraSpace = true; stage.append(nil); return true
    }
    /// Elephants a giant can take: awake ones in the docks or parked in the return area.
    func giantTarget(dock i:Int)->Bool {
        !ended && !giantUsed && docked.indices.contains(i) && arrival(i)>=1 && docked[i].map{isOpen($0.color)} == true
    }
    func giantTarget(slot i:Int)->Bool {
        !ended && !giantUsed && stage.indices.contains(i) && stage[i].map{$0.age>=t.returnTime && isOpen($0.side)} == true
    }
    /// A giant elephant swallows this elephant's whole share of open sand at once.
    @discardableResult func giant(dock:Int? = nil, slot:Int? = nil)->Bool {
        let b:Bottle
        if let dock, giantTarget(dock:dock), let tile = docked[dock] {
            b = Bottle(tile.color,tile.size); b.origin = Self.dock(dock)
        } else if let slot, giantTarget(slot:slot), let old = stage[slot] {
            b = old; b.origin = stagePosition(slot)
        } else {return false}
        let capacities = pattern?.units ?? art?.capacity
        var cleared = V(0,0), count:Float = 0
        // Outer grains first, so the board opens the way a long ride would.
        let order = cells.indices.filter{
            cells[$0]>0 && region[$0]>0 && colors[Int(region[$0])-1]==b.side && released[Int(region[$0])-1]>=0
        }.map{(i:$0,r:hypot(Self.point($0).x,Self.point($0).y))}.sorted{$0.r>$1.r}.map{$0.i}
        for i in order where b.left>0 {
            let s = Int(region[i])-1
            let capacity = capacities?[s] ?? 100
            gap[i] = !illustrated ? 1 : t.artSettleCells
            cells[i] = 0; speed[i] = 0
            mass[s] -= 1
            cleared += Self.point(i); count += 1
            if (mass[s]*capacity)%initial[s] < capacity {
                b.left -= 1
                if let art {updateWalls(art,after:s)}
                if let pattern {
                    for next in colors.indices where released[next]<0 && pattern.isReady(next,mass:mass,initial:initial) {
                        openChamber(next)
                    }
                }
            }
        }
        guard count>0 else {return false}
        giantUsed = true
        giantAt = (time,b.side,cleared/count)
        if let dock {docked[dock] = nil}
        if let slot {
            if b.left>0 {b.age = t.returnTime} else {stage[slot] = nil}
        }
        // An elephant whose sand is not all open yet keeps its place with less to collect.
        if let dock, b.left>0 {docked[dock] = Tile(color:b.side,size:b.left)}
        fillDocks()
        cue(.pop)
        return true
    }
    var delivered:[Int?] {docked.map{$0?.color}}
    var sizes:[Int] {docked.map{$0?.size ?? 0}}
    var designs:[Int] {dockDesigns}
    /// Elephants arrive in shifts. Once every dock is empty, each takes the first
    /// unlocked elephant in its column. Locked ones keep waiting in Up Next.
    private func fillDocks() {
        for i in docked.indices where queued.indices.contains(i) {
            // A picture level can use one color twice. If its open patch runs out,
            // the elephant goes back to wait for the locked one.
            if let tile = docked[i], !tile.early, !isOpen(tile.color) {queued[i].insert(tile,at:0);docked[i] = nil}
        }
        guard docked.allSatisfy({$0==nil}) else {return}
        for i in docked.indices where queued.indices.contains(i) {
            guard let j = queued[i].firstIndex(where:{$0.early || isOpen($0.color)}) else {continue}
            docked[i] = queued[i].remove(at:j)
            dockDesigns[i] = served%3;served += 1
            // The opening shift is already in place when a level appears.
            if time>0 {shiftAt = time}
        }
    }
    /// Sand of this color can be collected now.
    /// Its sand is all behind walls: the elephant sleeps until one opens.
    func asleep(_ color:Int)->Bool {
        illustrated && !isOpen(color) && colors.indices.contains{colors[$0]==color && mass[$0]>0}
    }
    /// How far into its wake-up an elephant of this color is, or nil when it is not waking.
    func waking(_ color:Int)->Float? {
        let opened = colors.indices.filter{colors[$0]==color && released[$0]>0}.map{released[$0]}.min()
        guard let opened else {return nil}
        let k = (time-opened)/Self.wakeTime
        return k>=0 && k<1 ? k:nil
    }
    static let wakeTime:Float = 1.1
    func isOpen(_ color:Int)->Bool {
        colors.indices.contains{colors[$0]==color && mass[$0]>0 && (!illustrated || released[$0]>=0)}
    }
    var nextSlot:Int? {
        delivered.firstIndex{$0.map(isOpen) ?? false} ?? delivered.firstIndex{$0 != nil}
    }
    static func stageSpacing(_ count:Int)->Float {min(100,404/Float(max(count,1)))}
    static func dock(_ i:Int)->V {V(Float(112+108*i),680)}
    func stagePosition(_ i:Int)->V {
        V(220+(Float(i)-Float(stage.count-1)/2)*Self.stageSpacing(stage.count),572)
    }
    private static func docks(_ lanes:[[Tile]])->[[Tile]] {
        switch lanes.count {
        case 1:return [[],lanes[0],[]]
        case 2:return [lanes[0],[],lanes[1]]
        default:return lanes
        }
    }
    var upcoming:[(slot:Int,color:Int,capacity:Int)] {
        queued.indices.compactMap { slot in queued[slot].first.map{(slot:slot,color:$0.color,capacity:$0.size)} }
    }
    /// Elephants not yet sent, including the ones in the docks.
    var waitingCount:Int {queued.reduce(0){$0+$1.count}+docked.compactMap{$0}.count}
    var cue: (Cue)->Void = { _ in }
    var cells = [UInt8](repeating:0,count:n*n)
    var region = [UInt8](repeating:0,count:n*n)
    var mass:[Int], initial:[Int]
    var seed: UInt32 = 8226
    func random() -> Float {
        seed = seed &* 1664525 &+ 1013904223
        return Float(seed >> 8)/16777216
    }
    static func point(_ i:Int) -> V {
        V(Float(i%n)-83.5,Float(i/n)-83.5)*1.55
    }
    init(_ tuning:Tuning, quick:Bool, number:Int = 1, difficulty:Int = 0) {
        t = tuning
        beam = SuctionBeam(tuning)
        self.number = number
        art = SandArt(rawValue:number)
        pattern = number>=9 ? Campaign(number,difficulty:difficulty) : nil
        if let pattern {
            colors = pattern.colors
            lanes = Self.docks(pattern.lanes)
        } else {
            colors = art?.colors ?? tuning.campaign[number-1].rings[0].map{$0=="B" ? 0:1}
            lanes = Self.docks(Campaign.deal(art?.groups ?? [Array(colors.indices)],colors:colors,
                units:art?.capacity ?? Array(repeating:100,count:colors.count),
                plan:.init(number,mode:0),seed:number))
        }
        queued = lanes
        span = tau/Float(colors.count)
        mass = Array(repeating:0,count:colors.count); initial = mass
        rotation = quick && number==1 ? tau/4 : 0
        if let pattern {
            for i in cells.indices {
                let p = Self.point(i)
                guard hypot(p.x,p.y)<=126 else {continue}
                let s = pattern.region(p)
                chamber[i] = UInt8(s+1)
                region[i] = chamber[i]
                cells[i] = UInt8(1+254*random())
                mass[s] += 1
            }
            initial = mass
            for s in colors.indices where pattern.needs[s].isEmpty {openChamber(s)}
            fillDocks()
            return
        }
        if let art {buildArt(art);fillDocks();return}
        for i in cells.indices {
            let p = Self.point(i), r = p.x*p.x+p.y*p.y
            guard r >= 529, r <= 15876 else {continue}
            let a = atan2(p.y,p.x)+tau/4+tau
            let nearest = (a/span).rounded()
            guard abs(a-nearest*span)<span/2-0.018 else {continue}
            let side = Int(nearest)%colors.count
            region[i] = UInt8(side+1); initial[side] += 1
        }
        chamber = region
        initial = initial.map { Int((Float($0)*tuning.packing).rounded()) }
        for i in cells.indices.reversed() where region[i] != 0 {
            let s = Int(region[i])-1
            if mass[s]<initial[s] { cells[i] = UInt8(1+254*random()); mass[s] += 1 }
        }
        fillDocks()
    }
    private func canFall(from i:Int, to j:Int)->Bool {
        cells[j]==0 && chamber[j]==chamber[i] && (gap[j]>0 || speed[i]>0)
    }
    // Scan from the floor up. Empty cells around the circular grid form a guard band.
    private func gravity() {
        let n = Self.n, x = sin(rotation), y = cos(rotation), horizontal = abs(x)>abs(y)
        let down = horizontal ? (x>0 ? 1 : -1) : (y>0 ? n : -n)
        let side = horizontal ? n : 1
        let slope = horizontal ? y/abs(x) : x/abs(y)
        let lateral = slope>0 ? side : -side
        // Substeps keep fast grains from tunneling through a separator.
        let acceleration = t.gravity*Self.dt*Self.dt/(1.55*Float(t.fallSteps))
        for _ in 0..<t.fallSteps {
            for r in 1..<n-1 {
                let row = down>0 ? n-1-r : r, reverse = random()<0.5
                for k in 1..<n-1 {
                    let col = reverse ? n-1-k : k
                    let i = horizontal ? col*n+row : row*n+col
                    if cells[i]==0 {continue}
                    let velocity = min(Float(t.fallSteps), speed[i]+acceleration)
                    var j = i+down+(random()<abs(slope) ? lateral : 0)
                    if !canFall(from:i,to:j) {
                        speed[i] = 0
                        guard random()<t.tumble/Float(t.fallSteps) else {continue}
                        let offset = random()<(1+slope)/2 ? side : -side
                        j = i+down+offset
                        // A resting grain needs room beside it to roll off a ledge.
                        if cells[i+offset] != 0 || chamber[i+offset] != chamber[i] {continue}
                        if !canFall(from:i,to:j) && random()<abs(slope)*t.slide {j = i+lateral}
                    } else {
                        speed[i] = velocity
                        if random()*Float(t.fallSteps)>velocity {continue}
                    }
                    if canFall(from:i,to:j) {
                        // Transfer the gap up the pile one grain at a time.
                        // Once loose, the grain can continue through open air.
                        // Let a small patch settle without unpinning a whole column.
                        gap[i] = !illustrated ? 1 : max(1,gap[j])-1
                        gap[j] = 0
                        speed[j] = speed[i]; speed[i] = 0
                        cells[j] = cells[i]; cells[i] = 0
                        if illustrated {
                            region[j] = region[i]
                            accents[j] = accents[i]
                        }
                    }
                }
            }
        }
    }
    @discardableResult func send(_ slot:Int? = nil, dock:Int? = nil) -> Bool {
        guard available>0, !ended else {return false}
        let b:Bottle
        if let slot {
            guard stage.indices.contains(slot), let old = stage[slot], old.age>=t.returnTime else {return false}
            b = old; stage[slot] = nil; b.origin = stagePosition(slot)
        } else {
            guard let i = dock ?? nextSlot, docked.indices.contains(i), let tile = docked[i] else {return false}
            b = Bottle(tile.color,tile.size);b.origin = Self.dock(i)
            b.design = designs[i]
            docked[i] = nil
            fillDocks()
        }
        b.launchWait = gateClear(before:belt.count) ? 0:Self.dt
        b.age = 0; b.angle = landing; b.rate = 0; b.credit = 0; b.suction = 0; b.aim = 0
        if b.launchWait>0 {b.origin = V(156+Float(belt.filter{$0.launchWait>0}.count)*47,498)}
        belt.append(b); cue(.send); return true
    }
    // Reserve the landing point until returning riders have passed it.
    private func gateClear(before index:Int)->Bool {
        let jumpTravel = t.jumpTime*t.beltSpeed*tau/360
        return belt.prefix(index).allSatisfy { other in
            let ahead = other.angle-landing
            return other.launchWait==0 && ahead+jumpTravel>=t.bottleSpacing &&
                ahead<tau-t.bottleSpacing-jumpTravel
        }
    }
    // Cache radial order once. Each spoke contributes at most one surface grain
    // per frame, so the elephant peels a curved strip instead of drilling a hole.
    private static let spokes:[[Int]] = {
        var bins = Array(repeating:[Int](),count:512)
        for i in 0..<n*n {
            let p = point(i)
            if hypot(p.x,p.y)>126 {continue}
            let k = Int((atan2(p.y,p.x)/tau+1)*Float(bins.count)) % bins.count
            bins[k].append(i)
        }
        for k in bins.indices {
            bins[k].sort {
                let a = point($0), b = point($1)
                return a.x*a.x+a.y*a.y > b.x*b.x+b.y*b.y
            }
        }
        return bins
    }()
    private typealias Surface = [(index:Int,score:Float)]
    private func steer(_ b:Bottle, toward target:Float?) {
        let duration = target == nil ? t.aimReturn:t.aimTime
        let delta = (target ?? 0)-b.aim
        if abs(delta)<0.006 {if target == nil {b.aim = 0};return}
        b.aim += delta*(1-exp(-3*Self.dt/duration))
    }
    private func artSurface(_ b:Bottle,finishing:Bool)->Surface {
        guard colors.indices.contains(where:{colors[$0]==b.side && (!illustrated || released[$0]>=0) && mass[$0]>0}) else {
            steer(b,toward:nil)
            return []
        }
        let facing = unit(b.angle-rotation)
        var surface = Surface()
        var candidates = [(Int,V)]()
        let limit = t.aimDegrees*tau/360
        let tangent = tan(limit)
        var total:Float = 0, weightedSide:Float = 0, weightedDepth:Float = 0
        var clearHub = false
        let n = Self.n
        // Open sand can end up completely covered by another color. Reach through
        // it then, so an elephant whose color is open can always collect.
        var exposed = finishing
        for pass in 0...1 where pass==0 || !exposed {
            for i in cells.indices where cells[i] != 0 && (!illustrated || chamber[i]==1) {
                guard colors[Int(region[i])-1]==b.side else {continue}
                if pass==0 && !finishing {
                    guard cells[i-1]==0 || cells[i+1]==0 || cells[i-n]==0 || cells[i+n]==0 else {continue}
                    exposed = true
                }
                let p = Self.point(i)
                if p.x*p.x+p.y*p.y <= t.hubReach*t.hubReach {clearHub = true}
                let radial = p.x*facing.x+p.y*facing.y
                let side = p.y*facing.x-p.x*facing.y
                let depth = beam.pivot-radial
                // Sense from the neutral direction so a turn never reinforces itself.
                let reach = beam.width(at:max(beam.join,radial))+depth*tangent
                guard finishing || (radial >= -beam.radius && abs(side)<=beam.radius/cos(limit)+depth*tangent) else {continue}
                candidates.append((i,V(radial,side)))
                if finishing {
                    weightedSide += side; weightedDepth += depth; total += 1
                    if time-(cleanupStart[b.side] ?? time)>=0.5 {surface.append((i,radial))}
                } else if adaptive && radial>0 {
                    let weight = (1-ease(abs(side)/reach))*ease(radial/beam.radius)/depth
                    weightedSide += side*weight
                    weightedDepth += depth*weight
                    total += weight
                }
            }
        }
        if adaptive {
            let angle = atan2(-weightedSide,weightedDepth)
            // Ease back to center when matching grains are exposed at the hub.
            steer(b,toward:clearHub ? 0 : (total>0 ? max(-limit,min(limit,angle)):nil))
        }
        if !surface.isEmpty {return surface}
        let turn = unit(b.aim)
        for (i,p) in candidates {
            // Undo the same rotation around the trunk root used by the overlay.
            let along = b.aim==0 ? p.x : beam.pivot+(p.x-beam.pivot)*turn.x+p.y*turn.y
            guard along > -beam.overrun else {continue}
            let width = beam.width(at:along)
            let across = abs(p.y*turn.x-(p.x-beam.pivot)*turn.y)/width
            guard across<=1 else {continue}
            let strength = 1-(1-t.beamEdge)*ease(across)
            guard random()<strength else {continue}
            let point = Self.point(i)
            surface.append((i,hypot(point.x,point.y)+strength*10+random()*2))
        }
        return surface
    }
    private func classicSurface(_ b:Bottle)->Surface {
        let count = Self.spokes.count
        let angle = wrapped(b.angle-rotation)
        let center = Int((1+angle/tau)*Float(count))
        let radius = max(1,Int(t.arcDegrees*Float(count)/360))
        var surface = [(index:Int,score:Float)]()
        for offset in -radius...radius {
            let k = (center+offset+count)%count
            for i in Self.spokes[k] where cells[i] != 0 {
                let s = Int(region[i])-1
                if colors[s] != b.side {break}
                let p = Self.point(i)
                let distance = Float(offset)/Float(radius)
                let score = hypot(p.x,p.y)-12*distance*distance+random()*3
                surface.append((i,score))
                break
            }
        }
        return surface
    }
    private var cleanupStart = [Float?](repeating:nil,count:Campaign.colorCount)
    private func cleanupRider(_ side:Int)->Bottle? {
        var total = 0, remaining = 0
        for s in colors.indices where colors[s]==side && (!illustrated || released[s]>=0) {
            total += initial[s]; remaining += mass[s]
        }
        guard remaining>0 && remaining*100<=total*3,
              let i = cells.indices.first(where:{cells[$0]>0 && (!illustrated || chamber[$0]==1) && colors[Int(region[$0])-1]==side})
        else {cleanupStart[side] = nil;return nil}
        let p = Self.point(i)
        let angle = atan2(p.y,p.x)+rotation
        let rider = belt.filter{$0.side==side && $0.left>0 && $0.launchWait<=0 && $0.age>=t.jumpTime}
            .min{abs(wrapped($0.angle-angle))<abs(wrapped($1.angle-angle))}
        if rider==nil {cleanupStart[side] = nil}
        else if cleanupStart[side]==nil {cleanupStart[side] = time}
        return rider
    }
    private func harvest(_ b:Bottle) {
        let finishing = cleanupRider(b.side) === b
        var surface = artSurface(b,finishing:finishing)
        guard !surface.isEmpty else {
            if !illustrated {b.rate = 0;b.credit = 0}
            else {b.rate = max(0,b.rate-Self.dt/t.ramp)}
            return
        }
        surface.sort {$0.score>$1.score}
        b.rate = min(1,b.rate+Self.dt/t.ramp)
        b.credit = min(1,b.credit+Self.dt*t.flow*b.rate*beam.power)
        let capacities = pattern?.units ?? art?.capacity
        for grain in surface {
            let i = grain.index, s = Int(region[i])-1
            let capacity = capacities?[s] ?? 100
            let cost = Float(capacity)/Float(initial[s])
            if b.credit<cost {continue}
            b.credit -= cost
            if illustrated {pickups.append(Self.point(i))}
            gap[i] = !illustrated ? 1 : t.artSettleCells
            cells[i] = 0; speed[i] = 0
            mass[s] -= 1
            // Charge exactly once at each cumulative unit boundary, even
            // when several elephants are collecting the same color.
            if (mass[s]*capacity)%initial[s] < capacity {
                launchGrains(b,i)
                if let art {updateWalls(art,after:s)}
                if let pattern {
                    for next in colors.indices where released[next]<0 && pattern.isReady(next,mass:mass,initial:initial) {
                        openChamber(next)
                    }
                }
                if b.left==0 {break}
            }
        }
        fillDocks()
    }
    func launchGrains(_ b:Bottle,_ first:Int){
        let u = unit(rotation), q = Self.point(first)*((18+t.sandSpan)/126)
        flights.append(Flight(b:b,at:time,from:u*q.x+V(-u.y,u.x)*q.y))
        b.pending += 1; b.left -= 1
    }
    func step() {
        pickups.removeAll(keepingCapacity:true)
        let dt = Self.dt, da = dt*t.beltSpeed*tau/360
        if lost != nil {time += dt;return}
        if freeze>0 {freeze -= dt;return}
        orbit = wrapped(orbit+da);time += dt
        returns.removeAll { time-$0.at>=t.trayReturnTime }
        for case let b? in stage {b.age += dt}
        if won==nil && mass != initial {gravity()}
        while let f = flights.first, time-f.at>=t.flightTime {
            flights.removeFirst(); f.b.pending -= 1; f.b.last = time
            cue(.land(f.b.fill))
        }
        let final = mass.allSatisfy{$0==0} && flights.isEmpty
        for i in belt.indices.reversed() {
            let b = belt[i]
            if b.launchWait>0 {
                if gateClear(before:i) {b.launchWait = 0}
                let ahead = belt.prefix(i).filter{$0.launchWait>0}.count
                b.origin.x = max(156+Float(ahead)*47,b.origin.x-180*dt)
                continue
            }
            b.age += dt
            let target = min(1,Float(b.pending)/5)
            b.suction += (target-b.suction)*min(1,dt*t.suctionHz*10)
            if b.age<t.jumpTime {continue}
            if b.pop<0 && b.age-dt>=t.jumpTime {b.angle = min(departure,b.angle+da)}
            if b.left==0 || (b.angle>=departure && cleanupRider(b.side) !== b) {
                if b.pending>0 {continue}
                if b.left==0 {
                    // Finish the ride under the bridge before showing the pop.
                    if underBridge(b.angle) {continue}
                    if b.pop<0 {b.pop = time;freeze = t.freeze;if !final {cue(.pop)}}
                    if time-b.pop<t.popTime {continue}
                } else if let j = stage.firstIndex(where:{$0==nil}) {
                    stage[j] = b; b.age = 0; cue(.stage)
                } else {
                    // A paid rescue gives the freed tray time to come back
                    // and the player a moment to send a parked elephant.
                    if time<rescueGraceUntil {continue}
                    blockedRider = b
                    lost = time;cue(.lose);return
                }
                returns.append((time,b.angle));belt.remove(at:i);continue
            }
            harvest(b)
        }
        if final && won==nil && !belt.contains(where:{underBridge($0.angle)}) {won = time;cue(.win)}
    }
}
