import AppKit
import CoreServices
import TomatoCore

/// UI checks exercise the preference without changing the build machine's login items.
final class VerificationLoginItemService: LoginItemService {
    var status: LoginItemStatus = .notRegistered
    func register() throws { status = .enabled }
    func unregister() throws { status = .notRegistered }
}

/// Runs only with --verify-ui and an explicit isolated directory; never touches user settings.
enum UIVerification {
    static func run(controller c: AppController, directory: URL) {
        func require(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { fputs("UI verification failed: \(message)\n", stderr); exit(1) }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + (CommandLine.arguments.contains("--verify-parity") ? 110 : 30)) {
            fputs("UI verification timed out\n", stderr); exit(1)
        }
        if CommandLine.arguments.contains("--verify-parity") {
            ParityVerification.run(controller: c, directory: directory)
            return
        }
        // Existing lifecycle checks exercise the editor; parity checks above also
        // verify the real startup hanging state before revealing it.
        c.idle.reveal()
        if CommandLine.arguments.contains("--verify-stability") {
            StabilityVerification.run(controller: c, directory: directory)
            return
        }
        if CommandLine.arguments.contains("--verify-login-service") {
            require(ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true", "System login-item verification is restricted to disposable CI Macs")
            // Normal Finder launches register the bundle with Launch Services. CI starts the
            // executable directly, so reproduce that public registration step before the API test.
            require(LSRegisterURL(Bundle.main.bundleURL as CFURL, true) == noErr, "Launch Services bundle registration")
            let service = MacLoginItemService()
            require(service.status == .notRegistered || service.status == .notFound, "Do not modify a pre-existing login item: \(service.status)")
            do {
                try service.register()
                defer { try? service.unregister() }
                require(service.status == .enabled || service.status == .requiresApproval, "OS login registration status")
                let registered = service.status
                try service.unregister()
                require(service.status == .notRegistered, "OS login removal status")
                try "PASS: native registration (\(registered)) and removal; real user login not exercised\n".write(to: directory.appendingPathComponent("login-service-results.txt"), atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            } catch {
                try? service.unregister()
                require(false, "Native login API: \((error as NSError).domain) / \((error as NSError).code)")
            }
            return
        }
        if c.state.deadline != nil {
            let overdue = c.state.remaining() == 0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                if overdue {
                    require(c.isAlarming && c.panel.frame.width == WidgetLayout.reminderSize, "Overdue deadline must restore reminder")
                    c.dismiss(); require(c.state.deadline == nil, "Restored reminder dismissal")
                } else {
                    require(c.isFocusing && c.panel.frame.width == WidgetLayout.focusSize && c.state.remaining() <= 30, "Resume original deadline")
                    require(c.tomato.wheels.allSatisfy(\.isHidden), "Restored focus is read-only")
                }
                require(abs(c.panel.frame.maxX - 350) < 0.1 && abs(c.panel.frame.maxY - 450) < 0.1, "Legacy position keeps the same upper-right anchor")
                do {
                    try "PASS: \(overdue ? "overdue reminder restoration" : "active deadline restoration")\n".write(to: directory.appendingPathComponent("restore-results.txt"), atomically: true, encoding: .utf8)
                } catch { require(false, "Restoration report") }
                NSApp.terminate(nil)
            }
            return
        }
        func capture(_ name: String, view: NSView? = nil) {
            let view = view ?? c.tomato!
            view.displayIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { require(false, "No bitmap"); return }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            if name == "macos-focus" {
                let alpha = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.alphaComponent ?? 1
                require(alpha > 0.25 && alpha < 0.4, "Actual fruit pixels must remain translucent across redraws")
            }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                guard let data = bitmap.representation(using: .png, properties: [:]) else { require(false, "No PNG"); return }
                require(data.count > 3000, "Render is unexpectedly empty")
                try data.write(to: directory.appendingPathComponent(name + ".png"))
            } catch { require(false, "Could not save preview") }
        }
        require(c.feedback.ready, "Audio resources did not preload")
        require(c.panel.frame.width == 220 && c.panel.frame.height == 220, "Compact editing size")
        for wheel in c.tomato.wheels {
            let physical = wheel.convert(wheel.bounds, to: nil)
            require(physical.width >= 40 && physical.width < 45, "Wheel target must scale with the 220-point artwork")
            let local = wheel.convert(NSPoint(x: physical.midX, y: physical.midY), from: nil)
            require(abs(local.x - wheel.bounds.midX) < 0.1 && abs(local.y - wheel.bounds.midY) < 0.1, "Scaled wheel hit coordinates")
        }
        require(c.loginItem.isEnabled && c.state.launchAtLogin, "Login preference defaults on")
        c.setLaunchAtLogin(false)
        require(!c.loginItem.isEnabled && !c.state.launchAtLogin, "Login preference can be disabled")
        c.setLaunchAtLogin(true)
        require(c.loginItem.isEnabled && c.state.launchAtLogin, "Login preference can be re-enabled")
        c.state.wheelSound = false; c.state.completionSound = false; c.state.effectsSound = false; c.state.haptics = false
        c.applyPreset(60); require(c.tomato.duration == 60, "Preset")
        _ = c.tomato.wheels[2].accessibilityPerformIncrement()
        require(c.tomato.duration == 61 && c.state.duration == 61, "Wheel event")
        c.applyPreset(2); capture("macos-edit")
        let anchor = NSPoint(x: c.panel.frame.maxX, y: c.panel.frame.maxY)
        var dragAnchor = NSPoint.zero, pointer = NSPoint.zero
        var dragSamples = 0
        var maximumDragDrift = 0.0
        func checkDragPosition() {
            let error = max(abs(c.panel.frame.maxX - dragAnchor.x), abs(c.panel.frame.maxY - dragAnchor.y))
            maximumDragDrift = max(maximumDragDrift, error)
            require(error < 0.1, "Dismissal animation must follow drag; anchor drift: \(error)")
        }
        c.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            require(c.isFocusing && c.panel.frame.width == WidgetLayout.focusSize, "Focus size/state")
            require(c.tomato.wheels.allSatisfy(\.isHidden), "Editor must be hidden")
            require(abs(c.panel.frame.maxX - anchor.x) < 0.1 && abs(c.panel.frame.maxY - anchor.y) < 0.1, "Upper-right anchor")
            require(c.tomato.fruitOpacity <= 0.33 || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency, "Focus opacity")
            // Hosted Macs may enable Reduce Transparency. Exercise the normal 32% renderer too,
            // without changing that machine's accessibility preferences.
            c.tomato.fruitOpacity = 0.32; c.tomato.needsDisplay = true
            capture("macos-focus")
            c.hide(); require(!c.panel.isVisible && c.isFocusing, "Hidden timer continues")
            c.show(); require(c.panel.isVisible, "Restore from menu")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            require(c.isAlarming && c.panel.frame.width == WidgetLayout.reminderSize, "Deadline reminder")
            require(abs(c.panel.frame.maxX - anchor.x) < 0.1, "Reminder must not jump to screen corner")
            capture("macos-reminder")
            let stoppedOverlay = c.overlay
            require(stoppedOverlay != nil, "Reminder overlay exists before drag")
            dragAnchor = NSPoint(x: c.panel.frame.maxX, y: c.panel.frame.maxY)
            pointer = NSPoint(x: c.panel.frame.midX, y: c.panel.frame.midY)
            c.tomato.beginDragging(at: pointer)
            for step in 0..<25 {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 0.015) {
                    let dx = [-12.0, -9, 7, 11, -6, 10, -8][step % 7]
                    let dy = [-4.0, 6, 3, -5][step % 4]
                    pointer.x += dx; pointer.y += dy
                    dragAnchor.x += dx; dragAnchor.y += dy
                    c.tomato.drag(to: pointer, time: ProcessInfo.processInfo.systemUptime)
                    checkDragPosition()
                    require(!c.isAlarming && c.state.deadline == nil && c.overlay == nil, "Drag dismisses reminder once")
                    require(stoppedOverlay?.panel.isVisible == false && stoppedOverlay?.view.flights.isEmpty == true, "Dismissal removes projectile window and particles")
                    // Sample between pointer updates, when an appearance timer can run.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.007) {
                        checkDragPosition(); dragSamples += 1
                    }
                }
            }
            // Rendering the reminder capture may be slow on a busy builder.
            // Measure from the actual input sequence, not from process startup.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: finishDrag)
        }
        func finishDrag() {
            checkDragPosition()
            require(dragSamples == 25 && !c.isAnimating && c.panel.frame.width == 220, "Continuous drag survives complete reminder-to-editor resize: samples=\(dragSamples), animating=\(c.isAnimating), width=\(c.panel.frame.width)")
            c.tomato.resetGesture(); c.savePosition()
            require(abs((c.state.x ?? 0) + WidgetLayout.savedCoordinateSize - dragAnchor.x) < 0.1 && abs((c.state.y ?? 0) + WidgetLayout.savedCoordinateSize - dragAnchor.y) < 0.1, "Dragged position persists after animation")
            require(c.tomato.wantsLayer && !c.tomato.isOpaque, "Transparent widget uses a retained backing layer")
            capture("macos-after-drag")
            c.applyPreset(90)
            c.showSettings()
            Task { @MainActor in
                if let settings = NSApp.windows.first(where: { $0 !== c.panel && $0.styleMask.contains(.titled) }), let view = settings.contentView {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                    guard let image = await VerificationCapture.capture(for: view) else { require(false, "Nonempty Preferences capture"); return }
                    do { try image.png.write(to: directory.appendingPathComponent("macos-settings.png")) }
                    catch { require(false, "Preferences capture write") }
                    print("Preferences capture: \(image.method)")
                    settings.orderOut(nil)
                } else { require(false, "Preferences window") }
                c.start(); c.cancel()
                try? await Task.sleep(nanoseconds: 700_000_000)
                finishCancellation()
            }
        }

        @MainActor func finishCancellation() {
            require(!c.isFocusing && c.panel.frame.width == 220 && c.tomato.duration == 90, "Cancel restores compact editor")
            do {
                let persisted = try StateStore(url: directory.appendingPathComponent("state.json")).load()
                require(persisted.deadline == nil && persisted.duration == 90, "Persisted state")
                require(persisted.launchAtLogin && persisted.loginItemInitialized, "Persisted login preference")
                try "PASS: preset, wheel event, audio preload, focus/opacity/anchor, hide/restore, expiry, continuous drag dismissal, overlay cleanup, cancellation, persistence; drag samples: \(dragSamples), maximum anchor drift: \(maximumDragDrift) points\n".write(to: directory.appendingPathComponent("ui-results.txt"), atomically: true, encoding: .utf8)
            } catch { require(false, "State verification") }
            print("macOS UI verification passed")
            NSApp.terminate(nil)
        }
    }
}
