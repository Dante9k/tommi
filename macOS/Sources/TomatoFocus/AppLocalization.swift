import AppKit
import TomatoCore

enum AppLocalization {
    // The controller loads this before constructing any views and changes it only
    // on the main thread. Keeping the choice separate avoids mutating the timer.
    static var language: AppLanguage = .system
}

extension TomatoView {
    func refreshLanguageLabels() {
        toolTip = localized("Double-click the stem to focus · Drag to move · Shake to cancel", "双击绿蒂开始 · 拖动移动 · 专注时摇晃取消")
        setAccessibilityLabel(localized("Tommi", "朱果番茄钟"))
        if focusing {
            let time = String(format: "%02d:%02d:%02d", remaining / 3600, remaining / 60 % 60, remaining % 60)
            setAccessibilityValue(localized("Remaining: ", "剩余：") + time)
        }
        let labels = [localized("Hours", "小时"), localized("Minutes", "分钟"), localized("Seconds", "秒")]
        for (wheel, label) in zip(wheels, labels) {
            wheel.setAccessibilityLabel(label)
            wheel.setAccessibilityHelp(localized("Scroll, drag or use arrow keys to adjust", "滚动、拖动或用方向键调整"))
            wheel.toolTip = label
        }
        needsDisplay = true
    }
}
