import AppKit
import TomatoCore

/// Owns the handoff between the editor and the hanging fruit. Geometry uses the
/// same top-left desktop coordinates and logical points as the Windows edition.
final class IdleController {
    unowned let controller: AppController
    private let deadline = IdleDeadline()
    private var area = CGRect.zero
    private var editor = CGRect.zero
    private var eventMonitor: Any?
    private(set) var window: HangingWindow?
    private(set) var diagnostic = ""
    var isHanging: Bool { window != nil }
    static var now: Double { ProcessInfo.processInfo.systemUptime }

    init(controller: AppController) {
        self.controller = controller
        touch()
        controller.panel.acceptsMouseMovedEvents = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .scrollWheel, .keyDown, .mouseMoved]) { [weak self] event in
            if let self, event.window === self.controller.panel { self.touch("editor event \(event.type.rawValue)") }
            return event
        }
    }
    deinit { if let eventMonitor { NSEvent.removeMonitor(eventMonitor) } }
    func touch(_ reason: String = "command") {
        deadline.touch(Self.now)
        if controller.verificationDirectory != nil { diagnostic = "\(Self.now): \(reason)" }
    }
    func check(at time: Double = IdleController.now) {
        let c = controller
        let eligible = !c.isFocusing && !c.isAlarming && !c.isAnimating && !c.settingsVisible && !c.menuIsTracking
            && c.panel.isVisible && !isHanging && !c.tomato.isDragging && !c.tomato.wheels.contains(where: { $0.isDragging })
        if !eligible && c.verificationDirectory != nil {
            diagnostic = "\(time): focus=\(c.isFocusing), alarm=\(c.isAlarming), resize=\(c.isAnimating), preferences=\(c.settingsVisible), menu=\(c.menuIsTracking), visible=\(c.panel.isVisible), hanging=\(isHanging), drag=\(c.tomato.isDragging), wheel=\(c.tomato.wheels.contains(where: { $0.isDragging }))"
        }
        if deadline.due(time, eligible: eligible) { park(animate: true) }
    }
    func park(animate: Bool) {
        let c = controller
        guard !isHanging, !c.isFocusing, !c.isAlarming, !c.isAnimating, !c.settingsVisible else { return }
        c.tomato.wheels.forEach { $0.stop() }
        c.tomato.resetGesture()
        editor = DesktopCoordinates.toTopLeft(c.panel.frame)
        guard let screen = c.panel.screen ?? NSScreen.main else { return }
        area = DesktopCoordinates.toTopLeft(screen.visibleFrame)
        let display = DesktopCoordinates.toTopLeft(screen.frame)
        let size = HangingMotion.restSize
        let home = CGRect(x: area.maxX - 74 - size * TomatoAttachment.x,
                          y: max(display.minY + 32, area.minY + 12), width: size, height: size)
        let motion = HangingMotion(home: home, root: CGPoint(x: TomatoAttachment.at(home).x, y: display.minY - 4), screen: display)
        c.tomato.displayIfNeeded()
        let snapshot: NSImage? = c.tomato.bitmapImageRepForCachingDisplay(in: c.tomato.bounds).map { bitmap in
            c.tomato.cacheDisplay(in: c.tomato.bounds, to: bitmap)
            let image = NSImage(size: c.tomato.bounds.size); image.addRepresentation(bitmap); return image
        }
        c.feedback.stop()
        let hanging = HangingWindow(motion: motion, snapshot: snapshot,
                                    detach: { [weak self] in self?.detach() },
                                    complete: { [weak self] in self?.complete() },
                                    settings: { [weak c] in c?.showSettings() })
        // With no global mouse monitor an ignored transparent window could never
        // notice a pointer arriving from another app. Keep the editor usable.
        guard hanging.canTrackPointer else {
            hanging.closeForOwner(); c.panel.orderFrontRegardless(); touch(); return
        }
        window = hanging
        let moving = animate && !Artwork.reducedMotion
        if moving { motion.beginReturn(editor: editor, time: Self.now) }
        var bounds = CGRect(x: home.minX - 64, y: display.minY - 4, width: 220,
                            height: max(310, home.maxY - display.minY + 150))
        if moving { bounds = bounds.union(editor).union(motion.returnBounds).insetBy(dx: -18, dy: -18) }
        hanging.setBounds(bounds)
        hanging.orderFrontRegardless()
        c.panel.orderOut(nil)
        hanging.animate()
    }
    func detach() {
        guard let window, window.motion.phase != .detaching else { return }
        let motion = window.motion
        editor = CGRect(x: motion.stem.x - 220 * TomatoAttachment.x,
                        y: motion.stem.y - 220 * TomatoAttachment.y + 32, width: 220, height: 220)
        editor.origin.x = max(area.minX + 8, min(editor.minX, area.maxX - editor.width - 8))
        editor.origin.y = max(area.minY + 8, min(editor.minY, area.maxY - editor.height - 8))
        window.setBounds(DesktopCoordinates.toTopLeft(window.frame).union(editor).insetBy(dx: -18, dy: -18))
        motion.detach(editor: editor, time: Self.now)
        if Artwork.reducedMotion {
            motion.advance(time: Self.now + HangingMotion.detachDuration)
            complete()
        } else { window.animate() }
    }
    private func complete() {
        guard window != nil else { return }
        controller.panel.setFrame(DesktopCoordinates.toAppKit(editor), display: true)
        reveal()
        controller.ensureVisible()
        controller.panel.makeKey()
        controller.savePosition()
    }
    /// Explicit timer commands restore the original editor before changing phase.
    func reveal() {
        if window != nil { controller.panel.orderFrontRegardless(); disposeWindow() }
        touch()
    }
    func displayChanged() {
        guard isHanging else { return }
        reveal(); controller.ensureVisible(); park(animate: false)
    }
    func disposeWindow() {
        let old = window; window = nil; old?.closeForOwner()
    }
}
