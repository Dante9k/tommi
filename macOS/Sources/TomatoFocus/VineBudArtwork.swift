import AppKit
import TomatoCore

/// Frozen paths shared by all hanging surfaces; only the jaw's actual opening
/// changes its geometry. The shapes and palette match Windows' vector artwork.
enum VineDrawing {
    static func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
        NSColor(calibratedRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha).cgColor
    }
    static let bark = color(0x36552C), green = color(0x719A48), light = color(0xB8D080)
    static let vein = color(0xBDD58C), leafFold = color(0x4E7836), distanceLight = color(0xD6DDD2)
    static let dark = color(0x284A23), mouth = color(0x20351E), cream = color(0xF7F2D6)
    static let glint = color(0xE1F3AA), lip = color(0x638E30), brow = color(0x355620), lipEdge = color(0x446B25)
    static let skin = gradient([color(0xB9D463), color(0x73A233), color(0x39671A)], [0, 0.45, 1])
    static let leafGradient = gradient([color(0xA6BF66), color(0x63903B), color(0x365C26)], [0, 0.5, 1])
    static let stemGradient = gradient([color(0x567E1B), color(0x9CBC42), color(0x6C991E), color(0x3D660E)], [0, 0.25, 0.5, 1])
    static let stemFade = gradient([color(0xFFFFFF, alpha: 0), color(0xFFFFFF), color(0xFFFFFF), color(0xFFFFFF, alpha: 0)], [0, 0.3, 0.72, 1])
    static let turnGradient = gradient([color(0xFFF5DF, alpha: 28 / 255), color(0, alpha: 0), color(0x410C08, alpha: 65 / 255)], [0, 0.35, 1])
    static let stemJoin = path("M -4.62,-6 L 4.62,-6 C 5.3,-2 5.8,0 5.4,6 L -5.4,6 C -5.8,0 -5.3,-2 -4.62,-6 Z")
    static let petiole = path("M 0,0 Q 4,1.5 9,-1")
    static let leaf = path("M 7,0 C 6,-5 9,-9 13,-9 Q 14,-7 15,-8 Q 18,-14 23,-13 Q 23,-11 25,-11 C 29,-13 33,-11 36,-10 C 31,-8 32,-2 27,-2 Q 25,-3 24,-2 Q 21,4 17,2 Q 16,1 15,2 C 11,4 8,2 7,0 Z")
    static let fold = path("M 7,0 C 18,-1 29,-8 36,-10 C 28,-3 16,5 7,0 Z")
    static let veins = path("M 7,0 C 17,-1 25,-6 33,-9 M 15,-2 Q 12,-4 12,-7 M 22,-5 Q 20,-7 21,-10 M 20,-4 Q 21,-1 24,-1")
    static let head = path("M -5,-48 C -17,-47 -22,-38 -21,-27 C -23,-14 -18,5 -11,9 C -5,12 6,12 12,8 C 21,1 23,-15 20,-29 C 20,-41 13,-47 5,-48 Z")
    static let leftEye = path("M -16,-31 Q -9,-30 -3,-26 L -4,-21 Q -11,-17 -15,-23 Z")
    static let rightEye = path("M 16,-31 Q 9,-30 3,-26 L 4,-21 Q 11,-17 15,-23 Z")
    static let brows = path("M -17,-32 L -2.8,-27 M 17,-32 L 2.8,-27")
    static func prepare() {
        // Swift static properties are lazy. Parse the constant artwork before
        // the first animation frame, keeping its timeline free of setup work.
        _ = [stemJoin, petiole, leaf, fold, veins, head, leftEye, rightEye, brows]
        _ = [skin, leafGradient, stemGradient, stemFade, turnGradient]
    }
    static func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: locations)!
    }
    static func path(_ source: String) -> CGPath {
        let regex = try! NSRegularExpression(pattern: "[MLCQZ]|-?[0-9]+(?:\\.[0-9]+)?")
        let source = source as NSString
        let tokens = regex.matches(in: source as String, range: NSRange(location: 0, length: source.length)).map { source.substring(with: $0.range) }
        let p = CGMutablePath(); var i = 0
        func point() -> CGPoint { let result = CGPoint(x: Double(tokens[i])!, y: Double(tokens[i + 1])!); i += 2; return result }
        while i < tokens.count {
            let command = tokens[i]; i += 1
            switch command {
            case "M": p.move(to: point())
            case "L": p.addLine(to: point())
            case "Q": let a = point(), b = point(); p.addQuadCurve(to: b, control: a)
            case "C": let a = point(), b = point(), d = point(); p.addCurve(to: d, control1: a, control2: b)
            default: p.closeSubpath()
            }
        }
        return p
    }
    static func stroke(_ c: CGContext, _ p: CGPath, color: CGColor, width: Double) {
        c.addPath(p); c.setStrokeColor(color); c.setLineWidth(width); c.setLineCap(.round); c.setLineJoin(.round); c.strokePath()
    }
    static func ellipse(_ c: CGContext, _ center: CGPoint, _ rx: Double, _ ry: Double, _ color: CGColor) {
        c.setFillColor(color); c.fillEllipse(in: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2))
    }
    static func fill(_ c: CGContext, _ p: CGPath, _ color: CGColor) { c.addPath(p); c.setFillColor(color); c.fillPath() }
    static func skinFill(_ c: CGContext, _ p: CGPath) {
        c.saveGState(); c.addPath(p); c.clip()
        c.drawRadialGradient(skin, startCenter: CGPoint(x: -10, y: -36), startRadius: 0, endCenter: CGPoint(x: -7, y: -33), endRadius: 60, options: [.drawsAfterEndLocation])
        c.restoreGState()
    }
}

