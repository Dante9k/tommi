import XCTest
import CoreGraphics
@testable import TomatoCore

// The acceptance cases intentionally match HangingVerification.cs on Windows:
// both products must satisfy the same interaction and continuity requirements.
final class HangingTests: XCTestCase {
    private let home = CGRect(x: 628, y: 54, width: 60, height: 60)
    private let editor = CGRect(x: 180, y: 230, width: 220, height: 220)
    private func motion() -> HangingMotion { HangingMotion(home: home, root: CGPoint(x: 658, y: -4)) }
    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    func testOneMinuteIdleRequiresUninterruptedEligibility() {
        let idle = IdleDeadline(); idle.touch(10)
        XCTAssertFalse(idle.due(69.99, eligible: true)); XCTAssertTrue(idle.due(70, eligible: true))
        idle.touch(80)
        XCTAssertFalse(idle.due(1000, eligible: false))
        XCTAssertFalse(idle.due(1059, eligible: true)); XCTAssertTrue(idle.due(1060, eligible: true))
    }
    func testShortPullReboundsWithoutJumpAndLongPullPicks() {
        let m = motion()
        XCTAssertEqual(m.opacity, 0.62, accuracy: 1e-9)
        m.grab(time: 0)
        XCTAssertFalse(m.pull(x: 400, y: 0), "Horizontal movement cannot pick")
        XCTAssertFalse(m.pull(x: 0, y: 95)); XCTAssertTrue(m.pull(x: 0, y: 96))
        XCTAssertGreaterThan(m.fruit.minY, home.minY); XCTAssertLessThan(m.fruit.minY - home.minY, 96)
        m.release(time: 0); let released = m.fruit
        m.advance(time: 0.001)
        XCTAssertLessThan(distance(m.fruit.origin, released.origin) / 0.001, 15)
        m.advance(time: 0.3); let spring = m.fruit
        m.grab(time: 0.3); m.pull(x: 0, y: 0)
        XCTAssertEqual(m.fruit, spring, "Regrabbing cannot snap to home")
        m.release(time: 0.3); m.advance(time: 2)
        XCTAssertEqual(m.fruit, home); XCTAssertEqual(m.phase, .hanging); XCTAssertFalse(m.animating)
        m.grab(time: 3); m.pull(x: -20, y: 100); let picked = m.fruit
        m.detach(editor: editor, time: 3); m.advance(time: 3)
        XCTAssertEqual(m.fruit, picked)
        m.advance(time: 3.23)
        XCTAssertEqual(m.branch, 0); XCTAssertGreaterThan(m.fruit.width, 60); XCTAssertLessThan(m.fruit.width, 220)
        XCTAssertGreaterThan(m.opacity, 0.62); XCTAssertLessThan(m.opacity, 1)
        m.advance(time: 4)
        XCTAssertEqual(m.fruit, editor); XCTAssertEqual(m.editor, 1); XCTAssertEqual(m.phase, .complete)
    }
    func testReturnStartsOnFirstFrameAndWaitsForBite() {
        let m = motion(); m.beginReturn(editor: editor, time: 0)
        m.startReturnClock(time: 20); m.advance(time: 20)
        XCTAssertEqual(m.fruit, editor); XCTAssertEqual(m.branch, 0); XCTAssertEqual(m.contact, 0)
        let arrival = m.reachDuration - BranchReturn.catchSeconds
        m.advance(time: 20 + arrival)
        XCTAssertEqual(m.fruit, editor); XCTAssertGreaterThan(m.bud.mouth, 0.99); XCTAssertEqual(m.bud.presence, 1)
        m.advance(time: 20 + arrival + 0.22)
        XCTAssertEqual(m.fruit, editor); XCTAssertEqual(m.bud.mouth, 0); XCTAssertEqual(m.bud.merge, 0)
        m.advance(time: 20 + arrival + 0.5)
        XCTAssertEqual(m.fruit, editor); XCTAssertGreaterThan(m.bud.merge, 0.2); XCTAssertLessThan(m.bud.merge, 0.9)
        m.advance(time: 20 + m.reachDuration)
        XCTAssertEqual(m.fruit, editor); XCTAssertEqual(m.branch, 1); XCTAssertEqual(m.contact, 1)
        XCTAssertLessThan(m.bud.presence, 1e-6); XCTAssertGreaterThan(m.bud.merge, 0.999999)
        m.advance(time: 20 + m.returnDuration)
        XCTAssertEqual(m.fruit, home); XCTAssertEqual(m.editor, 0); XCTAssertFalse(m.animating)
    }
    func testInterruptedBiteAndDepthMotionPreservePoseBeforeHandoff() {
        for offset in [-0.1, 0.08, 0.4, 1.4] {
            let m = motion(); m.beginReturn(editor: editor, time: 0)
            let time = m.reachDuration - BranchReturn.catchSeconds + offset
            m.advance(time: time)
            let fruit = m.fruit, bud = m.bud
            let values = [m.angle, m.yaw, m.pitch, m.contact, m.load, m.opacity, m.branch, m.editor]
            m.detach(editor: editor, time: time); m.advance(time: time)
            XCTAssertEqual(m.fruit, fruit)
            XCTAssertEqual([m.angle, m.yaw, m.pitch, m.contact, m.load, m.opacity, m.branch, m.editor], values)
            XCTAssertEqual(m.bud.presence, bud.presence); XCTAssertEqual(m.bud.mouth, bud.mouth); XCTAssertEqual(m.bud.merge, bud.merge)
            m.advance(time: time + 0.19); XCTAssertEqual(m.bud.presence, 0)
            m.advance(time: time + 1)
            XCTAssertEqual(m.fruit, editor); XCTAssertEqual(m.phase, .complete)
            XCTAssertEqual(m.yaw, 0); XCTAssertEqual(m.pitch, 0); XCTAssertEqual(m.contact, 0); XCTAssertEqual(m.load, 0)
        }
    }
    func testFrameRateAndSleepDoNotChangeTrajectory() {
        let direct = motion(); direct.beginReturn(editor: editor, time: 0); direct.advance(time: 3)
        for hz in [30, 60, 144] {
            let m = motion(); m.beginReturn(editor: editor, time: 0)
            for i in 0..<(hz * 3) { m.advance(time: Double(i) / Double(hz)) }
            m.advance(time: 3)
            XCTAssertEqual(m.fruit, direct.fruit); XCTAssertEqual(m.angle, direct.angle)
            XCTAssertEqual(m.branch, direct.branch); XCTAssertEqual(m.bud.presence, direct.bud.presence)
            m.advance(time: 1000)
            XCTAssertEqual(m.phase, .hanging); XCTAssertEqual(m.fruit, home)
        }
    }
    func testVineSharesStemPivotTangentAndPerspective() {
        let root = CGPoint(x: 826, y: -4), stem = CGPoint(x: 180, y: 258.4)
        let vine = VineProjection(root: root, stem: stem, fruitSize: 220, load: 0)
        XCTAssertLessThan(distance(vine.sample(0).center, root), 1e-5)
        XCTAssertLessThan(distance(vine.sample(1).center, stem), 1e-5)
        XCTAssertGreaterThan(vine.sample(1).scale / vine.sample(0).scale, 3.6)
        var previous = root, minDepth = vine.sample(0).depth, maxScale = 0.0
        for i in 1...100 {
            let section = vine.sample(Double(i) / 100)
            XCTAssertGreaterThan(section.depth, -BranchReturn.focalLength * 0.3)
            XCTAssertLessThan(distance(section.center, previous), 25)
            XCTAssertEqual(section.scale, 220.0 / 76 * BranchReturn.focalLength / (BranchReturn.focalLength + section.depth), accuracy: 1e-5)
            minDepth = min(minDepth, section.depth); maxScale = max(maxScale, section.scale); previous = section.center
        }
        XCTAssertLessThan(minDepth, -80); XCTAssertGreaterThan(maxScale, vine.sample(1).scale * 1.1)
        for size in [60.0, 120, 220] {
            for angle in [-23.0, 0, 23] {
                let cap = TomatoAttachment.at(CGRect(x: 100, y: 200, width: size, height: size))
                let tip = VineProjection(root: root, stem: cap, fruitSize: size, load: 0.5, angle: angle, yaw: 20, pitch: 15).sample(1)
                XCTAssertLessThan(distance(tip.center, cap), 1e-5)
                let incoming = TomatoAttachment.incoming(angle: angle, yaw: 20, pitch: 15)
                let length = hypot(tip.tangent.x, tip.tangent.y)
                XCTAssertEqual(tip.tangent.x / length, incoming.x, accuracy: 1e-5)
                XCTAssertEqual(tip.tangent.y / length, incoming.y, accuracy: 1e-5)
            }
        }
    }
    func testReachAcceleratesAndBrakesAlongDistance() {
        let vine = VineProjection(root: CGPoint(x: 826, y: -4), stem: CGPoint(x: 180, y: 258.4), fruitSize: 220, load: 0)
        let reach = VineReach(vine)
        let near = VineReach(VineProjection(root: CGPoint(x: 826, y: -4), stem: CGPoint(x: 730, y: 90), fruitSize: 220, load: 0))
        XCTAssertGreaterThan(reach.duration, near.duration + 0.2)
        XCTAssertEqual(reach.progress(0), 0); XCTAssertEqual(reach.progress(reach.duration), 1)
        var previousSpeed = 0.0, peak = 0.0
        for t in stride(from: 0.001, to: reach.duration, by: 0.001) {
            let speed = distance(vine.sample(reach.progress(t)).center, vine.sample(reach.progress(t - 0.001)).center) / 0.001
            XCTAssertLessThan(abs(speed - previousSpeed), 35)
            peak = max(peak, speed); previousSpeed = speed
        }
        for fraction in [0.08, 0.85] {
            let t = reach.duration * fraction
            let slow = distance(vine.sample(reach.progress(t)).center, vine.sample(reach.progress(t - 0.001)).center) / 0.001
            XCTAssertGreaterThan(peak, slow * 5)
        }
        XCTAssertLessThan(distance(vine.sample(reach.progress(0.01)).center, vine.sample(0).center) / 0.01, peak * 0.03)
        XCTAssertLessThan(distance(vine.sample(1).center, vine.sample(reach.progress(reach.duration - 0.01)).center) / 0.01, peak * 0.03)
    }
    func testReturnPhysicsAndDisplayBoundaries() {
        let physicsRoot = CGPoint(x: 1846, y: -4)
        let start = CGRect(x: 700, y: 300, width: 220, height: 220)
        let perch = CGRect(x: 1816, y: 32, width: 60, height: 60)
        let path = BranchReturn(root: physicsRoot, home: perch, start: start, screen: CGRect(x: 0, y: 0, width: 1920, height: 1080))
        let attached = TomatoAttachment.at(start), fallen = TomatoAttachment.at(path.sample(0.1).fruit)
        XCTAssertGreaterThan(fallen.x, attached.x); XCTAssertGreaterThan(fallen.y, attached.y)
        XCTAssertGreaterThan(path.sample(0.2).fruit.width, start.width * 0.98)
        var loaded = false, receding = false, minimumSize = start.width
        var previousStem = attached, previousVelocity = CGPoint.zero
        for i in 1...1080 {
            let pose = path.sample(Double(i) / 240), stem = TomatoAttachment.at(pose.fruit)
            let velocity = CGPoint(x: (stem.x - previousStem.x) * 240, y: (stem.y - previousStem.y) * 240)
            XCTAssertLessThan(stem.y - attached.y, 100)
            XCTAssertLessThan(distance(velocity, previousVelocity), 30)
            XCTAssertLessThanOrEqual(pose.fruit.width, minimumSize + 0.15)
            let projection = BranchReturn.focalLength / (BranchReturn.focalLength + pose.worldStem.z)
            XCTAssertEqual(pose.fruit.width, start.width * projection, accuracy: 1e-5)
            XCTAssertEqual(stem.x, physicsRoot.x + pose.worldStem.x * projection, accuracy: 1e-5)
            XCTAssertEqual(stem.y, physicsRoot.y + pose.worldStem.y * projection, accuracy: 1e-5)
            loaded = loaded || pose.load > 0.1
            receding = receding || (pose.worldStem.z > 600 && abs(pose.yaw) > 20 && abs(pose.pitch) > 15)
            minimumSize = min(minimumSize, pose.fruit.width); previousStem = stem; previousVelocity = velocity
        }
        XCTAssertTrue(loaded && receding); XCTAssertEqual(path.sample(path.duration).fruit, perch)
        let displays = [CGRect(x: 0, y: 0, width: 1920, height: 1080), CGRect(x: -1920, y: -1080, width: 1920, height: 1080),
                        CGRect(x: 0, y: 0, width: 3440, height: 1440), CGRect(x: 0, y: 0, width: 1280, height: 720), CGRect(x: 0, y: 0, width: 1024, height: 600)]
        for display in displays {
            let perch = CGRect(x: display.maxX - 104, y: display.minY + 32, width: 60, height: 60)
            let anchor = CGPoint(x: perch.minX + 30, y: display.minY - 4)
            for x in [display.minX, display.midX - 110, display.maxX - 220] {
                for y in [display.minY, display.midY - 110, display.maxY - 220] {
                    let origin = CGRect(x: x, y: y, width: 220, height: 220)
                    let m = HangingMotion(home: perch, root: anchor, screen: display); m.beginReturn(editor: origin, time: 0)
                    var previous = origin
                    for i in 0...Int(ceil(m.returnDuration * 240)) {
                        m.advance(time: Double(i) / 240)
                        XCTAssertEqual(m.root, anchor); XCTAssertTrue(m.angle.isFinite && m.fruit.minX.isFinite)
                        XCTAssertLessThan(distance(m.fruit.origin, previous.origin), 40)
                        let size = m.fruit.width, tilt = m.angle * .pi / 180
                        let ox = size * (0.5 - TomatoAttachment.x), oy = size * (0.5 - TomatoAttachment.y)
                        let center = CGPoint(x: m.stem.x + ox * cos(tilt) - oy * sin(tilt), y: m.stem.y + ox * sin(tilt) + oy * cos(tilt))
                        XCTAssertGreaterThanOrEqual(center.x - size * 0.44, display.minX - 0.1)
                        XCTAssertLessThanOrEqual(center.x + size * 0.44, display.maxX + 0.1)
                        XCTAssertLessThanOrEqual(center.y + size * 0.44, display.maxY + 0.1)
                        previous = m.fruit
                    }
                    XCTAssertEqual(m.fruit, perch); XCTAssertFalse(m.animating)
                }
            }
        }
    }
}
