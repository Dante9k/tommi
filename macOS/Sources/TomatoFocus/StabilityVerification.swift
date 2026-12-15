import AppKit
import SwiftUI

/// Regression checks use the same isolated state and fake login service as --verify-ui.
enum StabilityVerification {
    static func run(controller c: AppController, directory: URL) {
        func require(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() {
                try? "FAIL: \(message)\n".write(to: directory.appendingPathComponent("stability-results.txt"), atomically: true, encoding: .utf8)
                fputs("Stability verification failed: \(message)\n", stderr); exit(1)
            }
        }
        func pump(_ seconds: Double, mode: RunLoop.Mode = .default) async {
            if mode == .default {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return
            }
            pumpTracking(seconds, mode: mode)
        }
        func pumpTracking(_ seconds: Double, mode: RunLoop.Mode) {
            let until = Date().addingTimeInterval(seconds)
            let keepAlive = Timer(timeInterval: 0.01, repeats: true) { _ in }
            RunLoop.main.add(keepAlive, forMode: mode)
            defer { keepAlive.invalidate() }
            while Date() < until { RunLoop.main.run(mode: mode, before: until) }
        }
        // SwiftUI's accessibility bridge implements the selectors without adopting
        // NSAccessibilityProtocol on every node. Query capabilities, not conformance.
        func attribute(_ element: NSObject, _ key: String) -> Any? {
            element.responds(to: NSSelectorFromString(key)) ? element.value(forKey: key) : nil
        }
        func findPreview(_ element: Any, visited: inout Set<ObjectIdentifier>) -> NSObject? {
            guard let accessible = element as? NSObject else { return nil }
            guard visited.insert(ObjectIdentifier(accessible)).inserted else { return nil }
            if attribute(accessible, "accessibilityIdentifier") as? String == "reminder-preview" { return accessible }
            for child in attribute(accessible, "accessibilityChildren") as? [Any] ?? [] {
                if let found = findPreview(child, visited: &visited) { return found }
            }
            // Older AppKit/SwiftUI versions do not expose a hosting view through
            // the window's accessibility children until an external AX client connects.
            if let window = accessible as? NSWindow, let view = window.contentView,
               let found = findPreview(view, visited: &visited) { return found }
            if let view = accessible as? NSView {
                for child in view.subviews {
                    if let found = findPreview(child, visited: &visited) { return found }
                }
            }
            return nil
        }
        func button() -> NSObject? {
            var visited = Set<ObjectIdentifier>()
            for window in NSApp.windows where window.styleMask.contains(.titled) {
                window.contentView?.layoutSubtreeIfNeeded()
                if let found = findPreview(window, visited: &visited) { return found }
            }
            return nil
        }
        func host() -> NSHostingView<SettingsView>? {
            NSApp.windows.compactMap { $0.contentView as? NSHostingView<SettingsView> }.first
        }
        var useAccessibility = false
        var captured = Set<Bool>()
        func press() -> Bool {
            // SwiftUI only creates its AX tree when an accessibility client is present.
            // On unattended builders invoke the actual hosted view's Button action.
            if !useAccessibility {
                guard let view = host() else { return false }
                view.rootView.togglePreview(); return true
            }
            guard let element = button() else { return false }
            return (element as AnyObject).accessibilityPerformPress?() ?? false
        }
        @MainActor func checkButton(_ previewing: Bool) async {
            let title = previewing ? localized("Stop preview", "停止预览") : localized("Try the reminder", "看看休息提醒")
            guard let view = host() else { require(false, "Hosted Preferences view"); return }
            require(view.rootView.previewTitle == title, "Rebuilt Preferences binds the current preview title")
            if useAccessibility {
                let preview = button()
                let actual = preview.flatMap { attribute($0, "accessibilityLabel") as? String ?? attribute($0, "accessibilityTitle") as? String }
                require(actual == title, "Preview button must show \(title); actual: \(actual ?? "missing button/title")")
            }
            if captured.insert(previewing).inserted {
                guard let captured = await VerificationCapture.capture(for: view) else { require(false, "Nonempty Preferences capture"); return }
                print("Preferences capture: \(captured.method)")
                do { try captured.png.write(to: directory.appendingPathComponent(previewing ? "preview-active.png" : "preview-ready.png")) }
                catch { require(false, "Preferences capture") }
            }
        }
        c.state.wheelSound = false; c.state.completionSound = false
        c.state.effectsSound = false; c.state.haptics = false
        Task { @MainActor in
            c.applyPreset(1); c.start()
            await pump(0.6)
            require(c.isFocusing, "Short focus starts")
            // NSMenu uses this mode while tracking; the check must pass before returning
            // to the default mode, otherwise the old scheduledTimer bug is hidden.
            await pump(0.8, mode: .eventTracking)
            require(c.isAlarming && c.state.remaining() == 0, "Deadline fires during menu tracking")
            require(!c.isPreviewing, "A real alarm is not a preview")
            c.dismiss(); await pump(0.6)
            c.showSettings(); await pump(0.2)
            useAccessibility = button() != nil
            await checkButton(false)
            require(press(), "Start preview through Preferences")
            await pump(0.2)
            require(c.isPreviewing && c.isAlarming, "Preview starts")
            await checkButton(true)
            c.showSettings(); await pump(0.2); await checkButton(true)
            require(press(), "Stop preview through rebuilt Preferences")
            await pump(0.2)
            require(!c.isPreviewing && !c.isAlarming && c.overlay == nil, "Stop preview removes reminder")
            await checkButton(false)
            require(press(), "Preview restarts")
            await pump(0.2); await checkButton(true)
            await pump(8.1, mode: .eventTracking)
            require(!c.isPreviewing && !c.isAlarming && c.overlay == nil, "Preview expires during menu tracking")
            await pump(0.2); await checkButton(false)
            c.preview(); c.applyPreset(90); await pump(0.6)
            require(!c.isPreviewing && c.state.duration == 90, "Preset dismisses preview")
            c.start(); await pump(0.6); c.preview()
            require(c.isFocusing && !c.isPreviewing, "Preview cannot replace a running timer")
            c.cancel()
            let result = "PASS: expiry during menu tracking; hosted Preferences preview start/stop/reopen/restart and rendered captures; preview auto-stop during menu tracking; preset dismissal; focus excludes preview. Button driver: \(useAccessibility ? "accessibility press and label" : "hosted Button action/title; no external AX client").\n"
            do { try result.write(to: directory.appendingPathComponent("stability-results.txt"), atomically: true, encoding: .utf8) }
            catch { require(false, "Stability report") }
            print(result)
            NSApp.terminate(nil)
        }
    }
}
