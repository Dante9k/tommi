import Foundation
import CoreGraphics

/// A weighted fruit on an elastic tether in camera space. Matches the Windows
/// model, including the 240 Hz preparation step and screen-edge sag reduction.
public final class BranchReturn {
    public static let catchSeconds = 0.72, focalLength = 800.0
    private static let step = 1.0 / 240, defaultGravity = 450.0, stiffness = 70.0, reelDelay = 0.34
    public struct Pose {
        public var fruit: CGRect
        public var angle: Double, yaw: Double, pitch: Double, load: Double
        internal var worldStem: VineVector3
    }
    private let root: CGPoint, start: CGRect, home: CGRect
    private let anchor: VineVector3, initial: VineVector3, destination: VineVector3
    private let initialLength: Double, finalLength: Double, reel: TravelTiming
    private var gravity: Double, poses: [Pose] = []
    public let duration: Double
    public private(set) var bounds = CGRect.zero

    public init(root: CGPoint, home: CGRect, start: CGRect, screen: CGRect? = nil) {
        self.root = root; self.home = home; self.start = start
        gravity = screen.map { min(Self.defaultGravity, max(12, ($0.maxY - start.minY - start.height * 0.94) * 1.2)) } ?? Self.defaultGravity
        let far = Self.focalLength * (start.width / home.width - 1)
        anchor = VineVector3(0, 0, far)
        let delta = TomatoAttachment.at(start) - root
        let reelSeconds = max(1.35, min(2.35, 0.9 + delta.vineLength / 1300))
        reel = TravelTiming(duration: reelSeconds, accelerate: reelSeconds * 0.30, brake: reelSeconds * 0.65)
        let steps = Int(ceil((Self.reelDelay + reelSeconds + 1.35) / Self.step))
        duration = Double(steps) * Self.step
        initial = VineVector3(delta.x, delta.y, 0)
        let resting = (TomatoAttachment.at(home) - root) * (start.width / home.width)
        destination = VineVector3(resting.x, resting.y, far)
        initialLength = (initial - anchor).length; finalLength = (destination - anchor).length
        poses = Array(repeating: Pose(fruit: .zero, angle: 0, yaw: 0, pitch: 0, load: 0, worldStem: VineVector3()), count: steps + 1)
        for _ in 0..<12 {
            integrate()
            if screen == nil || fits(screen!) { break }
            gravity *= 0.8
        }
        var preparedBounds = CGRect(origin: root, size: CGSize(width: 1, height: 1))
        for pose in poses {
            let stem = TomatoAttachment.at(pose.fruit), angle = pose.angle * .pi / 180
            let corners = [CGPoint(x: pose.fruit.minX, y: pose.fruit.minY),
                           CGPoint(x: pose.fruit.maxX, y: pose.fruit.minY),
                           CGPoint(x: pose.fruit.minX, y: pose.fruit.maxY),
                           CGPoint(x: pose.fruit.maxX, y: pose.fruit.maxY)].map { point -> CGPoint in
                let offset = point - stem
                return stem + CGPoint(x: offset.x * cos(angle) - offset.y * sin(angle),
                                      y: offset.x * sin(angle) + offset.y * cos(angle))
            }
            let xs = corners.map(\.x), ys = corners.map(\.y)
            let minX = xs.min()!, minY = ys.min()!
            preparedBounds = preparedBounds.union(CGRect(x: minX, y: minY, width: xs.max()! - minX, height: ys.max()! - minY))
        }
        bounds = preparedBounds.insetBy(dx: -64, dy: -64)
    }

    public func sample(_ seconds: Double) -> Pose {
        if seconds >= duration - 1e-9 { return poses[poses.count - 1] }
        let index = max(0, min(Double(poses.count - 1), seconds / Self.step)), i = Int(index)
        if index == 0 || i == poses.count - 1 { return poses[i] }
        let t = index - Double(i), a = poses[i], b = poses[i + 1]
        return project(a.worldStem + (b.worldStem - a.worldStem) * t,
                       angle: a.angle + (b.angle - a.angle) * t, yaw: a.yaw + (b.yaw - a.yaw) * t,
                       pitch: a.pitch + (b.pitch - a.pitch) * t, load: a.load + (b.load - a.load) * t)
    }

