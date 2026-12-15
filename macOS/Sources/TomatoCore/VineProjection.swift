import Foundation
import CoreGraphics

// This model uses the same downward-positive coordinate system as the Windows
// implementation. AppKit coordinates are converted only at the window boundary.
internal func vineClamp(_ value: Double) -> Double { max(0, min(1, value)) }
internal func vineSmooth(_ value: Double) -> Double {
    let t = vineClamp(value)
    return t * t * t * (10 + t * (-15 + 6 * t))
}
internal func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
internal func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
internal func * (a: CGPoint, b: Double) -> CGPoint { CGPoint(x: a.x * b, y: a.y * b) }
internal extension CGPoint {
    var vineLength: Double { hypot(x, y) }
}

internal struct VineVector3 {
    var x: Double, y: Double, z: Double
    init(_ x: Double = 0, _ y: Double = 0, _ z: Double = 0) { self.x = x; self.y = y; self.z = z }
    var length: Double { sqrt(x * x + y * y + z * z) }
    static func + (a: Self, b: Self) -> Self { Self(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Self, b: Self) -> Self { Self(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Self, b: Double) -> Self { Self(a.x * b, a.y * b, a.z * b) }
    static func / (a: Self, b: Double) -> Self { Self(a.x / b, a.y / b, a.z / b) }
    static func dot(_ a: Self, _ b: Self) -> Double { a.x * b.x + a.y * b.y + a.z * b.z }
}

public enum TomatoAttachment {
    // Cut stem face in the shared 1254-square artwork, through its texture inset.
    public static let x = (22 + 396 * 684.0 / 1254) / 440
    public static let y = (18 + 396 * 162.0 / 1254) / 440
    public static func at(_ fruit: CGRect) -> CGPoint {
        CGPoint(x: fruit.minX + fruit.width * x, y: fruit.minY + fruit.height * y)
    }
    public static func incoming(angle: Double = 0, yaw: Double = 0, pitch: Double = 0) -> CGPoint {
        var x = -0.42 * cos(yaw * .pi / 180)
        let y = 0.9075 * cos(pitch * .pi / 180)
        x += tan(-yaw * 0.18 * .pi / 180) * y
        let turn = angle * .pi / 180
        let vector = CGPoint(x: x * cos(turn) - y * sin(turn), y: x * sin(turn) + y * cos(turn))
        return vector * (1 / vector.vineLength)
    }
}

public struct BudBite {
    public var presence: Double, mouth: Double, merge: Double
    public init(presence: Double = 0, mouth: Double = 0, merge: Double = 0) {
        self.presence = presence; self.mouth = mouth; self.merge = merge
    }
    public static func sample(elapsed: Double, arrival: Double) -> BudBite {
        let contact = elapsed - arrival
        let merge = vineSmooth((contact - 0.28) / 0.44)
        return BudBite(presence: vineSmooth(elapsed / 0.12) * (1 - vineSmooth((merge - 0.78) / 0.22)),
                       mouth: (0.15 + 0.85 * vineSmooth((elapsed / arrival - 0.5) / 0.36)) * (1 - vineSmooth(contact / 0.18)),
                       merge: merge)
    }
    public func fade(_ amount: Double) -> BudBite {
        BudBite(presence: presence * amount, mouth: mouth, merge: merge)
    }
}

public final class VineProjection {
    public struct Section {
        public var center: CGPoint, tangent: CGPoint
        public var scale: Double, depth: Double, width: Double
        public init(center: CGPoint = .zero, tangent: CGPoint = .zero, scale: Double = 0, depth: Double = 0, width: Double = 0) {
            self.center = center; self.tangent = tangent; self.scale = scale; self.depth = depth; self.width = width
        }
    }
    private let root: CGPoint, stem: CGPoint, incoming: CGPoint, bow: CGPoint
    private let a: VineVector3, b: VineVector3, c: VineVector3, d: VineVector3
    private let curl: Double

    public init(root: CGPoint, stem: CGPoint, fruitSize: Double, load: Double,
                angle: Double = 0, yaw: Double = 0, pitch: Double = 0) {
        self.root = root; self.stem = stem
        incoming = TomatoAttachment.incoming(angle: angle, yaw: yaw, pitch: pitch)
        let span = stem - root
        let slack = 1 / (1 + max(0, span.vineLength - 54) / 90)
        let foreground = vineClamp((fruitSize - HangingMotion.restSize) / (220 - HangingMotion.restSize))
        let arch = foreground / (1 + load * 0.6)
        var normal = CGPoint(x: span.y, y: -span.x)
        if normal.vineLength > 0.001 { normal = normal * (1 / normal.vineLength) }
        bow = normal * (min(80, span.vineLength * 0.14) * arch)
        curl = min(550, max(0, stem.y - root.y - 20) * 2.2) * arch
        let bend1 = root + CGPoint(x: -32 * slack - abs(span.x) * 0.12 * arch,
                                   y: max(16, span.y * (0.28 + 0.30 * arch)) + load * 12)
        var bend2 = stem + CGPoint(x: -span.x * 0.015 * arch - 23 * slack,
                                  y: -max(16, min(180, span.vineLength * 0.32)) * arch - 16 * (1 - arch))
        bend2.y = max(root.y + 12, bend2.y)
        let far = BranchReturn.focalLength * (220 / HangingMotion.restSize - 1)
        let near = BranchReturn.focalLength * (220 / fruitSize - 1)
        func lift(_ point: CGPoint, _ depth: Double) -> VineVector3 {
            let inverse = 1 + depth / BranchReturn.focalLength
            return VineVector3((point.x - root.x) * inverse, (point.y - root.y) * inverse, depth)
        }
        a = lift(root, far); b = lift(bend1, far * 0.98 + near * 0.02)
        c = lift(bend2, near - 650 * arch); d = lift(stem, near)
    }

    public func sample(_ position: Double) -> Section {
        let t = vineClamp(position), s = 1 - t
        let p = a * (s * s * s) + b * (3 * s * s * t) + c * (3 * s * t * t) + d * (t * t * t)
        let v = (b - a) * (3 * s * s) + (c - b) * (6 * s * t) + (d - c) * (3 * t * t)
        let perspective = BranchReturn.focalLength / (BranchReturn.focalLength + p.z)
        let curve = sin(.pi * t), bend = curve * curve
        let bendSpeed = Double.pi * sin(2 * .pi * t)
        let hook = curl * pow(t, 6) * (1 - t), hookSpeed = curl * pow(t, 5) * (6 - 7 * t)
        var center = root + CGPoint(x: p.x, y: p.y) * perspective + bow * bend + CGPoint(x: 0, y: -hook)
        var tangent = CGPoint(x: v.x - p.x * v.z / (BranchReturn.focalLength + p.z),
                              y: v.y - p.y * v.z / (BranchReturn.focalLength + p.z)) * perspective + bow * bendSpeed + CGPoint(x: 0, y: -hookSpeed)
        let u = max(0, (t - 0.78) / 0.22)
        let blend = u * u * (3 - 2 * u), blendSpeed = 6 * u * (1 - u) / 0.22
        let endVelocity = incoming * max(60, min(240, (stem - root).vineLength * 0.4))
        let aligned = stem + endVelocity * (t - 1)
        tangent = tangent * (1 - blend) + endVelocity * blend + (aligned - center) * blendSpeed
        center = center + (aligned - center) * blend
        return Section(center: center, tangent: tangent, scale: 220.0 / 76 * perspective, depth: p.z, width: 1 - 0.24 * blend)
    }
}

public final class TravelTiming {
    private let duration: Double, accelerate: Double, brake: Double, area: Double
    public init(duration: Double, accelerate: Double, brake: Double) {
        self.duration = duration
        let fit = min(1, duration / (accelerate + brake))
        self.accelerate = accelerate * fit; self.brake = brake * fit
        area = duration - (self.accelerate + self.brake) / 2
    }
    public func fraction(_ seconds: Double) -> Double {
        if seconds <= 0 { return 0 }
        if seconds >= duration - 1e-9 { return 1 }
        if seconds < accelerate {
            let u = seconds / accelerate
            return accelerate * (u * u * u - 0.5 * u * u * u * u) / area
        }
        let cruise = duration - accelerate - brake
        if seconds <= duration - brake { return (accelerate / 2 + seconds - accelerate) / area }
        let v = (seconds - duration + brake) / brake
        return (accelerate / 2 + cruise + brake * (v - v * v * v + 0.5 * v * v * v * v)) / area
    }
}

public final class VineReach {
    private static let samples = 512
    private var distances = [Double](repeating: 0, count: samples + 1)
    private let timing: TravelTiming
    public let length: Double, duration: Double
    public init(_ vine: VineProjection) {
        var previous = vine.sample(0).center
        for i in 1...Self.samples {
            let point = vine.sample(Double(i) / Double(Self.samples)).center
            distances[i] = distances[i - 1] + (point - previous).vineLength
            previous = point
        }
        length = distances[Self.samples]
        duration = max(0.55, min(3.2, length / 1300 + 0.22))
        timing = TravelTiming(duration: duration, accelerate: duration * 0.30, brake: duration * 0.65)
    }
    public func progress(_ seconds: Double) -> Double {
        let fraction = timing.fraction(seconds)
        if fraction == 0 || fraction == 1 { return fraction }
        let distance = length * fraction
        var low = 0, high = Self.samples
        while high - low > 1 {
            let middle = (low + high) / 2
            if distances[middle] < distance { low = middle } else { high = middle }
        }
        let blend = (distance - distances[low]) / max(0.000001, distances[high] - distances[low])
        return (Double(low) + blend) / Double(Self.samples)
    }
}
