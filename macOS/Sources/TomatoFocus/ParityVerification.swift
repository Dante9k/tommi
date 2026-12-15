import AppKit
import SwiftUI
import TomatoCore

/// Native window/state checks, enabled only with an isolated --verify-ui directory.
enum ParityVerification {
    static func run(controller c: AppController, directory: URL) {
        func require(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { fputs("Parity verification failed: \(message)\n", stderr); exit(1) }
        }
        func pump(_ seconds: Double) async {
            try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
        }
        @MainActor func capture(_ name: String, _ view: NSView) async {
            guard let captured = await VerificationCapture.capture(for: view) else { require(false, "Nonempty native rendering: \(name)"); return }
            do { try captured.png.write(to: directory.appendingPathComponent(name + ".png")) }
            catch { require(false, "Write capture") }
            print("Capture \(name): \(captured.method)")
        }
        c.state.wheelSound = false; c.state.completionSound = false; c.state.effectsSound = false; c.state.haptics = false
        Task { @MainActor in
            require(c.idle.isHanging && !c.panel.isVisible, "Fresh launch hangs the fruit")
            guard let initial = c.idle.window else { require(false, "Hanging window"); return }
            let home = initial.motion.fruit
            require(initial.hitFruit(CGPoint(x: home.midX, y: home.midY)), "Fruit receives input")
            require(!initial.hitFruit(CGPoint(x: initial.frame.minX, y: initial.motion.root.y)), "Empty branch area is not an input target")
            await capture("hanging-rest", initial.contentView!)
            c.setLanguage(.simplifiedChinese)
            require(c.idle.window === initial && initial.motion.fruit == home, "Language preserves hanging window and position")
            c.setLanguage(.english)
            initial.beginPull(at: CGPoint(x: home.midX, y: home.midY))
            initial.pull(to: CGPoint(x: home.midX, y: home.midY + 40))
            require(initial.motion.phase == .pulling, "Short pull stays attached")
            initial.releasePull(); await pump(0.85)
            require(initial.motion.phase == .hanging && abs(initial.motion.fruit.minY - home.minY) < 0.001, "Short pull rebounds to rest: phase=\(initial.motion.phase), fruit=\(initial.motion.fruit), home=\(home), frames=\(initial.hasFrameTimer), reduced=\(Artwork.reducedMotion)")
            require(!initial.hasFrameTimer, "Settled hanging fruit stops frame timer")
            initial.beginPull(at: CGPoint(x: home.midX, y: home.midY))
            initial.pull(to: CGPoint(x: home.midX, y: home.midY + 96))
            await pump(0.85)
            require(!c.idle.isHanging && c.panel.isVisible && c.panel.frame.width == 220, "Threshold pull hands off to editor")
            await capture("editor-after-pick", c.tomato)
            c.tomato.setDuration(0); c.start()
            require(!c.isFocusing && c.state.deadline == nil, "Zero duration does not start a timer")

            c.applyPreset(120); c.start(); await pump(0.6)
            let deadline = c.state.deadline, position = c.panel.frame
            c.setLanguage(.simplifiedChinese)
            require(c.isFocusing && c.state.deadline == deadline && c.panel.frame == position, "Language preserves running deadline and position")
            require(c.tomato.wheels[0].accessibilityLabel() == "小时", "Wheel accessibility language refreshes")
            c.hide(); c.setLanguage(.english)
            require(!c.panel.isVisible && c.state.deadline == deadline, "Language preserves hidden focus")
            c.idle.check(at: IdleController.now + 100)
            require(!c.idle.isHanging, "Running/hidden timer cannot idle")
            c.show(); c.cancel(); await pump(0.6)
            c.start()
            c.move(by: NSPoint(x: 100_000, y: 100_000))
            c.ensureVisible()
            let recoveredAnchor = NSPoint(x: c.panel.frame.maxX, y: c.panel.frame.maxY)
            await pump(0.6)
            require(abs(c.panel.frame.maxX - recoveredAnchor.x) < 0.1 && abs(c.panel.frame.maxY - recoveredAnchor.y) < 0.1,
                    "Display recovery updates an active resize anchor")
            c.cancel(); await pump(0.6)
            let wheel = c.tomato.wheels[0]
            let wheelPoint = wheel.convert(NSPoint(x: 24, y: 46), to: nil)
            let held = NSEvent.mouseEvent(with: .leftMouseDown, location: wheelPoint, modifierFlags: [],
                                          timestamp: IdleController.now, windowNumber: c.panel.windowNumber,
                                          context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            wheel.mouseDown(with: held)
            c.idle.check(at: IdleController.now + 100)
            require(wheel.isDragging && !c.idle.isHanging, "Holding a Tommi wheel excludes idle")
            wheel.mouseUp(with: held); c.idle.touch()
            require(!wheel.isDragging, "Releasing a wheel restores idle eligibility")

            c.showSettings(); await pump(0.2)
            c.idle.check(at: IdleController.now + 100)
            require(!c.idle.isHanging, "Preferences excludes idle")
            let preferences = NSApp.windows.first { $0.styleMask.contains(.titled) && $0.isVisible }
            require(preferences != nil, "Native preferences")
            @MainActor func settingsHost() -> NSHostingView<SettingsView>? {
                preferences?.contentView as? NSHostingView<SettingsView>
            }
            require(settingsHost() != nil, "Hosted language picker")
            settingsHost()?.rootView.languageSelection.wrappedValue = .simplifiedChinese; await pump(0.2)
            require(settingsHost()?.rootView.languageSelection.wrappedValue == .simplifiedChinese,
                    "Rebuilt picker preserves Chinese selection")
            await capture("preferences-chinese", preferences!.contentView!)
            settingsHost()?.rootView.languageSelection.wrappedValue = .english; await pump(0.2)
            require(settingsHost()?.rootView.languageSelection.wrappedValue == .english,
                    "Rebuilt picker preserves English selection")
            await capture("preferences-english", preferences!.contentView!)
            // Exercise the actual scroll container at a small-screen height.
            let regularHost = preferences!.contentView!
            let regularSize = regularHost.frame.size
            let compactHost = NSHostingView(rootView: SettingsView(controller: c, viewportHeight: 600))
            preferences!.contentView = compactHost
            preferences!.setContentSize(NSSize(width: 420, height: 600)); await pump(0.2)
            require(abs(compactHost.fittingSize.height - 600) < 1, "Preferences respects a 600-point viewport: \(compactHost.fittingSize)")
            @MainActor func findScroll(_ view: NSView) -> NSScrollView? {
                if let scroll = view as? NSScrollView { return scroll }
                return view.subviews.lazy.compactMap(findScroll).first
            }
            guard let scroll = findScroll(compactHost), let document = scroll.documentView else {
                require(false, "Native Preferences scrolling"); return
            }
            require(document.bounds.height > scroll.contentView.bounds.height, "Small-screen Preferences has scrollable content")
            let end = document.isFlipped ? document.bounds.maxY - scroll.contentView.bounds.height : document.bounds.minY
            scroll.contentView.scroll(to: NSPoint(x: 0, y: end))
            scroll.reflectScrolledClipView(scroll.contentView); await pump(0.1)
            require(abs(scroll.contentView.bounds.minY - end) < 1, "Preferences can reach its final controls")
            await capture("preferences-600-bottom", compactHost)
            preferences!.contentView = regularHost
            preferences!.setContentSize(regularSize)
            preferences?.close()
            c.preview(); await pump(0.6)
            let overlay = c.overlay
            c.setLanguage(.simplifiedChinese)
            require(c.isPreviewing && c.isAlarming && c.overlay === overlay, "Language preserves live reminder")
            c.idle.check(at: IdleController.now + 100)
            require(!c.idle.isHanging, "Reminder excludes idle")
            c.dismiss(); await pump(0.6)
            c.setLanguage(.english)

            c.idle.park(animate: true)
            guard let returning = c.idle.window else { require(false, "Return window"); return }
            if !Artwork.reducedMotion {
                await pump(0.15)
                require(returning.motion.phase == .returning, "Animated return starts")
                await capture("return-reach", returning.contentView!)
                await pump(max(0, returning.motion.reachDuration - 0.4))
                await capture("return-bite", returning.contentView!)
                let pose = returning.motion.fruit
                c.show()
                require(returning.motion.fruit == pose && returning.motion.phase == .detaching, "Menu pickup preserves interrupted return pose")
                await pump(0.85)
            } else { c.show(); await pump(0.1) }
            require(!c.idle.isHanging && c.panel.isVisible, "Interrupted return cleans up window")
            c.idle.touch()
            // Exercise the actual 60-second native timer path, not only the domain clock.
            let idleBegan = IdleController.now
            var idleTrace = ""
            for checkpoint in [10.0, 20, 30, 40, 50] {
                await pump(max(0, idleBegan + checkpoint - IdleController.now))
                idleTrace += "\(IdleController.now): \(c.idle.diagnostic)\n"
                try? idleTrace.write(to: directory.appendingPathComponent("idle-trace.txt"), atomically: true, encoding: .utf8)
            }
            require(!c.idle.isHanging, "Editor does not park before one minute")
            // The model tests the exact 60-second boundary. Allow native timer
            // coalescing and window/snapshot preparation without accumulating sleeps.
            await pump(max(0, idleBegan + 62 - IdleController.now))
            require(c.idle.isHanging, "Editor automatically parks after one idle minute: \(c.idle.diagnostic)")
            await pump(HangingMotion.maxReturnDuration + 0.3)
            require(c.idle.window?.motion.phase == .hanging, "Return settles")
            require(c.idle.window?.hasFrameTimer == false, "Settled return stops frame timer")
            await capture("return-settled", c.idle.window!.contentView!)
            c.idle.displayChanged()
            require(c.idle.isHanging && c.idle.window?.motion.phase == .hanging, "Display change preserves usable hanging state")
            let pointerPassed = await NativePointerVerification.run(controller: c, directory: directory)
            require(pointerPassed, "Native mouse delivery (see native-pointer-results.txt)")
            do {
                let persisted = try StateStore(url: directory.appendingPathComponent("state.json")).load()
                require(persisted.language == .english && persisted.duration == 120 && persisted.deadline == nil, "Language and timer settings persist")
                try "PASS: native startup hang; short-pull rebound; 96-point pickup; editor handoff; language preserves position/deadline/hidden state/reminder; localized accessibility; preferences/reminder/focus idle exclusions; interrupted return; actual 60-second timeout; settled return; display change; state persistence. Input driver: native view actions.\n".write(to: directory.appendingPathComponent("parity-results.txt"), atomically: true, encoding: .utf8)
            } catch { require(false, "Persistence/report") }
            print("macOS platform parity verification passed")
            NSApp.terminate(nil)
        }
    }
}
