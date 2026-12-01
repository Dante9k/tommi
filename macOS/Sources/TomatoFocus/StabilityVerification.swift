import AppKit

/// Regression checks use the same isolated state and fake login service as --verify-ui.
enum StabilityVerification {
    static func run(controller c: AppController, directory: URL) {
        func require(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() {
                try? "FAIL: \(message)\n".write(to: directory.appendingPathComponent("stability-results.txt"), atomically: true, encoding: .utf8)
                fputs("Stability verification failed: \(message)\n", stderr); exit(1)
            }
        }
        func pump(_ seconds: Double, mode: RunLoop.Mode = .default) {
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
        func findPreview(_ element: Any, visited: inout Set<ObjectIdentifier>, descriptions: inout [String]) -> NSObject? {
            guard let accessible = element as? NSObject else { return nil }
            guard visited.insert(ObjectIdentifier(accessible)).inserted else { return nil }
            descriptions.append("\(type(of: accessible)): id=\(String(describing: attribute(accessible, "accessibilityIdentifier"))), title=\(String(describing: attribute(accessible, "accessibilityTitle"))), label=\(String(describing: attribute(accessible, "accessibilityLabel")))")
            if attribute(accessible, "accessibilityIdentifier") as? String == "reminder-preview" { return accessible }
            for child in attribute(accessible, "accessibilityChildren") as? [Any] ?? [] {
                if let found = findPreview(child, visited: &visited, descriptions: &descriptions) { return found }
            }
            // Older AppKit/SwiftUI versions do not expose a hosting view through
            // the window's accessibility children until an external AX client connects.
            if let window = accessible as? NSWindow, let view = window.contentView,
               let found = findPreview(view, visited: &visited, descriptions: &descriptions) { return found }
            if let view = accessible as? NSView {
                for child in view.subviews {
                    if let found = findPreview(child, visited: &visited, descriptions: &descriptions) { return found }
                }
            }
            return nil
        }
        func button() -> NSObject? {
            var visited = Set<ObjectIdentifier>(), descriptions: [String] = []
            for window in NSApp.windows where window.styleMask.contains(.titled) {
                window.contentView?.layoutSubtreeIfNeeded()
                if let found = findPreview(window, visited: &visited, descriptions: &descriptions) { return found }
            }
            fputs("Preferences accessibility tree:\n\(descriptions.joined(separator: "\n"))\n", stderr)
            return nil
        }
        func press() -> Bool {
            guard let element = button() else { return false }
            return (element as AnyObject).accessibilityPerformPress?() ?? false
        }
        func checkButton(_ previewing: Bool) {
            let title = previewing ? localized("Stop preview", "停止预览") : localized("Try the reminder", "看看休息提醒")
            let preview = button()
            let actual = preview.flatMap { attribute($0, "accessibilityLabel") as? String ?? attribute($0, "accessibilityTitle") as? String }
            require(actual == title, "Preview button must show \(title); actual: \(actual ?? "missing button/title")")
        }
        c.state.wheelSound = false; c.state.completionSound = false
        c.state.effectsSound = false; c.state.haptics = false
        DispatchQueue.main.async {
            c.applyPreset(1); c.start()
            pump(0.6)
            require(c.isFocusing, "Short focus starts")
            // NSMenu uses this mode while tracking; the check must pass before returning
            // to the default mode, otherwise the old scheduledTimer bug is hidden.
            pump(0.8, mode: .eventTracking)
            require(c.isAlarming && c.state.remaining() == 0, "Deadline fires during menu tracking")
            require(!c.isPreviewing, "A real alarm is not a preview")
            c.dismiss(); pump(0.6)
            c.showSettings(); pump(0.2); checkButton(false)
            require(press(), "Start preview through Preferences")
            pump(0.2)
            require(c.isPreviewing && c.isAlarming, "Preview starts")
            checkButton(true)
            c.showSettings(); pump(0.2); checkButton(true)
            require(press(), "Stop preview through rebuilt Preferences")
            pump(0.2)
            require(!c.isPreviewing && !c.isAlarming && c.overlay == nil, "Stop preview removes reminder")
            checkButton(false)
            require(press(), "Preview restarts")
            pump(0.2); checkButton(true)
            pump(8.1, mode: .eventTracking)
            require(!c.isPreviewing && !c.isAlarming && c.overlay == nil, "Preview expires during menu tracking")
            pump(0.2); checkButton(false)
            c.preview(); c.applyPreset(90); pump(0.6)
            require(!c.isPreviewing && c.state.duration == 90, "Preset dismisses preview")
            c.start(); pump(0.6); c.preview()
            require(c.isFocusing && !c.isPreviewing, "Preview cannot replace a running timer")
            c.cancel()
            try? "PASS: expiry during menu tracking; real Preferences preview start/stop/reopen/restart; preview auto-stop during menu tracking; preset dismissal; focus excludes preview\n".write(to: directory.appendingPathComponent("stability-results.txt"), atomically: true, encoding: .utf8)
            NSApp.terminate(nil)
        }
    }
}
