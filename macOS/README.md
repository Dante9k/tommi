# Tommi for macOS

English | [简体中文](README.zh-CN.md)

The native Mac edition of **朱果 · Tommi**, built with Swift, AppKit and SwiftUI. No Electron runtime or third-party packages. Supports **macOS 13 Ventura or later**, with one universal app for **Apple Silicon and Intel**.

**Unreleased preview 1.1.20** aligns hanging-tomato interactions and in-app language selection with Windows 1.1.31. It includes the 1.1.19 reminder, preview-button and fractional-deadline fixes. Public Mac downloads remain at 1.1.18. Older settings load automatically; cancel an active timer before downgrading to 1.1.18. See the [platform parity record](../docs/PLATFORM-PARITY.md).

## Install

Download the Mac disk image or ZIP from [GitHub Releases](https://github.com/Dante9k/tommi/releases), or the `tomato-focus-macos-universal` artifact from a successful [macOS build](https://github.com/Dante9k/tommi/actions/workflows/macos.yml).

Preview releases use `macos-v<version>` tags matching `macOS/VERSION`. The release workflow publishes the DMG, ZIP, checksums, and machine-readable release evidence. Published versions are summarized in the [release operations ledger](../docs/RELEASES.md).

Open the DMG and drag **Tommi.app** into Applications, or copy the app to another writable folder. Open the app; a small tomato appears on your desktop and in the menu bar, without a Dock icon. **Launch at login is enabled by default on the first launch**, including the first launch after upgrading from 1.1.15. You can turn it off in Preferences. macOS may require approval under System Settings → General → Login Items; the app shows the actual registration/approval state and provides a shortcut there. It does not repeatedly re-enable an item you remove in System Settings. Quit an existing copy from its menu-bar menu before replacing it. Settings and active deadlines survive replacement.

This initial Mac edition is **ad-hoc signed, not Developer ID signed or notarized**. macOS may block a downloaded copy. Only if you trust this repository and have checked the download, use Apple's per-app **System Settings → Privacy & Security → Open Anyway** flow. Never disable Gatekeeper or remove quarantine in bulk. See [Apple's guidance](https://support.apple.com/en-us/102445). Organization policies can prevent opening it; there is no automated bypass.

When upgrading from 1.1.16 or earlier, quit the old app and remove **Tomato Focus.app** from Applications before copying **Tommi.app** there, so two differently named copies do not remain. The bundle identifier and `TomatoFocus` settings directory retain their existing names to preserve your settings and deadline. If Login Items still shows the old copy, remove that old entry and re-enable Launch at login in Tommi if you want automatic launch.

## Use

- Scroll or drag the three time wheels, click adjacent digits, or use Tab, arrow keys and number keys. Hours, minutes and seconds have accessible names without visible unit labels. Wheel sound and optional Force Touch feedback follow real value changes; presets remain silent.
- On a fresh launch without an active timer, a **60-point tomato** hangs from the upper-right branch. Pull down 96 points to pick it; a shorter pull springs back. Double-clicking the hanging fruit does not open it. The menu-bar **Show tomato** command also picks it.
- After one minute without interaction in the editor, the branch grows towards the stem. Its bud opens, bites and merges with the stem before pulling the fruit along the same perspective return path as Windows. Focus, reminders, open preferences and dragging exclude automatic idle. Rendering stops when the fruit settles.
- The editor is **220 × 220 points**. Its drawing, time wheels and pointer targets scale together; selected digits remain about 21 points tall and each column is about 42 points wide.
- Double-click the stem or lower fruit, or press Return to start. The widget shrinks toward its upper-right corner from 220 to 125 points over 460 ms. The fruit fades to 32% opacity, while rounded white cutout digits remain legible. The editing frame disappears. The floating panel stays above ordinary windows and joins Spaces. The reminder grows to 250 points; stopping it or canceling focus returns to the 220-point editor. Saved positions retain their upper-right anchor across upgrades.
- Drag to move. While holding it, make three deliberate reversals in one second (at least 20 points each, along one main axis) to cancel. Ordinary dragging does not cancel. The menu-bar menu can also cancel, hide or restore the widget.
- When time expires, the tomato grows at its current position and throws small tomatoes across **the display containing the widget**. Sounds follow launches and physical landings. The overlay lets clicks reach other apps. Drag or double-click the large tomato, press Escape when the widget has keyboard focus, or use **Dismiss reminder** in the menu bar to stop.
- Right-click the tomato or choose **Preferences** from its menu-bar menu. Choose 25/5/15 minutes, configure wheel/completion/effect sounds independently, toggle trackpad feedback, or preview the reminder for eight seconds. Choose **Language → System / English / 简体中文** in Preferences. Switching applies immediately and preserves the active timer, position, hidden state and reminder. System mode uses Simplified Chinese for a Chinese preferred language and English otherwise.

Reduce Motion makes picking/returning immediate, disables the shrink and projectile animation and makes wheels settle immediately; the static reminder and optional completion sound remain. Reduce Transparency keeps the fruit opaque. Haptics use AppKit's current-input-device performer and may do nothing on unsupported hardware or when system preferences disable them.

## Data and removal

No account, network traffic, telemetry, Screen Recording permission, Accessibility permission or Input Monitoring permission is needed. Local mouse-position events control hit testing for the hanging fruit; transparent areas let clicks reach other apps. Settings live in `~/Library/Application Support/TomatoFocus/state.json`. The deadline is an absolute timestamp, so sleeping the Mac or quitting the app does not restart the duration. An overdue saved timer shows its reminder on reopening. The app cannot wake a sleeping or powered-off Mac.

To uninstall, turn off **Launch at login** in Preferences, quit through the menu bar and remove the app. Settings are retained; remove that one settings directory only if you also want to erase them. The Windows and Mac editions use separate local settings; this release does not sync or import Windows settings automatically.

## Build and verification

On a Mac with Xcode command-line tools and Swift 5.9 or later:

```sh
bash scripts/build-macos.sh
```

Run this from the repository checkout. It runs domain tests, compiles both architectures, combines them into a universal binary, generates a Retina icon, ad-hoc signs and verifies the bundle, launches an isolated UI verification, checks an exact resource allowlist, and creates a DMG/ZIP with SHA-256 checksums in `dist/`. Tests and generated previews stay in `build/macos/`; developer verification code only runs with an explicit command-line switch and isolated state directory. No separate verification executable is shipped.

The Mac version is maintained in `macOS/VERSION`; Windows continues to use the root `VERSION`. The [platform parity record](../docs/PLATFORM-PARITY.md) maps corresponding updates and documents the cross-platform motion-sample checks. CI exercises native launch on Apple Silicon and Intel runners. Login preference tests cover defaults, disabling, persistence, pending approval, OS errors and avoiding repeated registration. Only disposable GitHub runners exercise the real registration/removal API; ordinary local builds use a simulated login service and do not change the developer's login items. An actual logout/login session, subjective audio quality, Force Touch feedback, physical input, display refresh performance and all Spaces/full-screen/multiple-display configurations still require physical Mac acceptance testing. See [validation notes](VALIDATION.md).

The repository's [license](https://github.com/Dante9k/tommi/blob/main/LICENSE) applies. The three processed impact samples retain Kenney's CC0 attribution, bundled with the app.