final class VineBudArtwork {
    private var mouthOpening = Double.nan
    private var jaw: CGPath = CGMutablePath(), seam: CGPath = CGMutablePath()
    init() { prepareMouth(0); VineDrawing.prepare() }
    func draw(_ c: CGContext, tip: VineProjection.Section, pose: BudBite, front: Bool) {
        guard pose.presence > 0.0001 else { return }
        let scale = tip.scale / (220.0 / 76), angle = atan2(-tip.tangent.x, tip.tangent.y)
        c.saveGState(); c.setAlpha(pose.presence); c.beginTransparencyLayer(auxiliaryInfo: nil)
        c.translateBy(x: tip.center.x, y: tip.center.y); c.rotate(by: angle)
        c.scaleBy(x: scale * (1 - 0.73 * pose.merge), y: scale * (1 - 0.72 * pose.merge))
        let opening = pose.mouth
        if !front {
            VineDrawing.skinFill(c, VineDrawing.head)
            c.saveGState(); c.setAlpha(0.3 * (1 - pose.merge))
            VineDrawing.ellipse(c, CGPoint(x: -9, y: -37), 6, 3, VineDrawing.glint); c.restoreGState()
            c.saveGState(); c.setAlpha(1 - pose.merge); c.beginTransparencyLayer(auxiliaryInfo: nil)
            VineDrawing.fill(c, VineDrawing.leftEye, VineDrawing.cream); VineDrawing.fill(c, VineDrawing.rightEye, VineDrawing.cream)
            VineDrawing.ellipse(c, CGPoint(x: -6.4, y: -23.5), 2.6, 3.3, VineDrawing.dark)
            VineDrawing.ellipse(c, CGPoint(x: 6.4, y: -23.5), 2.6, 3.3, VineDrawing.dark)
            VineDrawing.ellipse(c, CGPoint(x: -7.1, y: -24.8), 0.7, 0.8, VineDrawing.glint)
            VineDrawing.ellipse(c, CGPoint(x: 5.7, y: -24.8), 0.7, 0.8, VineDrawing.glint)
            VineDrawing.stroke(c, VineDrawing.brows, color: VineDrawing.brow, width: 3.5)
            VineDrawing.ellipse(c, CGPoint(x: 0, y: -17), 3.3, 2.2, VineDrawing.lip)
            VineDrawing.ellipse(c, CGPoint(x: 0, y: -2), 11.5, 2 + opening * 10, VineDrawing.mouth)
            for x in [-7.2, 3.1] {
                let tooth = CGPath(roundedRect: CGRect(x: x, y: -3 - opening * 10, width: 4.1, height: 3.4), cornerWidth: 1.1, cornerHeight: 1.1, transform: nil)
                VineDrawing.fill(c, tooth, VineDrawing.cream)
            }
            c.endTransparencyLayer(); c.restoreGState()
        } else {
            prepareMouth(opening); VineDrawing.skinFill(c, jaw)
            c.saveGState(); c.setAlpha(1 - pose.merge); VineDrawing.stroke(c, seam, color: VineDrawing.lipEdge, width: 1.15); c.restoreGState()
        }
        c.endTransparencyLayer(); c.restoreGState()
    }
    private func prepareMouth(_ opening: Double) {
        guard opening != mouthOpening else { return }; mouthOpening = opening
        let edge = -0.8 + opening * 8.8, p = CGMutablePath()
        p.move(to: CGPoint(x: -15.5, y: -4))
        p.addCurve(to: CGPoint(x: 0, y: edge + 2), control1: CGPoint(x: -11, y: edge + 1), control2: CGPoint(x: -7, y: edge + 2))
        p.addCurve(to: CGPoint(x: 15.5, y: -4), control1: CGPoint(x: 7, y: edge + 2), control2: CGPoint(x: 11, y: edge + 1))
        p.addCurve(to: CGPoint(x: 0, y: 13), control1: CGPoint(x: 17, y: 8), control2: CGPoint(x: 9, y: 13))
        p.addCurve(to: CGPoint(x: -15.5, y: -4), control1: CGPoint(x: -9, y: 13), control2: CGPoint(x: -17, y: 8))
        p.closeSubpath(); jaw = p
        let line = CGMutablePath(); line.move(to: CGPoint(x: -13, y: edge - 0.5))
        line.addQuadCurve(to: CGPoint(x: 13, y: edge - 0.5), control: CGPoint(x: 0, y: edge + 4)); seam = line
    }
}