    private func project(_ position: VineVector3, angle: Double, yaw: Double, pitch: Double, load: Double) -> Pose {
        let perspective = Self.focalLength / (Self.focalLength + position.z)
        let size = start.width * perspective
        let stem = root + CGPoint(x: position.x, y: position.y) * perspective
        return Pose(fruit: CGRect(x: stem.x - size * TomatoAttachment.x, y: stem.y - size * TomatoAttachment.y, width: size, height: size),
                    angle: angle, yaw: yaw, pitch: pitch, load: load, worldStem: position)
    }

    private func integrate() {
        var p = initial, v = VineVector3()
        var tilt = 0.0, tiltSpeed = 0.0, yaw = 0.0, pitch = 0.0, pitchSpeed = 0.0
        for i in poses.indices {
            let t = Double(i) * Self.step
            if i > 0 {
                let previous = t - Self.step
                let a = acceleration(previous, p, v)
                let bv = v + a * (Self.step / 2)
                let b = acceleration(previous + Self.step / 2, p + v * (Self.step / 2), bv)
                let cv = v + b * (Self.step / 2)
                let c = acceleration(previous + Self.step / 2, p + bv * (Self.step / 2), cv)
                let dv = v + c * Self.step
                let d = acceleration(t, p + cv * Self.step, dv)
                p = p + (v + bv * 2 + cv * 2 + dv) * (Self.step / 6)
                v = v + (a + b * 2 + c * 2 + d) * (Self.step / 6)
                let perspective = Self.focalLength / (Self.focalLength + p.z)
                let screenSpeed = perspective * (v.x - p.x * v.z / (Self.focalLength + p.z))
                let target = max(-23, min(23, screenSpeed * 0.065))
                tiltSpeed += (38 * (target - tilt) - 7 * tiltSpeed) * Self.step
                tilt += tiltSpeed * Self.step
                yaw += (max(-32, min(32, v.z * 0.032)) - yaw) * Self.step * 5
                let pitchTarget = max(-8, min(28, v.z * 0.028))
                pitchSpeed += (32 * (pitchTarget - pitch) - 7 * pitchSpeed) * Self.step
                pitch += pitchSpeed * Self.step
            }
            let settle = vineSmooth((t - (duration - 0.8)) / 0.8)
            let displayed = p + (destination - p) * settle
            let load = min(1.5, tension(t, p, v) / gravity) * (1 - reel.fraction(t - Self.reelDelay))
            poses[i] = project(displayed, angle: tilt * (1 - settle), yaw: yaw * (1 - settle), pitch: pitch * (1 - settle), load: load * (1 - settle))
        }
        poses[0] = project(initial, angle: 0, yaw: 0, pitch: 0, load: 0); poses[0].fruit = start
        poses[poses.count - 1] = project(destination, angle: 0, yaw: 0, pitch: 0, load: 0)
        poses[poses.count - 1].fruit = home
    }
    private func restLength(_ time: Double) -> Double {
        initialLength + (max(1, finalLength - gravity / Self.stiffness) - initialLength) * reel.fraction(time - Self.reelDelay)
    }
    private func tension(_ time: Double, _ p: VineVector3, _ v: VineVector3) -> Double {
        let offset = p - anchor, length = max(1, offset.length), direction = offset / length
        return max(0, Self.stiffness * (length - restLength(time)) + 2 * sqrt(Self.stiffness) * VineVector3.dot(v, direction))
    }
    private func acceleration(_ time: Double, _ p: VineVector3, _ v: VineVector3) -> VineVector3 {
        let offset = p - anchor, direction = offset / max(1, offset.length)
        let damping = 2.5 + 4.5 * reel.fraction(time - Self.reelDelay)
        return VineVector3(0, gravity, 0) - direction * tension(time, p, v) - v * damping
    }
    private func fits(_ screen: CGRect) -> Bool {
        for pose in poses {
            let stem = TomatoAttachment.at(pose.fruit), angle = pose.angle * .pi / 180, size = pose.fruit.width
            let offset = CGPoint(x: size * (0.5 - TomatoAttachment.x), y: size * (0.5 - TomatoAttachment.y))
            let center = stem + CGPoint(x: offset.x * cos(angle) - offset.y * sin(angle), y: offset.x * sin(angle) + offset.y * cos(angle))
            let radius = size * 0.44
            if center.x - radius < screen.minX || center.x + radius > screen.maxX || center.y + radius > screen.maxY { return false }
        }
        return true
    }
}
