import AppKit
import TomatoCore

/// Core motion uses desktop points measured downwards from the primary screen's
/// top edge. Keep that basis fixed across secondary displays (including negative origins).
enum DesktopCoordinates {
    static var top: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }
    static func toTopLeft(_ point: NSPoint) -> CGPoint { CGPoint(x: point.x, y: top - point.y) }
    static func toAppKit(_ point: CGPoint) -> NSPoint { NSPoint(x: point.x, y: top - point.y) }
    static func toTopLeft(_ rect: NSRect) -> CGRect { CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height) }
    static func toAppKit(_ rect: CGRect) -> NSRect { NSRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height) }
}

/// A compact input window at rest; the temporary larger animation surface always
/// lets desktop clicks through. Motion stops scheduling frames once it settles.
final class HangingWindow: NSPanel {
    let motion: HangingMotion
    let surface: HangingSurface
    private let detachAction: () -> Void
    private let completeAction: () -> Void
    private let settingsAction: () -> Void
    private var timer: Timer?
    private var globalMonitor: Any?, localMonitor: Any?
    private var down = CGPoint.zero
    private(set) var grabbed = false
    private var closedForOwner = false
    private var startReturnClock = false
    static var now: Double { ProcessInfo.processInfo.systemUptime }
    var hasFrameTimer: Bool { timer != nil }
    var canTrackPointer: Bool { globalMonitor != nil }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(motion: HangingMotion, snapshot: NSImage?, detach: @escaping () -> Void,
         complete: @escaping () -> Void, settings: @escaping () -> Void) {
        self.motion = motion
        surface = HangingSurface(motion: motion, snapshot: snapshot)
        detachAction = detach; completeAction = complete; settingsAction = settings
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Tommi"; backgroundColor = .clear; isOpaque = false; hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        hidesOnDeactivate = false; isReleasedWhenClosed = false; animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        acceptsMouseMovedEvents = true
        contentView = surface; surface.owner = self
        refreshLanguage()
        let events: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp, .rightMouseDragged]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: events) { [weak self] event in
            guard let self else { return }
            if event.type == .leftMouseUp { self.releasePull() }
            self.updateHitTesting()
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: events) { [weak self] event in
            self?.updateHitTesting()
            return event
        }
    }
    func refreshLanguage() {
        let label = localized("Pull down to pick the tomato · Right-click for preferences", "向下拉摘下番茄 · 右键打开偏好设置")
        surface.toolTip = label; surface.setAccessibilityLabel(label)
    }
    func setBounds(_ bounds: CGRect) {
        let rounded = CGRect(x: floor(bounds.minX), y: floor(bounds.minY),
                             width: ceil(bounds.maxX) - floor(bounds.minX), height: ceil(bounds.maxY) - floor(bounds.minY))
        setFrame(DesktopCoordinates.toAppKit(rounded), display: false)
        surface.origin = rounded.origin; surface.needsDisplay = true
        updateHitTesting()
    }
    func animate() {
        guard !closedForOwner else { return }
        if !motion.animating { updateHitTesting(); return }
        if timer == nil {
            startReturnClock = motion.phase == .returning
            timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.frame() }
            RunLoop.main.add(timer!, forMode: .common)
        }
        updateHitTesting()
    }
    private func frame() {
        let now = Self.now
        if startReturnClock { motion.startReturnClock(time: now); startReturnClock = false }
        motion.advance(time: now); surface.needsDisplay = true
        if !motion.animating {
            stopFrames()
            if motion.phase == .complete { completeAction(); return }
            compactBounds()
        }
        updateHitTesting()
    }
    private func compactBounds() {
        setBounds(CGRect(x: motion.fruit.minX - 64, y: motion.root.y - 20,
                         width: 220, height: max(310, motion.fruit.maxY - motion.root.y + 170)))
    }
    private func stopFrames() { timer?.invalidate(); timer = nil }
    /// Ignore the transparent canvas. Only the fruit and its stem accept a pull.
    func hitFruit(_ point: CGPoint) -> Bool {
        let r = motion.fruit
        guard r.width > 0, r.height > 0 else { return false }
        let x = (point.x - r.minX) / r.width, y = (point.y - r.minY) / r.height
        // Body ellipse plus the leafy stem. The margin keeps the small fruit easy
        // to acquire without a full rectangular input layer over the desktop.
        return pow((x - 0.50) / 0.48, 2) + pow((y - 0.59) / 0.40, 2) <= 1
            || (x >= 0.29 && x <= 0.73 && y >= 0.08 && y <= 0.40)
    }
    private func updateHitTesting() {
        guard !closedForOwner else { return }
        let interactive = motion.phase == .hanging || motion.phase == .rebounding || motion.phase == .pulling
        ignoresMouseEvents = !grabbed && (!interactive || !hitFruit(DesktopCoordinates.toTopLeft(NSEvent.mouseLocation)))
    }
    func beginPull(at point: CGPoint) {
        guard !closedForOwner, motion.phase == .hanging || motion.phase == .rebounding,
              hitFruit(point) else { return }
        motion.grab(time: Self.now); stopFrames(); down = point; grabbed = true
        ignoresMouseEvents = false; makeFirstResponder(surface)
        surface.needsDisplay = true
    }
    func pull(to point: CGPoint) {
        guard grabbed else { return }
        let ready = motion.pull(x: point.x - down.x, y: point.y - down.y)
        surface.needsDisplay = true
        if ready { grabbed = false; detachAction(); updateHitTesting() }
    }
    func releasePull() {
        guard grabbed else { return }
        grabbed = false; motion.release(time: Self.now)
        if Artwork.reducedMotion {
            motion.advance(time: Self.now + 0.72); surface.needsDisplay = true
            compactBounds(); updateHitTesting()
        } else { animate() }
    }
    func pick() { detachAction() }
    func openSettings() { releasePull(); settingsAction() }
    func closeForOwner() {
        guard !closedForOwner else { return }
        closedForOwner = true; grabbed = false; stopFrames()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }; globalMonitor = nil
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }; localMonitor = nil
        orderOut(nil); super.close()
    }
    override func close() { if closedForOwner { super.close() } else { detachAction() } }
    deinit {
        timer?.invalidate()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }
}

