import Foundation
let t = try JSONDecoder().decode(Tuning.self,from:Data(contentsOf:URL(fileURLWithPath:"Native/Game/Level.json")))
let mode = Int(CommandLine.arguments[1])!
for n in (mode==0 ? 1:12)...Campaign.count {
    let g = Level(t,quick:true,number:n,difficulty:mode)
    let units = g.pattern?.units ?? g.art?.capacity ?? Array(repeating:100,count:g.colors.count)
    precondition(g.initial.allSatisfy{$0>0})
    let tiles = g.waves.flatMap{$0}
    precondition(tiles.count==g.deliverySizes.count)
    for c in 0..<4 {
        let sand = g.colors.indices.filter{g.colors[$0]==c}.map{units[$0]}.reduce(0,+)
        let space = tiles.indices.filter{tiles[$0]==c}.map{g.deliverySizes[$0]}.reduce(0,+)
        precondition(sand==space)
    }
    for frame in 0..<10800 where !g.ended {
        if frame%60==0 {
            let open = g.colors.indices.filter{g.mass[$0]>0 && (!g.illustrated || g.released[$0]>=0)}.map{g.colors[$0]}
            if let i = g.stage.firstIndex(where:{open.contains($0?.side ?? -1)}) {g.send(i)}
            else if let i = g.delivered.firstIndex(where:{open.contains($0 ?? -1)}) {g.send(dock:i)}
            else if g.belt.isEmpty {g.send()}
        }
        g.step()
    }
    print(n,mode,g.won != nil ? "WIN":"FAIL",Int(g.time),g.mass)
    if g.won == nil {print(g.belt.map{$0.left},g.stage.map{$0?.left},g.delivered,g.cells.filter{$0>0}.count)}
    fflush(stdout)
    precondition(g.won != nil && g.mass.allSatisfy{$0==0})
}
