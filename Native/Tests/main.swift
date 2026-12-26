import Foundation
let t = try JSONDecoder().decode(Tuning.self,from:Data(contentsOf:URL(fileURLWithPath:"Native/Game/Level.json")))
var beam = SuctionBeam(t)
beam.degrees = 90
precondition(beam.degrees==25 && beam.width(at:0)>0)
precondition(beam.width(at:-beam.overrun)<0.01 && beam.width(at:beam.capCenter)>beam.width(at:0))
// Leave only the last unit of gold at the hub, with the trunk turned away.
for direction:Float in [-1,1] {
    let hub = Level(t,quick:false,number:6)
    let remaining = hub.initial[2]/50
    let nearest = hub.cells.indices.sorted {
        let a = Level.point($0), b = Level.point($1)
        return a.x*a.x+a.y*a.y < b.x*b.x+b.y*b.y
    }.prefix(remaining)
    hub.cells = [UInt8](repeating:0,count:hub.cells.count)
    for i in nearest {hub.cells[i] = 1}
    hub.mass = [0,0,remaining]
    hub.updateWalls(.flower,after:0)
    hub.updateWalls(.flower,after:1)
    let elephant = Bottle(2,1)
    elephant.age = 1
    elephant.angle = hub.landing
    elephant.aim = direction*t.aimDegrees*tau/360
    hub.belt.append(elephant)
    for _ in 0..<120 {hub.step()}
    precondition(hub.won != nil && elephant.left==0 && hub.mass[2]==0)
}
// Pink remains behind the watermelon rind throughout this lap.
let lap = Level(t,quick:false,number:7)
let rider = Bottle(1,20)
rider.angle = lap.landing
lap.belt.append(rider)
while rider.age<t.jumpTime {lap.step()}
precondition(rider.angle==lap.landing && rider.angle>Level.bridge+t.beltGap/2 && rider.angle<tau/4)
for _ in 0..<90 {lap.step()}
precondition(rider.angle>tau/4)
var passedUnder = false
for _ in 0..<720 where rider.angle<lap.landing+tau {
    lap.step()
    if lap.underBridge(rider.angle) {passedUnder = true}
}
precondition(passedUnder && rider.angle>=lap.landing+tau)
precondition(lap.belt.first === rider && lap.stage[0]==nil && !lap.underBridge(rider.angle))
for _ in 0..<90 where lap.stage[0]==nil {lap.step()}
precondition(lap.stage[0] === rider && rider.angle==lap.departure)
for mode in 0...3 {
    let g = Level(t,quick:mode==1)
    var pops = 0, staged = 0, landed = 0
    g.cue = { event in
        switch event {
        case .land: landed += 1
        case .pop,.win: pops += 1;print("pop",g.time)
        case .stage: staged += 1
        default: break
        }
    }
    // With a full lap the continuously turning wheel nearly follows the belt.
    // Allow three complete relative turns for repeated staging and relaunches.
    let relativeSpeed = t.beltSpeed*tau/360 - 0.007/Level.dt
    let frames = mode==3 ? Int(3*tau/relativeSpeed/Level.dt) : 5400
    for frame in 0..<frames {
        if mode==2 && frame<740,let b = g.belt.first {
            // Hold the other color in front of the first elephant for its lap.
            let wrong = g.colors.firstIndex(where:{$0 != b.side})!
            g.rotation = b.angle+tau/4-Float(wrong)*g.span
        }
        else if mode==2 {g.rotation = 0}
        if mode==3 {g.rotation += 0.007}
        if frame%35==0 && (mode != 2 || frame==0 || frame>740) {
            for i in g.stage.indices {_ = g.send(i)}
            g.send()
        }
        g.step()
        precondition(g.available>=0 && g.available<=Level.plates)
        if g.won != nil && g.available==Level.plates {break}
    }
    print(mode,g.won as Any,landed,staged,g.available)
    precondition(g.won != nil && pops==g.lanes.flatMap{$0}.count && landed==200 && g.available==Level.plates && !g.cells.contains(where:{$0 != 0}))
    if mode==2 {precondition(staged>0)}
}
precondition(t.campaign.count==5)
for number in 1...5 {
    for reverse in [false,true] {
        let g = Level(t,quick:true,number:number)
        var landed = 0, wins = 0
        g.cue = { event in
            switch event {
            case .land: landed += 1
            case .win: wins += 1
            default: break
            }
        }
        for frame in 0..<7200 {
            if frame%60==0 {
                if let j = g.stage.firstIndex(where:{$0 != nil}) {g.send(j)}
                else {g.send(dock: reverse ? g.delivered.lastIndex(where:{$0 != nil}) : g.nextSlot)}
            }
            g.step()
            precondition(g.available>=0 && g.available<=Level.plates)
            if g.won != nil && g.available==Level.plates {break}
        }
        print("Level",number,"reverse",reverse,"won",g.won as Any,"landings",landed)
        precondition(wins==1 && landed==100*g.colors.count && g.available==Level.plates && g.nextSlot==nil)
        precondition(!g.cells.contains(where:{$0 != 0}) && g.stage.allSatisfy{$0==nil})
    }
}
let jam = Level(t,quick:false,number:4)
// Isolate the staging system from suction strength and angle changes.
jam.beam.power = 0
for i in 0...Level.spaces {
    precondition(jam.send())
    while let b = jam.belt.first, jam.lost==nil {
        let wrong = jam.colors.firstIndex(where:{$0 != b.side})!
        jam.rotation = b.angle+tau/4-Float(wrong)*jam.span
        jam.step()
    }
    precondition((jam.lost != nil)==(i==Level.spaces))
}
precondition(!jam.send(0))
print("Overflow checked on the fifth return")
let preservedMass = jam.mass
let preservedDelivery = jam.delivered
precondition(jam.canRescue && jam.rescue())
precondition(!jam.ended && !jam.canRescue && jam.stage.count==Level.spaces+1)
precondition(jam.mass==preservedMass && jam.delivered==preservedDelivery)
precondition(!jam.rescue())
precondition(jam.stage.allSatisfy{$0 != nil})
// A second elephant already near the exit should not cause another loss
// before the player has had a chance to send one of the four staged ones.
let waitingRider = Bottle(0,20)
waitingRider.angle = jam.departure
waitingRider.age = 1
jam.belt.append(waitingRider)
for _ in 0..<60 {jam.step()}
precondition(!jam.ended && jam.belt.contains{$0 === waitingRider})
jam.step()
precondition(jam.stage.allSatisfy{$0 != nil})
precondition(jam.mass==preservedMass)
for _ in 0..<90 {jam.step()}
precondition(jam.lost != nil && !jam.rescue())
print("One-time rescue and preserved sand checked")

