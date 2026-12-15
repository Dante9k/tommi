import AppKit
import ApplicationServices
import TomatoCore

/// System-pointer checks against windows owned by this isolated verification app.
/// A protective panel receives all test clicks that pass through the hanging view.
enum NativePointerVerification {
    @MainActor static func run(controller c: AppController, directory: URL) async -> Bool {
        func report(_ text: String, success: Bool) -> Bool {
            do { try (text + "\n").write(to: directory.appendingPathComponent("native-pointer-results.txt"), atomically: true, encoding: .utf8) }
            catch { fputs("Native pointer report could not be written: \(error)\n", stderr); return false }
            print(text); return success
        }
        guard c.verificationDirectory != nil else { return report("FAIL: Native pointer checks require isolated verification state.", success: false) }
        guard CGPreflightPostEventAccess() else {
            return report("SKIP: macOS has not granted event-posting access to this verification executable. Native mouse delivery and click-through were not tested; no permission prompt or synthetic input was issued.", success: true)
        }
        guard NSEvent.pressedMouseButtons == 0 else {
            return report("SKIP: A mouse button is already pressed. Native pointer checks did not run.", success: true)
        }
        guard let hanging = c.idle.window, hanging.motion.phase == .hanging,
              let screen = hanging.screen ?? NSScreen.main else {
            return report("FAIL: Native pointer checks require a settled hanging fruit.", success: false)
        }
        let originalPointer = DesktopCoordinates.toTopLeft(NSEvent.mouseLocation)
        let home = hanging.motion.fruit
        let fruit = CGPoint(x: home.midX, y: home.midY)
        let blank = CGPoint(x: home.minX - 40, y: home.midY)
        let area = DesktopCoordinates.toTopLeft(screen.visibleFrame)
        let coverage = CGRect(x: home.minX - 85, y: home.minY - 10, width: 230, height: 260).intersection(area)
        guard coverage.contains(blank), coverage.contains(CGPoint(x: fruit.x, y: fruit.y + 110)),
              let source = CGEventSource(stateID: .hidSystemState) else {
            return report("SKIP: The current display cannot safely contain the owned pointer-test surface.", success: true)
        }
        let target = NSPanel(contentRect: DesktopCoordinates.toAppKit(coverage), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        target.title = "Tommi isolated pointer verification"
        target.level = NSWindow.Level(rawValue: hanging.level.rawValue - 1)
        target.isReleasedWhenClosed = false; target.hidesOnDeactivate = false
        target.hasShadow = false; target.backgroundColor = NSColor(calibratedWhite: 0.15, alpha: 1)
        target.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        target.acceptsMouseMovedEvents = true
        let catcher = PointerCatchView(frame: CGRect(origin: .zero, size: coverage.size))
        target.contentView = catcher; target.orderFrontRegardless()
        var buttonDown = false
        var lastPoint = blank
        defer {
            if buttonDown {
                CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: lastPoint, mouseButton: .left)?.post(tap: .cghidEventTap)
            }
            target.orderOut(nil); target.close()
            CGWarpMouseCursorPosition(originalPointer)
            CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: originalPointer, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
        func wait(_ seconds: Double) async {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        func post(_ type: CGEventType, at point: CGPoint) -> Bool {
            // Every press and drag remains over the protective panel. Restoring
            // the pointer in defer does not click any other application.
            guard coverage.contains(point), let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { return false }
            if type == .leftMouseDown {
                let number = NSWindow.windowNumber(at: DesktopCoordinates.toAppKit(point), belowWindowWithWindowNumber: 0)
                guard number == target.windowNumber || number == hanging.windowNumber || number == c.panel.windowNumber else { return false }
                buttonDown = true
            }
            lastPoint = point
            event.post(tap: .cghidEventTap)
            if type == .leftMouseUp { buttonDown = false }
            return true
        }
        await wait(0.15)
        guard post(.mouseMoved, at: blank) else { return report("FAIL: Could not move to owned blank target.", success: false) }
        await wait(0.15)
        guard hanging.ignoresMouseEvents else { return report("FAIL: Transparent blank area still intercepts native pointer events.", success: false) }
        guard post(.leftMouseDown, at: blank) else { return report("SKIP: Another window overlaps the owned blank click target; no click was sent.", success: true) }
        await wait(0.05)
        guard post(.leftMouseUp, at: blank) else { return report("FAIL: Could not release blank click.", success: false) }
        await wait(0.15)
        guard catcher.clicks == 1, hanging.motion.phase == .hanging else { return report("FAIL: Native blank click did not reach the owned underlying panel.", success: false) }

        guard post(.mouseMoved, at: fruit) else { return report("FAIL: Could not move to fruit.", success: false) }
        await wait(0.15)
        guard !hanging.ignoresMouseEvents else { return report("FAIL: Hanging fruit remains click-through under the real cursor.", success: false) }
        guard post(.leftMouseDown, at: fruit) else { return report("SKIP: Another window overlaps the owned fruit target; no fruit click was sent.", success: true) }
        await wait(0.08)
        guard hanging.grabbed else { return report("FAIL: Native fruit press did not begin a pull.", success: false) }
        for i in 1...8 {
            guard post(.leftMouseDragged, at: CGPoint(x: fruit.x, y: fruit.y + Double(i) * 5)) else { return report("FAIL: Native short pull left the owned surface.", success: false) }
            await wait(0.025)
        }
        guard hanging.motion.phase == .pulling, hanging.motion.fruit.minY > home.minY else { return report("FAIL: Native short drag did not move the attached fruit.", success: false) }
        guard post(.leftMouseUp, at: CGPoint(x: fruit.x, y: fruit.y + 40)) else { return report("FAIL: Could not release native short pull.", success: false) }
        await wait(0.85)
        guard hanging.motion.phase == .hanging, !hanging.hasFrameTimer,
              abs(hanging.motion.fruit.minX - home.minX) < 0.001, abs(hanging.motion.fruit.minY - home.minY) < 0.001 else {
            return report("FAIL: Native short pull did not settle and stop requesting frames.", success: false)
        }
        guard post(.mouseMoved, at: fruit) else { return report("FAIL: Could not return pointer to fruit.", success: false) }
        await wait(0.15)
        guard post(.leftMouseDown, at: fruit) else { return report("SKIP: Another window overlaps the owned pickup target; no pickup press was sent.", success: true) }
        await wait(0.08)
        guard hanging.grabbed else { return report("FAIL: Native pickup press did not reach the hanging fruit.", success: false) }
        for i in 1...11 {
            guard post(.leftMouseDragged, at: CGPoint(x: fruit.x, y: fruit.y + Double(i) * 10)) else { return report("FAIL: Native pickup left the owned surface.", success: false) }
            await wait(0.025)
        }
        guard post(.leftMouseUp, at: CGPoint(x: fruit.x, y: fruit.y + 110)) else { return report("FAIL: Could not release native pickup.", success: false) }
        await wait(0.85)
        guard !c.idle.isHanging, c.panel.isVisible, abs(c.panel.frame.width - 220) < 0.001, catcher.clicks == 1 else {
            return report("FAIL: Native threshold pickup did not hand off to the editor without leaking a press to the underlying panel.", success: false)
        }
        return report("PASS: CGEvent mouse input delivered a blank-area click to an owned underlying panel, acquired the hanging fruit, rebounded a short pull, stopped idle frames and picked into the editor after crossing 96 points. Pointer restored. This checks native delivery between owned windows; other applications, hardware input and all display configurations remain separate acceptance tests.", success: true)
    }
}

private final class PointerCatchView: NSView {
    private(set) var clicks = 0
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { clicks += 1 }
}
