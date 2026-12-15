import AppKit
import ScreenCaptureKit
import SwiftUI

/// Verification-only image evidence. No path requests screen-recording access,
/// and native capture filters to the window that owns the supplied app view.
@MainActor
enum VerificationCapture {
    struct Capture {
        let png: Data
        let method: String
    }

    static func png(for view: NSView) async -> Data? {
        await capture(for: view)?.png
    }

    static func capture(for view: NSView) async -> Capture? {
        view.layoutSubtreeIfNeeded(); view.displayIfNeeded()
        if #available(macOS 14.0, *), let image = await ownedWindowImage(for: view),
           let data = validatedPNG(image) {
            return Capture(png: data, method: "ScreenCaptureKit owned-window screenshot")
        }
        if let host = view as? NSHostingView<SettingsView> {
            // The AppKit backing store can be transparent for composited SwiftUI
            // views. Render the actual hosted value, not a separate mockup.
            let renderer = ImageRenderer(content: host.rootView)
            renderer.proposedSize = ProposedViewSize(width: host.bounds.width, height: host.bounds.height)
            renderer.scale = host.window?.backingScaleFactor ?? 1
            if let image = renderer.cgImage, let data = validatedPNG(image) {
                return Capture(png: data, method: "SwiftUI hosted-root render (not a desktop screenshot)")
            }
        }
        if let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: bitmap)
            if let image = bitmap.cgImage, let data = validatedPNG(image) {
                return Capture(png: data, method: "NSView backing-store render")
            }
        }
        return nil
    }

    @available(macOS 14.0, *)
    private static func ownedWindowImage(for view: NSView) async -> CGImage? {
        guard let window = view.window, window.isVisible, window.windowNumber > 0 else { return nil }
        do {
            let content: SCShareableContent
            if #available(macOS 14.4, *) {
                // The SDK explicitly limits this API to content this process may
                // capture without TCC consent; unrelated windows are not needed.
                content = try await SCShareableContent.currentProcess
            } else {
                guard CGPreflightScreenCaptureAccess() else { return nil }
                content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            }
            guard let ownWindow = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else { return nil }
            let filter = SCContentFilter(desktopIndependentWindow: ownWindow)
            let configuration = SCStreamConfiguration()
            let scale = max(1, min(2, CGFloat(filter.pointPixelScale)))
            configuration.width = max(1, Int((filter.contentRect.width * scale).rounded(.up)))
            configuration.height = max(1, Int((filter.contentRect.height * scale).rounded(.up)))
            configuration.showsCursor = false
            configuration.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
            // Remove window chrome and capture only this view. This also prevents
            // a title bar from making an otherwise blank content capture pass.
            let rect = window.convertToScreen(view.convert(view.bounds, to: nil))
            let frame = window.frame
            guard frame.width > 0, frame.height > 0 else { return nil }
            let sx = CGFloat(image.width) / frame.width, sy = CGFloat(image.height) / frame.height
            let crop = CGRect(x: (rect.minX - frame.minX) * sx,
                              y: (frame.maxY - rect.maxY) * sy,
                              width: rect.width * sx, height: rect.height * sy).integral
                .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard !crop.isNull, crop.width > 0, crop.height > 0 else { return nil }
            return image.cropping(to: crop)
        } catch { return nil }
    }

    /// A PNG byte count alone accepts entirely transparent images. Inspect a
    /// small RGBA raster for both visible pixels and actual visual variation.
    static func validatedPNG(_ image: CGImage) -> Data? {
        let width = min(128, image.width), height = min(128, image.height)
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let meaningful = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            let values = bytes.bindMemory(to: UInt8.self)
            var visible = 0
            var colors = Set<UInt32>()
            for offset in stride(from: 0, to: values.count, by: 4) where values[offset + 3] >= 16 {
                visible += 1
                let color = UInt32(values[offset] >> 4) << 8 | UInt32(values[offset + 1] >> 4) << 4 | UInt32(values[offset + 2] >> 4)
                colors.insert(color)
            }
            return visible >= max(8, width * height / 1000) && colors.count >= 8
        }
        guard meaningful else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}
