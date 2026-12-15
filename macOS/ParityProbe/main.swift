import Foundation
import TomatoCore

// Both native implementations consume the same desktop scenarios. CI compares
// actual trajectories, projection and input transitions, not source-code text.
let args = CommandLine.arguments
guard args.count == 3 else { fatalError("Usage: ParityProbe cases.csv output.csv") }
let lines = try String(contentsOfFile: args[1], encoding: .utf8).split(whereSeparator: \.isNewline).dropFirst()
var output: [String] = []
func emit(_ key: String, _ values: [Double]) { output.append(([key] + values.map { String(format: "%.12g", locale: Locale(identifier: "en_US_POSIX"), $0) }).joined(separator: ",")) }
func sample(_ key: String, _ m: HangingMotion) {
    let phases: [HangingPhase] = [.hanging, .pulling, .rebounding, .returning, .detaching, .complete]
    emit(key, [Double(phases.firstIndex(of: m.phase)!), m.fruit.minX, m.fruit.minY, m.fruit.width, m.fruit.height, m.angle, m.branch, m.editor, m.yaw, m.pitch, m.contact, m.load, m.opacity, m.bud.presence, m.bud.mouth, m.bud.merge])
    let projection = VineProjection(root: m.root, stem: m.stem, fruitSize: m.fruit.width, load: m.load, angle: m.angle, yaw: m.yaw, pitch: m.pitch)
    for (i, t) in [0.0, 0.25, 0.78, 0.9, 1.0].enumerated() {
        let s = projection.sample(t)
        emit(key + "-vine-\(i)", [s.center.x, s.center.y, s.tangent.x, s.tangent.y, s.scale, s.depth, s.width])
    }
}
for line in lines {
    let fields = line.split(separator: ",").map(String.init)
    let n = fields.dropFirst().map { Double($0)! }
    let editor = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    let screen = CGRect(x: n[4], y: n[5], width: n[6], height: n[7])
    let home = CGRect(x: screen.maxX - 74 - 60 * TomatoAttachment.x, y: screen.minY + 32, width: 60, height: 60)
    let root = CGPoint(x: TomatoAttachment.at(home).x, y: screen.minY - 4)
    let m = HangingMotion(home: home, root: root, screen: screen)
    m.beginReturn(editor: editor, time: 10)
    emit(fields[0] + "-duration", [m.reachDuration, m.returnDuration])
    let bounds = m.returnBounds
    emit(fields[0] + "-bounds", [bounds.minX, bounds.minY, bounds.width, bounds.height])
    for (i, fraction) in [0.0, 0.01, 0.1, 0.25, 0.5, 0.75, 0.9, 1.0].enumerated() {
        m.advance(time: 10 + m.returnDuration * fraction)
        sample(fields[0] + "-return-\(i)", m)
    }
    // Fresh models keep each timeline monotonic after the coarse return reaches
    // its terminal state. Sample the actual mouth/merge boundaries explicitly.
    let bite = HangingMotion(home: home, root: root, screen: screen)
    bite.beginReturn(editor: editor, time: 300)
    let arrival = bite.reachDuration - BranchReturn.catchSeconds
    for (i, elapsed) in [arrival, arrival + 0.22, arrival + 0.50, bite.reachDuration].enumerated() {
        bite.advance(time: 300 + elapsed)
        sample(fields[0] + "-bite-\(i)", bite)
    }
    // Time spent preparing geometry/creating a window cannot skip its opening.
    let delayed = HangingMotion(home: home, root: root, screen: screen)
    delayed.beginReturn(editor: editor, time: 500)
    delayed.startReturnClock(time: 520)
    for (i, elapsed) in [0.0, 0.22, delayed.reachDuration, delayed.returnDuration].enumerated() {
        delayed.advance(time: 520 + elapsed)
        sample(fields[0] + "-first-frame-\(i)", delayed)
    }
    m.grab(time: 100)
    emit(fields[0] + "-threshold", [m.pull(x: 20, y: 95.999) ? 1 : 0, m.pull(x: 20, y: 96) ? 1 : 0])
    m.release(time: 100)
    m.advance(time: 100.36); sample(fields[0] + "-rebound", m)
    m.advance(time: 100.72); sample(fields[0] + "-rest", m)
    m.beginReturn(editor: editor, time: 200)
    m.advance(time: 200 + m.reachDuration + 0.2)
    m.detach(editor: editor, time: 210)
    m.advance(time: 210.34); sample(fields[0] + "-interrupt", m)
    m.advance(time: 210.68); sample(fields[0] + "-complete", m)
}
let idle = IdleDeadline(); idle.touch(10)
emit("idle", [idle.due(69.99, eligible: true) ? 1 : 0, idle.due(70, eligible: true) ? 1 : 0, idle.due(71, eligible: false) ? 1 : 0, idle.due(130.99, eligible: true) ? 1 : 0, idle.due(131, eligible: true) ? 1 : 0])
try FileManager.default.createDirectory(at: URL(fileURLWithPath: args[2]).deletingLastPathComponent(), withIntermediateDirectories: true)
try (output.joined(separator: "\n") + "\n").write(toFile: args[2], atomically: true, encoding: .utf8)
print("Exported \(output.count) native Swift parity samples")
