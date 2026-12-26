import Foundation
// Plays every level in the shipping sand engine.
// Usage: campaign <difficulty -1|0|1> [careless attempts per level]
//
// The planner only uses what the screen shows: open sand, the front elephants,
// the preview behind them and staging. It never turns the wheel, so it proves a
// board needs neither hidden information, precise aim nor a purchase.
let t = try JSONDecoder().decode(Tuning.self,from:Data(contentsOf:URL(fileURLWithPath:"Native/Game/Level.json")))
let mode = CommandLine.arguments.count>1 ? Int(CommandLine.arguments[1])! : 0
let careless = CommandLine.arguments.count>2 ? Int(CommandLine.arguments[2])! : 0

func units(_ g:Level)->[Int] {
    g.pattern?.units ?? g.art?.capacity ?? Array(repeating:100,count:g.colors.count)
}
/// Sand of a color that is not yet claimed by an elephant on the belt.
func unclaimed(_ g:Level,_ color:Int)->Int {
    let u = units(g)
    let open = g.colors.indices.filter{g.colors[$0]==color && (!g.illustrated || g.released[$0]>=0)}
        .map{(g.mass[$0]*u[$0]+g.initial[$0]-1)/g.initial[$0]}.reduce(0,+)
    return open-g.belt.filter{$0.side==color}.map(\.left).reduce(0,+)
}
func plan(_ g:Level){
    if let i = g.stage.firstIndex(where:{$0.map{unclaimed(g,$0.side)>0} ?? false}) {g.send(i);return}
    if let i = g.delivered.firstIndex(where:{$0.map{unclaimed(g,$0)>0} ?? false}) {g.send(dock:i);return}
    // Nothing useful is in front. Wait for current riders, then park one blocker.
    guard g.belt.isEmpty, g.returns.isEmpty else {return}
    g.send()
}
struct Result {var won = false, time:Float = 0, peak = 0, sends = 0, returns = 0, blind:Float = 0, choices = 0, rule = true, colors = 0, frames = 0}
func play(_ n:Int,seed:UInt64?)->Result {
    let g = Level(t,quick:true,number:n,difficulty:mode)
    var result = Result(), state = seed ?? 0
    func random(_ k:Int)->Int {state = state &* 6364136223846793005 &+ 1442695040888963407;return Int(state>>33)%k}
    g.cue = { cue in if case .send = cue {result.sends += 1};if case .stage = cue {result.returns += 1} }
    for frame in 0..<15000 where !g.ended {
        if seed==nil {
            if frame%30==0 {
                let fronts = g.delivered.compactMap{$0}
                if !fronts.isEmpty && !fronts.contains(where:g.isOpen) && !g.stage.contains(where:{$0.map{g.isOpen($0.side)} ?? false}) {result.blind += 0.5}
                if Set(fronts).count>1 {result.choices += 1}
                plan(g)
            }
        } else if frame%45==0 {
            // Taps something at random, ignoring colors and locks.
            let taps = g.delivered.indices.filter{g.delivered[$0] != nil}.map{$0+10}+g.stage.indices.filter{g.stage[$0] != nil}
            if !taps.isEmpty {
                let pick = taps[random(taps.count)]
                if pick>=10 {g.send(dock:pick-10)} else {g.send(pick)}
            }
        }
        g.step()
        // Docks never hold a locked color, and a new shift arrives as soon as
        // they are all empty and an unlocked elephant is waiting.
        let empty = g.delivered.allSatisfy{$0==nil}
        result.rule = result.rule && !(empty && g.queued.joined().contains{$0.early || g.isOpen($0.color)})
        for i in 0..<3 {
            if let tile = g.docked[i] {result.rule = result.rule && (tile.early || g.isOpen(tile.color))}
        }
        let shown = Set(g.delivered.compactMap{$0}).count
        if shown>0 {result.frames += 1;if shown>1 {result.colors += 1}}
        result.peak = max(result.peak,g.stage.compactMap{$0}.count)
    }
    result.won = g.won != nil && g.mass.allSatisfy{$0==0} && g.waitingCount==0 && g.stage.allSatisfy{$0==nil}
    result.time = g.time
    return result
}

precondition(Set((1...Campaign.count).map(Campaign.name)).count==Campaign.count)
precondition(Campaign.chapters.count*Campaign.chapterLength==Campaign.count)
var lines = [String](repeating:"",count:Campaign.count+1), failed = [Int]()
let lock = NSLock()
DispatchQueue.concurrentPerform(iterations:Campaign.count){ index in
    let n = index+1
    let g = Level(t,quick:true,number:n,difficulty:mode)
    let tiles = g.lanes.flatMap{$0}
    var ok = g.initial.allSatisfy{$0>0}
    // Every elephant's color exists and its capacity is needed, exactly.
    for c in 0..<Campaign.colorCount {
        let sand = g.colors.indices.filter{g.colors[$0]==c}.map{units(g)[$0]}.reduce(0,+)
        ok = ok && sand==tiles.filter{$0.color==c}.map(\.size).reduce(0,+)
    }
    // An open color always has room, because later layers never reuse it.
    ok = ok && (g.pattern == nil || Set(g.colors).count==g.colors.count)
    // The opening always offers a playable elephant.
    ok = ok && g.delivered.contains{$0.map(g.isOpen) ?? false}
    let r = play(n,seed:nil)
    // Winnable within the waiting places.
    ok = ok && r.won && r.peak<=Level.spaces && r.rule
    var wins = 0
    for k in 0..<careless {let c = play(n,seed:UInt64(n*1000+k));ok = ok && c.rule;if c.won {wins += 1}}
    let sizes = tiles.map(\.size)
    lock.lock()
    lines[n] = "\(n)\t\(Campaign.tier(n))\t\(ok ? "OK":"FAIL")\telephants \(tiles.count)\tshown \(sizes.min()!*2)-\(sizes.max()!*2)\ttime \(Int(r.time))\tpeak \(r.peak)\twait \(Int(r.blind))\tchoices \(r.choices)\treturns \(r.returns)\tmixed \(r.colors*100/max(1,r.frames))"+(careless>0 ? "\tcareless \(wins*100/careless)":"")
    if !ok {failed.append(n)}
    lock.unlock()
}
print(lines.dropFirst().joined(separator:"\n"))
print("Difficulty \(mode): \(Campaign.count-failed.count) of \(Campaign.count) levels won with visible information only")
if !failed.isEmpty {print("Failed: \(failed.sorted())");exit(1)}
