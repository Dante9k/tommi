import Foundation
import CoreGraphics

public enum HangingPhase { case hanging, pulling, rebounding, returning, detaching, complete }

/// Absolute monotonic time keeps the Windows and Mac trajectories independent
/// of refresh rate, delayed frames, and how often the model is sampled.
public final class HangingMotion {
    public static let pullThreshold = 96.0, restSize = 60.0, restOpacity = 0.62
    public static let maxReturnDuration = 8.5, detachDuration = 0.68
    private let home: CGRect, originalRoot: CGPoint, screen: CGRect?
    private var from = CGRect.zero, target = CGRect.zero, grabOffset = CGPoint.zero
    private var returning: BranchReturn?, reach: VineReach?
    private var started = 0.0, fromAngle = 0.0, fromBranch = 0.0, fromEditor = 0.0
    private var fromYaw = 0.0, fromPitch = 0.0, fromContact = 0.0, fromLoad = 0.0
    private var fromBud = BudBite()
    public private(set) var reachDuration = 0.0, returnDuration = 0.0
    public private(set) var phase: HangingPhase = .hanging
    public private(set) var fruit: CGRect, root: CGPoint
    public private(set) var angle = 0.0, branch = 1.0, editor = 0.0
    public private(set) var yaw = 0.0, pitch = 0.0, contact = 1.0, load = 0.0
    public private(set) var bud = BudBite(merge: 1)
    public var returnBounds: CGRect { returning?.bounds ?? fruit }
    public var stem: CGPoint { TomatoAttachment.at(fruit) }
    public var animating: Bool { phase == .rebounding || phase == .returning || phase == .detaching }
    public var opacity: Double {
        let distance = (220 / fruit.width - 1) / (220 / home.width - 1)
        return 1 - (1 - Self.restOpacity) * vineSmooth(distance)
    }
    public init(home: CGRect, root: CGPoint, screen: CGRect? = nil) {
        self.home = home; self.originalRoot = root; self.screen = screen
        fruit = home; self.root = root
    }
    public func beginReturn(editor: CGRect, time: Double) {
        from = editor; fruit = editor; root = originalRoot
        let trajectory = BranchReturn(root: originalRoot, home: home, start: editor, screen: screen)
        let approach = VineReach(VineProjection(root: originalRoot, stem: stem, fruitSize: editor.width, load: 0))
        returning = trajectory; reach = approach
        reachDuration = approach.duration + BranchReturn.catchSeconds
        returnDuration = reachDuration + trajectory.duration
        started = time; phase = .returning; branch = 0; self.editor = 1
        angle = 0; yaw = 0; pitch = 0; contact = 0; load = 0
        bud = BudBite.sample(elapsed: 0, arrival: approach.duration)
    }
    public func grab(time: Double) {
        advance(time: time)
        guard phase == .hanging || phase == .rebounding else { return }
        grabOffset = fruit.origin - home.origin
        phase = .pulling
    }
    public func startReturnClock(time: Double) {
        if phase == .returning { started = time }
    }
    @discardableResult public func pull(x: Double, y: Double) -> Bool {
        guard phase == .pulling else { return false }
        let pull = CGPoint(x: max(-42, min(42, grabOffset.x + x * 0.45)), y: max(-8, min(100, grabOffset.y + y * 0.72)))
        fruit = CGRect(origin: home.origin + pull, size: home.size)
        angle = -pull.x * 0.28
        return y >= Self.pullThreshold
    }
    public func release(time: Double) {
        guard phase == .pulling else { return }
        from = fruit; fromAngle = angle; started = time; phase = .rebounding
    }
    public func detach(editor: CGRect, time: Double) {
        from = fruit; fromAngle = angle; fromBranch = branch; fromEditor = self.editor
        fromYaw = yaw; fromPitch = pitch; fromContact = contact; fromLoad = load; fromBud = bud
        target = editor; started = time; phase = .detaching
    }
    public func advance(time: Double) {
        let elapsed = max(0, time - started)
        switch phase {
        case .rebounding:
            let t = vineClamp(elapsed / 0.72)
            let spring = exp(-6 * t) * (cos(9 * t) + 6.0 / 9 * sin(9 * t)) * (1 - vineSmooth(t))
            fruit = CGRect(origin: home.origin + (from.origin - home.origin) * spring, size: home.size)
            angle = fromAngle * spring
            if t == 1 { phase = .hanging }
        case .returning:
            guard let reach, let returning else { return }
            let approachSeconds = reach.duration
            branch = reach.progress(elapsed)
            bud = BudBite.sample(elapsed: elapsed, arrival: approachSeconds)
            contact = vineSmooth((elapsed - approachSeconds) / BranchReturn.catchSeconds)
            var swing = max(0, elapsed - reachDuration)
            if swing < 1e-8 {
                swing = 0
                if elapsed >= reachDuration - 1e-8 { contact = 1 }
            }
            let pose = returning.sample(swing)
            fruit = pose.fruit; angle = pose.angle; yaw = pose.yaw; pitch = pose.pitch; load = pose.load
            root = originalRoot; editor = 1 - vineSmooth(swing / 0.55)
            if elapsed >= returnDuration - 1e-8 {
                fruit = home; root = originalRoot; angle = 0; editor = 0; yaw = 0; pitch = 0; load = 0
                phase = .hanging
            }
        case .detaching:
            let t = vineClamp(elapsed / Self.detachDuration), growth = vineSmooth(t)
            fruit = CGRect(origin: from.origin + (target.origin - from.origin) * growth,
                           size: CGSize(width: from.width + (target.width - from.width) * growth,
                                        height: from.height + (target.height - from.height) * growth))
            angle = fromAngle * (1 - growth); yaw = fromYaw * (1 - growth); pitch = fromPitch * (1 - growth)
            contact = fromContact * (1 - vineSmooth(elapsed / 0.16))
            bud = fromBud.fade(1 - vineSmooth(elapsed / 0.18))
            load = fromLoad * (1 - growth); branch = fromBranch * (1 - vineSmooth(elapsed / 0.22))
            editor = fromEditor + (1 - fromEditor) * vineSmooth((t - 0.45) / 0.55)
            if t == 1 { phase = .complete }
        default: break
        }
    }
}

public final class IdleDeadline {
    private var last = 0.0
    public init() {}
    public func touch(_ time: Double) { last = time }
    public func due(_ time: Double, eligible: Bool) -> Bool {
        if !eligible { last = time; return false }
        return time - last >= 60
    }
}