let preview = Level(t,quick:true,number:4)
let queued = preview.upcoming, firstRow = preview.delivered
precondition(queued.count==3 && firstRow.allSatisfy{$0 != nil})
let waiting = preview.waitingCount
precondition(preview.send(dock:1) && !preview.send(dock:3))
// A tapped spot stays empty until the whole shift has been sent.
precondition(preview.delivered[1]==nil && !preview.send(dock:1))
precondition(preview.delivered[0]==firstRow[0] && preview.delivered[2]==firstRow[2])
precondition(preview.upcoming.map{$0.color}==queued.map{$0.color} && preview.waitingCount==waiting-1)
precondition(preview.send(dock:0) && preview.delivered[0]==nil)
precondition(preview.send(dock:2))
for item in queued {
    precondition(preview.delivered[item.slot]==item.color && preview.sizes[item.slot]==item.capacity)
}
print("Independent lanes and preview checked")

// Bury all of an open color under another. Its elephant must still collect.
let buried = Level(t,quick:false,number:9)
for i in buried.region.indices where buried.region[i]>0 {
    let p = Level.point(i)
    buried.region[i] = hypot(p.x,p.y)<40 ? 2:1
    buried.chamber[i] = 1
}
buried.mass = [1,2,3].map{s in buried.region.filter{Int($0)==s}.count}
buried.released[1] = 0
let digger = Bottle(buried.colors[1],5)
digger.age = 1
digger.angle = buried.landing
buried.belt.append(digger)
for _ in 0..<600 where digger.left>0 {buried.step()}
precondition(digger.left==0)
print("Buried open sand stays collectable")

// Powers last for one run: one extra tray, one extra space and one giant.
let boosted = Level(t,quick:false,number:30)
precondition(boosted.plates==Level.plates && boosted.addTray() && boosted.plates==Level.plates+1 && !boosted.addTray())
precondition(boosted.available==Level.plates+1)
precondition(boosted.addSpace() && boosted.stage.count==Level.spaces+1 && !boosted.addSpace())
precondition(Level(t,quick:false,number:30).plates==Level.plates)
let dock = boosted.delivered.indices.first{boosted.giantTarget(dock:$0)}!
let color = boosted.delivered[dock]!, units = boosted.sizes[dock]
let before = boosted.mass.reduce(0,+)
precondition(boosted.giant(dock:dock) && !boosted.giant(dock:dock))
precondition(boosted.mass.reduce(0,+)<before && boosted.colors.contains(color))
print("Powers checked: tray, space and a giant that took \(units) units")

// Hearts: a run takes one, a win returns it, one regrows every 30 minutes.
let heartStore = UserDefaults(suiteName:"sand-hearts-test")!
heartStore.removePersistentDomain(forName:"sand-hearts-test")
var clock = Date(timeIntervalSince1970:1_000_000)
var hearts = Hearts(defaults:heartStore,now:{clock})
precondition(hearts.count==5 && hearts.nextIn==nil)
for _ in 0..<5 {precondition(hearts.take())}
precondition(hearts.count==0 && !hearts.take() && hearts.nextIn==Hearts.refillSeconds)
clock += 29*60
precondition(hearts.count==0)
clock += 61
precondition(hearts.count==1 && abs(hearts.nextIn!-(30*60-1))<0.5)
clock += 10*3600
precondition(hearts.count==5 && hearts.nextIn==nil)
precondition(hearts.take());hearts.give()
precondition(hearts.count==5)
precondition(hearts.take() && hearts.take());clock -= 3600
precondition(hearts.count==3)
hearts.fill()
precondition(hearts.count==5)
heartStore.removePersistentDomain(forName:"sand-hearts-test")
print("Hearts checked")