final class HangingSurface: NSView {
    weak var owner: HangingWindow?
    let motion: HangingMotion
    let snapshot: NSImage?
    var origin = CGPoint.zero
    private var sections = Array(repeating: VineProjection.Section(), count: 65)
    private var normals = Array(repeating: CGPoint.zero, count: 65)
    private let bud = VineBudArtwork()
    private(set) var renderCount = 0
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    init(motion: HangingMotion, snapshot: NSImage?) {
        self.motion = motion; self.snapshot = snapshot
        super.init(frame: .zero)
        wantsLayer = true; layerContentsRedrawPolicy = .duringViewResize
        setAccessibilityElement(true); setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { owner?.beginPull(at: DesktopCoordinates.toTopLeft(NSEvent.mouseLocation)) }
    override func mouseDragged(with event: NSEvent) { owner?.pull(to: DesktopCoordinates.toTopLeft(NSEvent.mouseLocation)) }
    override func mouseUp(with event: NSEvent) { owner?.releasePull() }
    override func rightMouseDown(with event: NSEvent) { owner?.openSettings() }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 49 { owner?.pick() }
        else if event.keyCode == 53 { owner?.releasePull() }
        else { super.keyDown(with: event) }
    }
    override func accessibilityPerformPress() -> Bool {
        guard let owner else { return false }
        owner.pick(); return true
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(bounds); c.saveGState(); c.translateBy(x: -origin.x, y: -origin.y)
        c.setAlpha(motion.opacity); c.beginTransparencyLayer(auxiliaryInfo: nil)
        let stem = motion.stem
        var joinVisibility = 0.0
        var tip = VineProjection.Section()
        if motion.branch > 0 {
            let vine = VineProjection(root: motion.root, stem: stem, fruitSize: motion.fruit.width,
                                      load: motion.load, angle: motion.angle, yaw: motion.yaw, pitch: motion.pitch)
            let t = motion.branch
            tip = vine.sample(t)
            joinVisibility = motion.contact * (1 - motion.bud.presence) * max(0, 1 - hypot(tip.center.x - stem.x, tip.center.y - stem.y) / (6 * motion.fruit.width / 220))
            let length = hypot(tip.tangent.x, tip.tangent.y)
            let neckLength = 43 * tip.scale / (220.0 / 76) * (1 - 0.72 * motion.bud.merge) * motion.bud.presence
            let neck = length > 0.0001 ? CGPoint(x: tip.tangent.x / length * neckLength, y: tip.tangent.y / length * neckLength) : .zero
            for i in sections.indices {
                var section = vine.sample(t * Double(i) / Double(sections.count - 1))
                let u = max(0, (Double(i) / Double(sections.count - 1) - 0.7) / 0.3)
                let smooth = u * u * (3 - 2 * u), derivative = 6 * u * (1 - u) / max(0.0001, t * 0.3)
                section.center.x -= neck.x * smooth; section.center.y -= neck.y * smooth
                section.tangent.x -= neck.x * derivative; section.tangent.y -= neck.y * derivative
                sections[i] = section
                let norm = hypot(section.tangent.x, section.tangent.y)
                let multiplier = norm > 0.01 ? section.scale * section.width / norm : 0
                normals[i] = CGPoint(x: -section.tangent.y * multiplier, y: section.tangent.x * multiplier)
            }
            c.saveGState(); c.setAlpha(0.55 + 0.45 * t); c.beginTransparencyLayer(auxiliaryInfo: nil)
            for (width, offset, color) in [(4.2, 0.0, VineDrawing.bark), (2.7, 0.0, VineDrawing.green), (0.65, -0.7, VineDrawing.light)] {
                c.addPath(ribbon(width: width, offset: offset)); c.setFillColor(color); c.fillPath()
            }
            if t < 1 {
                VineDrawing.ellipse(c, tip.center, 2.1 * tip.scale, 2.1 * tip.scale, VineDrawing.bark)
                VineDrawing.ellipse(c, tip.center, 1.35 * tip.scale, 1.35 * tip.scale, VineDrawing.green)
            }
            drawLeaf(c, vine: vine, position: 0.42, growth: t, angle: -18, scale: 0.82)
            drawLeaf(c, vine: vine, position: 0.70, growth: t, angle: 194, scale: 0.56)
            c.endTransparencyLayer(); c.restoreGState()
            bud.draw(c, tip: tip, pose: motion.bud, front: false)
        }
        c.saveGState(); c.translateBy(x: stem.x, y: stem.y)
        c.rotate(by: motion.angle * .pi / 180)
        c.concatenate(CGAffineTransform(a: 1, b: 0, c: tan(-motion.yaw * 0.18 * .pi / 180), d: 1, tx: 0, ty: 0))
        c.scaleBy(x: cos(motion.yaw * .pi / 180), y: cos(motion.pitch * .pi / 180))
        c.translateBy(x: -stem.x, y: -stem.y)
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        let fruit = motion.fruit
        let rawRect = CGRect(x: fruit.minX + fruit.width * 0.05, y: fruit.minY + fruit.height * 18 / 440,
                             width: fruit.width * 0.9, height: fruit.height * 0.9)
        Artwork.tomato.draw(in: rawRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        if motion.editor > 0 { snapshot?.draw(in: fruit, from: .zero, operation: .sourceOver, fraction: motion.editor, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high]) }
        if joinVisibility > 0 {
            c.saveGState(); c.setAlpha(joinVisibility); c.translateBy(x: stem.x, y: stem.y)
            let axis = TomatoAttachment.incoming()
            c.rotate(by: atan2(-axis.x, axis.y)); c.scaleBy(x: fruit.width / 220, y: fruit.height / 220)
            c.addPath(VineDrawing.stemJoin); c.clip()
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            c.drawLinearGradient(VineDrawing.stemGradient, start: CGPoint(x: -5.8, y: 0), end: CGPoint(x: 5.8, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.setBlendMode(.destinationIn)
            c.drawLinearGradient(VineDrawing.stemFade, start: CGPoint(x: 0, y: -6), end: CGPoint(x: 0, y: 6), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.endTransparencyLayer()
            c.restoreGState()
        }
        c.saveGState(); c.setBlendMode(.sourceAtop)
        c.setAlpha(min(1, (abs(motion.yaw) + abs(motion.pitch)) / 50))
        c.drawLinearGradient(VineDrawing.turnGradient, start: fruit.origin, end: CGPoint(x: fruit.maxX, y: fruit.minY + fruit.height * 0.8), options: [])
        let distance = max(0, min(1, (220 / fruit.width - 1) / (220.0 / HangingMotion.restSize - 1)))
        c.setAlpha(distance * 0.12); c.setFillColor(VineDrawing.distanceLight); c.fill(fruit)
        c.restoreGState(); c.endTransparencyLayer(); c.restoreGState()
        if motion.branch > 0 { bud.draw(c, tip: tip, pose: motion.bud, front: true) }
        c.endTransparencyLayer(); c.restoreGState(); renderCount += 1
    }
    private func ribbon(width: Double, offset: Double) -> CGPath {
        let path = CGMutablePath()
        for i in sections.indices {
            let point = CGPoint(x: sections[i].center.x + normals[i].x * (offset - width / 2), y: sections[i].center.y + normals[i].y * (offset - width / 2))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        for i in sections.indices.reversed() { path.addLine(to: CGPoint(x: sections[i].center.x + normals[i].x * (offset + width / 2), y: sections[i].center.y + normals[i].y * (offset + width / 2))) }
        path.closeSubpath(); return path
    }
    private func drawLeaf(_ c: CGContext, vine: VineProjection, position: Double, growth: Double, angle: Double, scale: Double) {
        var unfurl = max(0, min(1, (growth - position * 0.35) / 0.65))
        guard unfurl > 0 else { return }; unfurl = unfurl * unfurl * (3 - 2 * unfurl)
        let section = vine.sample(position * growth), bend = atan2(section.tangent.y, section.tangent.x) * 180 / .pi - 90
        c.saveGState(); c.setAlpha(unfurl); c.translateBy(x: section.center.x, y: section.center.y)
        c.rotate(by: (angle + bend * 0.65) * .pi / 180)
        let size = scale * section.scale * (0.35 + 0.65 * unfurl); c.scaleBy(x: size, y: size)
        VineDrawing.stroke(c, VineDrawing.petiole, color: VineDrawing.green, width: 2.7)
        VineDrawing.stroke(c, VineDrawing.petiole, color: VineDrawing.vein, width: 0.55)
        c.saveGState(); c.addPath(VineDrawing.leaf); c.clip()
        c.drawLinearGradient(VineDrawing.leafGradient, start: CGPoint(x: 7, y: -13), end: CGPoint(x: 36, y: 4), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState()
        c.addPath(VineDrawing.fold); c.setFillColor(VineDrawing.leafFold); c.fillPath()
        VineDrawing.stroke(c, VineDrawing.veins, color: VineDrawing.vein, width: 0.55); c.restoreGState()
    }
}
