import AppKit
import SwiftUI
import TomatoCore

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    var state = TimerState()
    let feedback = Feedback()
    private(set) var loginItem: LoginItemController!
    private(set) var panel: TomatoPanel!
    private(set) var tomato: TomatoView!
    private(set) var idle: IdleController!
    private(set) var menuIsTracking = false
    var settingsVisible: Bool { settings?.isVisible == true }
    private var status: NSStatusItem!
    private var store: StateStore!
    private var tickTimer: Timer?, appearanceTimer: Timer?, saveTimer: Timer?, previewTimer: Timer?
    private(set) var overlay: ThrowOverlay?
    private var appearanceAnchor = NSPoint.zero
    private var settings: NSWindow?
    private var hasReportedSaveError = false
    private(set) var isAnimating = false
    private(set) var isAlarming = false
    var isPreviewing: Bool { previewTimer != nil }
    var isFocusing: Bool { state.deadline != nil && !isAlarming }
    var verificationDirectory: URL?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let directory = verificationDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TomatoFocus", isDirectory: true)
        store = StateStore(url: directory.appendingPathComponent("state.json"))
        do { state = try store.load() }
        catch {
            // Preserve an unreadable file before allowing a fresh state to replace it.
            do { try FileManager.default.copyItem(at: store.url, to: directory.appendingPathComponent("state-unreadable-\(UUID().uuidString).json")) }
            catch { showError(localized("Saved settings could not be read or backed up. The app will close to preserve them.", "无法读取或备份设置。程序将退出以保留原文件。")); NSApp.terminate(nil); return }
            showError(localized("Saved settings were unreadable. A backup has been kept beside the settings file.", "设置文件无法读取，已在原目录保留备份。"))
        }
        AppLocalization.language = state.language
        loginItem = LoginItemController(service: verificationDirectory == nil ? MacLoginItemService() : VerificationLoginItemService())
        loginItem.initialize(state: &state)
        save()
        let editingSize = WidgetLayout.editingSize
        panel = TomatoPanel(contentRect: NSRect(x: 0, y: 0, width: editingSize, height: editingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "朱果 · Tommi"; panel.backgroundColor = .clear; panel.isOpaque = false
        panel.hasShadow = false; panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false; panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.delegate = self
        tomato = TomatoView(frame: NSRect(x: 0, y: 0, width: editingSize, height: editingSize)); tomato.controller = self
        tomato.autoresizingMask = [.width, .height]; panel.contentView = tomato
        tomato.setDuration(state.duration)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let savedSize = Double(WidgetLayout.savedCoordinateSize), size = Double(editingSize)
        panel.setFrameOrigin(NSPoint(x: state.x.map { $0 + savedSize - size } ?? Double(screen.maxX) - size - 30,
                                    y: state.y.map { $0 + savedSize - size } ?? Double(screen.maxY) - size - 30))
        ensureVisible()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = Artwork.tomato.copy() as? NSImage; status.button?.image?.size = NSSize(width: 23, height: 23)
        status.button?.toolTip = "朱果 · Tommi"
        let menu = NSMenu(); menu.delegate = self; status.menu = menu; rebuildMenu(menu)
        if state.deadline != nil {
            tomato.remaining = state.remaining()
            if tomato.remaining > 0 { tomato.setMode(focus: true, alarm: false); animate(focus: true, immediate: true) }
            else { alarm() }
        }
        panel.orderFrontRegardless()
        idle = IdleController(controller: self)
        if state.deadline == nil { idle.park(animate: false) }
        tickTimer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.tick() }
        // Menu tracking and modal loops must not suspend deadline checks.
        RunLoop.main.add(tickTimer!, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(accessibilityChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if let directory = verificationDirectory { UIVerification.run(controller: self, directory: directory) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { show(); return true }
    func applicationDidBecomeActive(_ notification: Notification) { loginItem?.refresh() }
    func applicationWillTerminate(_ notification: Notification) {
        saveTimer?.invalidate(); tickTimer?.invalidate(); appearanceTimer?.invalidate(); previewTimer?.invalidate()
        overlay?.stop(); feedback.stop(); savePosition()
        idle?.disposeWindow()
    }
    @objc private func woke() { tick() }
    @objc private func accessibilityChanged() {
        if idle?.isHanging == true { idle.displayChanged(); return }
        animate(focus: isFocusing, immediate: true)
        tomato.wheels.forEach { $0.stop() }
    }
    @objc private func screensChanged() { ensureVisible(); idle?.displayChanged(); if settingsVisible { refreshSettings() }; if isAlarming { overlay?.stop(); makeOverlay() } }
    private func tick() {
        if isFocusing {
            let remaining = state.remaining()
            if remaining != tomato.remaining {
                tomato.remaining = remaining; tomato.needsDisplay = true
                tomato.setAccessibilityValue(localized("Remaining: ", "剩余：") + timeText(remaining))
            }
            if remaining == 0 { alarm() }
        }
        status?.button?.toolTip = isFocusing ? localized("Remaining: ", "剩余：") + timeText(state.remaining()) : "朱果 · Tommi"
        idle?.check()
    }
    func edited() {
        idle?.touch()
        guard !isFocusing && !isAlarming else { return }
        state.duration = max(1, tomato.duration)
        saveTimer?.invalidate(); saveTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: false) { [weak self] _ in self?.save() }
    }
    @objc func start() {
        guard !isFocusing && !isAlarming && !isAnimating else { return }
        idle?.reveal()
        guard tomato.duration > 0 else { tomato.showDurationHint(); return }
        tomato.wheels.forEach { $0.stop() }; state.duration = max(1, tomato.duration)
        state.start(); tomato.remaining = state.duration; savePosition()
        tomato.setMode(focus: true, alarm: false); feedback.stop(); animate(focus: true); refreshSettings()
    }
    @objc func cancel() {
        guard isFocusing else { return }
        state.cancel(); feedback.stop(); tomato.setDuration(state.duration)
        tomato.setMode(focus: false, alarm: false); animate(focus: false); save(); refreshSettings(); idle?.touch()
    }
    func alarm() {
        guard !isAlarming else { return }
        idle?.reveal()
        isAlarming = true; tomato.setMode(focus: false, alarm: true)
        animate(focus: false); panel.orderFrontRegardless(); makeOverlay()
        if state.completionSound { feedback.complete() }
        refreshSettings()
    }
    private func makeOverlay() {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        overlay = ThrowOverlay(screen: screen, feedback: feedback, origin: { [weak self] in
            guard let self else { return .zero }
            // The stem follows the widget throughout its expansion animation.
            return NSPoint(x: self.panel.frame.minX + self.panel.frame.width * TomatoAttachment.x, y: self.panel.frame.maxY - self.panel.frame.height * TomatoAttachment.y)
        }, sound: { [weak self] in self?.state.effectsSound ?? false })
    }
    @objc func dismiss() {
        guard isAlarming else { return }
        previewTimer?.invalidate(); previewTimer = nil; overlay?.stop(); overlay = nil; feedback.stop()
        isAlarming = false; state.cancel(); tomato.setDuration(state.duration)
        tomato.setMode(focus: false, alarm: false); animate(focus: false); save(); refreshSettings()
        idle?.touch()
    }
    func preview() {
        guard !isFocusing else { return }
        dismiss()
        // Set the authoritative preview state before alarm() refreshes Preferences.
        previewTimer = Timer(timeInterval: 8, repeats: false) { [weak self] _ in self?.dismiss() }
        RunLoop.main.add(previewTimer!, forMode: .common)
        alarm()
    }
    func applyPreset(_ seconds: Int) {
        guard !isFocusing else { return }; idle?.reveal(); dismiss(); state.duration = seconds; tomato.setDuration(seconds); save(); show()
    }
    @objc func show() {
        if idle?.isHanging == true { idle.detach(); return }
        tomato.resetGesture(); ensureVisible(); panel.orderFrontRegardless(); idle?.touch()
    }
    @objc func hide() { tomato.resetGesture(); idle?.disposeWindow(); panel.orderOut(nil); idle?.touch() }
    @objc func quit() { NSApp.terminate(nil) }
    func move(by delta: NSPoint) {
        // Dragging and resizing share one anchor. The next animation frame must not
        // move a dragged window back to the position captured before dismissal.
        if isAnimating {
            appearanceAnchor.x += delta.x; appearanceAnchor.y += delta.y
        }
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX + delta.x, y: panel.frame.minY + delta.y))
    }
    @objc func showSettings() {
        idle?.touch()
        tomato.resetGesture()
        loginItem.refresh()
        if settings == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 630), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = localized("Tommi · Preferences", "朱果 · 偏好设置")
            window.titlebarAppearsTransparent = true; window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false; window.backgroundColor = NSColor(calibratedRed: 0.08, green: 0.16, blue: 0.14, alpha: 1)
            window.center(); window.delegate = self; settings = window
        }
        refreshSettings(); NSApp.activate(ignoringOtherApps: true); settings?.makeKeyAndOrderFront(nil)
    }
    func setLaunchAtLogin(_ enabled: Bool) {
        loginItem.setEnabled(enabled, state: &state)
        save()
    }
    func setLanguage(_ language: AppLanguage) {
        guard state.language != language else { return }
        state.language = language; AppLocalization.language = language
        tomato.refreshLanguageLabels()
        idle?.window?.refreshLanguage()
        settings?.title = localized("Tommi · Preferences", "朱果 · 偏好设置")
        if let menu = status.menu { rebuildMenu(menu) }
        status.button?.toolTip = isFocusing ? localized("Remaining: ", "剩余：") + timeText(state.remaining()) : "朱果 · Tommi"
        refreshSettings(); save()
    }
    private func refreshSettings() {
        if let settings {
            let host = NSHostingView(rootView: SettingsView(controller: self))
            settings.contentView = host
            settings.setContentSize(host.fittingSize)
            if let visible = (settings.screen ?? NSScreen.main)?.visibleFrame {
                var frame = settings.frame
                frame.origin.x = max(visible.minX + 8, min(frame.minX, visible.maxX - frame.width - 8))
                frame.origin.y = max(visible.minY + 8, min(frame.minY, visible.maxY - frame.height - 8))
                settings.setFrame(frame, display: true)
            }
        }
    }
    func menuWillOpen(_ menu: NSMenu) { menuIsTracking = true; idle?.touch(); rebuildMenu(menu) }
    func menuDidClose(_ menu: NSMenu) { menuIsTracking = false; idle?.touch() }
    func windowWillClose(_ notification: Notification) { if notification.object as? NSWindow === settings { idle?.touch() } }
    func windowDidChangeScreen(_ notification: Notification) {
        if let changed = notification.object as? NSWindow, changed === settings, settingsVisible { refreshSettings() }
    }
    private func rebuildMenu(_ menu: NSMenu) {
        menu.removeAllItems()
        let title = isAlarming ? localized("Time for a break", "该休息了") : isFocusing ? timeText(state.remaining()) : "朱果 · Tommi"
        let heading = NSMenuItem(title: title, action: nil, keyEquivalent: ""); heading.isEnabled = false; menu.addItem(heading)
        menu.addItem(.separator())
        func item(_ title: String, _ selector: Selector, _ key: String = "") { let i = NSMenuItem(title: title, action: selector, keyEquivalent: key); i.target = self; menu.addItem(i) }
        item(localized("Show tomato", "显示番茄"), #selector(show))
        if isAlarming { item(localized("Dismiss reminder", "停止提醒"), #selector(dismiss)) }
        else if isFocusing { item(localized("Cancel focus", "取消专注"), #selector(cancel)); item(localized("Hide tomato", "隐藏番茄"), #selector(hide)) }
        else { item(localized("Start focus", "开始专注"), #selector(start)) }
        item(localized("Preferences…", "偏好设置…"), #selector(showSettings), ",")
        menu.addItem(.separator()); item(localized("Quit Tommi", "退出朱果"), #selector(quit), "q")
    }
    private func animate(focus: Bool, immediate: Bool = false) {
        appearanceTimer?.invalidate(); tomato.resetGesture()
        let startFrame = panel.frame
        let targetSize = focus ? WidgetLayout.focusSize : isAlarming ? WidgetLayout.reminderSize : WidgetLayout.editingSize
        appearanceAnchor = NSPoint(x: startFrame.maxX, y: startFrame.maxY)
        let startOpacity = tomato.fruitOpacity
        let targetOpacity = focus && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 0.32 : 1.0
        let began = ProcessInfo.processInfo.systemUptime
        isAnimating = true; tomato.wheels.forEach { $0.isHidden = true }
        func frame(_ progress: Double) {
            let eased = 1 - pow(1 - progress, 4), size = startFrame.width + (targetSize - startFrame.width) * eased
            self.tomato.fruitOpacity = startOpacity + (targetOpacity - startOpacity) * eased
            self.tomato.needsDisplay = true
            self.panel.setFrame(NSRect(x: self.appearanceAnchor.x - size, y: self.appearanceAnchor.y - size, width: size, height: size), display: true)
        }
        func finish() {
            self.isAnimating = false; self.appearanceTimer = nil
            self.tomato.wheels.forEach { $0.isHidden = self.isFocusing || self.isAlarming }
        }
        if immediate || Artwork.reducedMotion { frame(1); finish(); return }
        appearanceTimer = Timer(timeInterval: 1.0 / 60, repeats: true) { timer in
            let p = min(1, (ProcessInfo.processInfo.systemUptime - began) / 0.46)
            frame(p)
            if p >= 1 { timer.invalidate(); finish() }
        }
        RunLoop.main.add(appearanceTimer!, forMode: .common)
    }
    func savePosition() {
        guard panel != nil else { return }
        state.x = Double(panel.frame.maxX - WidgetLayout.savedCoordinateSize)
        state.y = Double(panel.frame.maxY - WidgetLayout.savedCoordinateSize); save()
    }
    func save() {
        guard store != nil else { return }
        do { try store.save(state) }
        catch { if !hasReportedSaveError { hasReportedSaveError = true; showError(localized("Your settings could not be saved. Check free space and folder permissions.", "无法保存设置，请检查磁盘空间与目录权限。")) } }
    }
    func ensureVisible() {
        guard panel != nil else { return }
        let frames = NSScreen.screens.map(\.visibleFrame)
        if frames.contains(where: { $0.intersection(panel.frame).width >= 60 && $0.intersection(panel.frame).height >= 60 }) { return }
        if let frame = frames.first {
            move(by: NSPoint(x: frame.maxX - panel.frame.width - 30 - panel.frame.minX,
                             y: frame.maxY - panel.frame.height - 30 - panel.frame.minY))
        }
    }
    private func timeText(_ seconds: Int) -> String { String(format: "%02d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) }
    private func showError(_ text: String) { let alert = NSAlert(); alert.messageText = "Tommi"; alert.informativeText = text; alert.runModal() }
}
