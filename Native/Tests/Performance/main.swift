import Foundation

let url = URL(fileURLWithPath:"Native/Game/Level.json")
let tuning = try JSONDecoder().decode(Tuning.self,from:Data(contentsOf:url))
let game = Level(tuning,quick:false,number:18)
_ = game.send()
let start = CFAbsoluteTimeGetCurrent()
for i in 0..<300 {
    game.rotation = Float(i)*0.012
    game.step()
}
let elapsed = CFAbsoluteTimeGetCurrent()-start
print(String(format:"Level 18, 300 steps: %.3f seconds",elapsed))
