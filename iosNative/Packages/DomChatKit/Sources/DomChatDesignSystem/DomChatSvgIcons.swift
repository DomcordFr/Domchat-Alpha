import SwiftUI
import DomChatContracts

/// Crisp monochrome SVG path parser and renderer for all 124 bundled LobeHub / provider icons,
/// plus native JanitorAI and NanoGPT brand vector shapes.
public struct DomChatSvgIconView: View {
    private let slug: String
    private let size: CGFloat
    private let color: Color

    public init(slug: String, size: CGFloat = 22, color: Color = .white) {
        self.slug = slug
        self.size = size
        self.color = color
    }

    public var body: some View {
        let normalized = slug
            .replacingOccurrences(of: "icons/", with: "")
            .replacingOccurrences(of: ".svg", with: "")
            .lowercased()

        Group {
            if normalized == "nanogpt" {
                NanoGPTLogoShape()
                    .fill(color)
            } else if normalized == "janitorai" {
                JanitorAILogoShape()
                    .fill(color)
            } else if let svgString = DomChatCatalog.shared.loadIconSVG(slug: normalized) {
                let parsed = SvgPathParser.parseSVG(svgString)
                ZStack {
                    if parsed.isStrokedOnly {
                        SvgMarkupShape(svg: svgString)
                            .stroke(color, style: StrokeStyle(lineWidth: max(1.0, parsed.strokeWidth * (size / max(1, parsed.viewBox.width))), lineCap: .round, lineJoin: .round))
                    } else {
                        SvgMarkupShape(svg: svgString)
                            .fill(color, style: FillStyle(eoFill: true))
                    }
                    if let badgeText = parsed.badgeText, !badgeText.isEmpty {
                        Text(badgeText)
                            .font(.system(size: size * 0.54, weight: .bold, design: .rounded))
                            .foregroundStyle(color)
                    }
                }
            } else {
                Image(systemName: "cpu")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(color.opacity(0.85))
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }
}

/// Official pure white NanoGPT faceted geometric logo matching `nanogpt_logo.xml`.
public struct NanoGPTLogoShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let sx = rect.width / 181.45
        let sy = rect.height / 186.88
        var p = Path()

        let polys: [[(CGFloat, CGFloat)]] = [
            [(145.31, 72.24), (93.39, 184.24), (43.86, 103.66)],
            [(106.21, 2.68), (146.51, 64.44), (44.10, 96.46), (70.86, 27.88)],
            [(30.06, 42.79), (53.68, 52.46), (36.31, 96.93), (2.60, 78.59)],
            [(109.82, 166.73), (153.70, 71.14), (178.89, 81.47)],
            [(173.61, 71.76), (154.18, 63.48), (129.51, 25.14), (134.60, 21.19)],
            [(65.92, 153.78), (12.44, 91.91), (34.91, 104.09), (35.83, 104.85)],
        ]
        for pts in polys {
            guard let first = pts.first else { continue }
            p.move(to: CGPoint(x: rect.minX + first.0 * sx, y: rect.minY + first.1 * sy))
            for pt in pts.dropFirst() {
                p.addLine(to: CGPoint(x: rect.minX + pt.0 * sx, y: rect.minY + pt.1 * sy))
            }
            p.closeSubpath()
        }
        return p
    }
}

/// Official JanitorAI Hampter glyph vector shape matching `janitorai_logo.xml`.
public struct JanitorAILogoShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let rawPath = "M255.699 38.8616C255.546 32.627 253.532 26.866 250.217 22.1046C250.166 22.0345 250.107 21.9556 250.039 21.8679C250.039 21.8679 250.047 21.8679 250.064 21.8679C249.826 21.4996 249.58 21.1313 249.325 20.763C248.279 19.3162 248.789 17.843 248.866 16.3436C249.095 12.2135 249.554 8.08338 248.228 4.03223C247.744 2.53277 246.673 2.42756 245.475 2.92738C241.829 4.47945 238.871 7.00482 236.628 10.2668C236.611 10.3019 236.594 10.3282 236.577 10.3457C236.22 10.8455 235.582 11.056 235.021 10.8718C232.242 10.0037 229.31 9.53025 226.251 9.53025C223.242 9.53025 220.361 9.97746 217.658 10.8193C217.098 11.0034 216.486 10.793 216.129 10.2931V10.2668C213.885 7.00482 210.927 4.47945 207.281 2.92738C206.083 2.42756 205.012 2.53277 204.528 4.03223C203.202 8.08338 203.635 12.2135 203.865 16.3436C203.941 17.6063 204.324 18.8689 203.814 20.1053C201.621 22.736 199.837 25.7612 198.638 29.0757C197.44 32.3639 196.777 35.889 196.777 39.5982C196.777 39.7034 196.777 39.8086 196.777 39.9138C196.777 39.9665 196.777 40.0104 196.777 40.0454C196.726 44.5964 197.72 48.8054 199.582 52.4093C203.355 59.8277 210.723 64.6417 220.004 64.7206C220.123 64.7206 220.242 64.7206 220.361 64.7206C220.693 64.6943 221.457 64.6417 222.248 64.5365C232.191 63.379 240.325 55.8291 242.211 45.5697C244.353 33.9423 236.653 23.7093 224.593 24.6037C215.823 25.2614 209.551 33.5214 211.029 42.4392C211.794 47.0165 214.24 48.9933 215.132 49.7466C216.495 50.8965 219.849 52.1344 223.291 51.588C224.949 51.325 230.024 50.5416 231.375 44.9646C231.962 42.8338 231.452 40.098 229.795 38.3881C228.163 36.6782 226.349 35.9037 223.801 36.3304C223.58 36.3657 223.419 36.4333 223.166 36.5203C220.259 37.52 220.718 41.7553 223.981 41.8605C224.05 41.8605 224.118 41.8605 224.185 41.8605C224.338 41.8605 224.517 41.8342 224.67 41.8079C225.715 41.6238 226.557 42.676 226.174 43.9124C226.106 44.1055 226.013 44.2807 225.894 44.4385C225.027 45.6486 223.038 45.8854 221.61 45.5434C218.423 44.7805 217.123 40.7293 218.78 36.9939C220.285 33.653 224.185 32.1009 227.704 32.7059C230.916 33.1005 234.205 36.6519 234.664 40.4926C235.965 51.436 225.664 58.6176 216.409 55.5661C208.531 52.9354 204.375 44.8857 206.083 36.4151C208.556 24.025 219.545 17.8167 230.508 20.1316C245.449 23.3147 250.217 39.0984 244.71 51.7254C241.88 58.223 236.73 62.3531 230.942 65.8518C228.953 67.0619 227.296 68.3509 225.996 69.6925C222.707 73.1387 222.459 75.7898 222.654 76.9736C222.821 77.9919 223.385 78.3586 223.837 78.5325C224.189 78.668 224.496 78.734 224.871 78.6382C225.608 78.503 226.362 78.0001 226.861 76.3159C227.488 74.1991 230.942 71.3177 236.908 68.4561C249.019 63.0897 255.775 51.8306 255.699 39.9402C255.699 39.8176 255.699 39.7034 255.699 39.5982C255.699 39.3527 255.699 39.1073 255.699 38.8616Z"
        let base = SvgPathParser.parse(pathData: rawPath)
        let translated = base.applying(CGAffineTransform(translationX: -184.237383, y: 1.329048))
        return translated.applying(CGAffineTransform(scaleX: rect.width / 84.0, y: rect.height / 84.0)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

/// Parses monochrome `<path d="..."/>` elements inside a catalog SVG and scales its `viewBox` cleanly into `rect`.
public struct SvgMarkupShape: Shape {
    private let svg: String

    public init(svg: String) {
        self.svg = svg
    }

    public func path(in rect: CGRect) -> Path {
        let parsed = SvgPathParser.parseSVG(svg)
        let vb = parsed.viewBox
        let sx = vb.width > 0 ? rect.width / vb.width : rect.width / 24.0
        let sy = vb.height > 0 ? rect.height / vb.height : rect.height / 24.0
        var transform = CGAffineTransform.identity
        transform = transform.translatedBy(x: rect.minX, y: rect.minY)
        transform = transform.scaledBy(x: sx, y: sy)
        transform = transform.translatedBy(x: -vb.minX, y: -vb.minY)
        return parsed.path.applying(transform)
    }
}

enum SvgPathParser {
    struct ParsedSVG {
        let viewBox: CGRect
        let path: Path
        let isStrokedOnly: Bool
        let strokeWidth: CGFloat
        let badgeText: String?
    }

    static func parseSVG(_ rawSvg: String) -> ParsedSVG {
        let svg = rawSvg
            .replacingOccurrences(of: "%22", with: "\"")
            .replacingOccurrences(of: "%27", with: "'")

        var viewBox = CGRect(x: 0, y: 0, width: 24, height: 24)
        if let vbRange = svg.range(of: #"viewBox="([^"]+)""#, options: .regularExpression) {
            let attr = String(svg[vbRange])
            let inner = attr.replacingOccurrences(of: "viewBox=\"", with: "").replacingOccurrences(of: "\"", with: "")
            let nums = inner.split { $0 == " " || $0 == "," }.compactMap { Double($0) }
            if nums.count == 4 {
                viewBox = CGRect(x: nums[0], y: nums[1], width: nums[2], height: nums[3])
            }
        }

        let isStrokedOnly = svg.contains("fill=\"none\"") && svg.contains("stroke=")
        var strokeWidth: CGFloat = 1.5
        if let sw = firstAttrNumber(in: svg, name: "stroke-width") {
            strokeWidth = max(0.5, CGFloat(sw))
        }

        var badgeText: String? = nil
        if let textRegex = try? NSRegularExpression(pattern: #"<text[^>]*>([^<]{1,4})</text>"#, options: [.caseInsensitive]) {
            let ns = svg as NSString
            if let m = textRegex.firstMatch(in: svg, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                badgeText = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        var combined = Path()
        let ns = svg as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 1. <path d="...">
        if let regex = try? NSRegularExpression(pattern: #"\sd="([^"]+)""#) {
            for m in regex.matches(in: svg, range: fullRange) where m.numberOfRanges > 1 {
                let dStr = ns.substring(with: m.range(at: 1))
                combined.addPath(parse(pathData: dStr))
            }
        }

        // 2. <circle cx="..." cy="..." r="..."/>
        if let regex = try? NSRegularExpression(pattern: #"<circle\b[^>]*>"#, options: [.caseInsensitive]) {
            for m in regex.matches(in: svg, range: fullRange) {
                let tag = ns.substring(with: m.range)
                let cx = CGFloat(firstAttrNumber(in: tag, name: "cx") ?? 0)
                let cy = CGFloat(firstAttrNumber(in: tag, name: "cy") ?? 0)
                let r = CGFloat(firstAttrNumber(in: tag, name: "r") ?? 0)
                if r > 0 {
                    combined.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                }
            }
        }

        // 3. <ellipse cx="..." cy="..." rx="..." ry="..."/>
        if let regex = try? NSRegularExpression(pattern: #"<ellipse\b[^>]*>"#, options: [.caseInsensitive]) {
            for m in regex.matches(in: svg, range: fullRange) {
                let tag = ns.substring(with: m.range)
                let cx = CGFloat(firstAttrNumber(in: tag, name: "cx") ?? 0)
                let cy = CGFloat(firstAttrNumber(in: tag, name: "cy") ?? 0)
                let rx = CGFloat(firstAttrNumber(in: tag, name: "rx") ?? 0)
                let ry = CGFloat(firstAttrNumber(in: tag, name: "ry") ?? 0)
                if rx > 0 && ry > 0 {
                    combined.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
                }
            }
        }

        // 4. <rect x="..." y="..." width="..." height="..." rx="..." ry="..."/>
        if let regex = try? NSRegularExpression(pattern: #"<rect\b[^>]*>"#, options: [.caseInsensitive]) {
            for m in regex.matches(in: svg, range: fullRange) {
                let tag = ns.substring(with: m.range)
                if tag.contains("clipPath") || tag.contains("fill-opacity=\"0\"") { continue }
                let x = CGFloat(firstAttrNumber(in: tag, name: "x") ?? 0)
                let y = CGFloat(firstAttrNumber(in: tag, name: "y") ?? 0)
                let w = CGFloat(firstAttrNumber(in: tag, name: "width") ?? 0)
                let h = CGFloat(firstAttrNumber(in: tag, name: "height") ?? 0)
                let rx = CGFloat(firstAttrNumber(in: tag, name: "rx") ?? 0)
                let ry = CGFloat(firstAttrNumber(in: tag, name: "ry") ?? Double(rx))
                if w > 0 && h > 0 {
                    let r = CGRect(x: x, y: y, width: w, height: h)
                    if rx > 0 || ry > 0 {
                        combined.addRoundedRect(in: r, cornerSize: CGSize(width: min(rx, w / 2), height: min(ry, h / 2)))
                    } else {
                        combined.addRect(r)
                    }
                }
            }
        }

        // 5. <line x1="..." y1="..." x2="..." y2="..."/>
        if let regex = try? NSRegularExpression(pattern: #"<line\b[^>]*>"#, options: [.caseInsensitive]) {
            for m in regex.matches(in: svg, range: fullRange) {
                let tag = ns.substring(with: m.range)
                let x1 = CGFloat(firstAttrNumber(in: tag, name: "x1") ?? 0)
                let y1 = CGFloat(firstAttrNumber(in: tag, name: "y1") ?? 0)
                let x2 = CGFloat(firstAttrNumber(in: tag, name: "x2") ?? 0)
                let y2 = CGFloat(firstAttrNumber(in: tag, name: "y2") ?? 0)
                combined.move(to: CGPoint(x: x1, y: y1))
                combined.addLine(to: CGPoint(x: x2, y: y2))
            }
        }

        // 6. <polygon> / <polyline>
        for (tagName, close) in [("polygon", true), ("polyline", false)] {
            if let regex = try? NSRegularExpression(pattern: "<\(tagName)\\b[^>]*points=\"([^\"]+)\"[^>]*>", options: [.caseInsensitive]) {
                for m in regex.matches(in: svg, range: fullRange) where m.numberOfRanges > 1 {
                    let ptsStr = ns.substring(with: m.range(at: 1))
                    let nums = ptsStr.split { $0 == " " || $0 == "," || $0 == "\n" || $0 == "\t" }.compactMap { Double($0) }
                    guard nums.count >= 4 else { continue }
                    combined.move(to: CGPoint(x: nums[0], y: nums[1]))
                    var i = 2
                    while i + 1 < nums.count {
                        combined.addLine(to: CGPoint(x: nums[i], y: nums[i + 1]))
                        i += 2
                    }
                    if close { combined.closeSubpath() }
                }
            }
        }

        return ParsedSVG(
            viewBox: viewBox,
            path: combined,
            isStrokedOnly: isStrokedOnly,
            strokeWidth: strokeWidth,
            badgeText: badgeText
        )
    }

    private static func firstAttrNumber(in tag: String, name: String) -> Double? {
        let escaped = NSRegularExpression.escapedPattern(for: name)
        guard let regex = try? NSRegularExpression(pattern: "\\b\(escaped)=\"([^\"]+)\"", options: [.caseInsensitive]) else {
            return nil
        }
        let ns = tag as NSString
        guard let m = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else {
            return nil
        }
        let raw = ns.substring(with: m.range(at: 1))
            .replacingOccurrences(of: "px", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(raw)
    }

    static func parse(pathData: String) -> Path {
        var path = Path()
        var tokens = tokenize(pathData)
        var idx = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero
        var startPt = CGPoint.zero
        var lastCtrl: CGPoint?

        func nextNum() -> CGFloat {
            guard idx < tokens.count, let v = Double(tokens[idx]) else { return 0 }
            idx += 1
            return CGFloat(v)
        }
        func nextFlag() -> Bool {
            guard idx < tokens.count else { return false }
            let tok = tokens[idx]
            if tok.count > 1 && (tok.hasPrefix("0") || tok.hasPrefix("1")) {
                let first = tok.first!
                tokens[idx] = String(tok.dropFirst())
                return first == "1"
            }
            return nextNum() != 0
        }

        func hasMoreNumbers() -> Bool {
            guard idx < tokens.count else { return false }
            return Double(tokens[idx]) != nil
        }

        while idx < tokens.count {
            if tokens[idx].count == 1, let ch = tokens[idx].first, ch.isLetter {
                cmd = ch
                idx += 1
            }

            switch cmd {
            case "M", "m":
                let isRel = cmd == "m"
                var first = true
                while hasMoreNumbers() {
                    let x = nextNum() + (isRel ? cur.x : 0)
                    let y = nextNum() + (isRel ? cur.y : 0)
                    let pt = CGPoint(x: x, y: y)
                    if first {
                        path.move(to: pt)
                        startPt = pt
                        first = false
                    } else {
                        path.addLine(to: pt)
                    }
                    cur = pt
                    lastCtrl = nil
                }
                cmd = isRel ? "l" : "L"

            case "L", "l":
                let isRel = cmd == "l"
                while hasMoreNumbers() {
                    let pt = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    path.addLine(to: pt)
                    cur = pt
                    lastCtrl = nil
                }

            case "H", "h":
                let isRel = cmd == "h"
                while hasMoreNumbers() {
                    let pt = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: cur.y)
                    path.addLine(to: pt)
                    cur = pt
                    lastCtrl = nil
                }

            case "V", "v":
                let isRel = cmd == "v"
                while hasMoreNumbers() {
                    let pt = CGPoint(x: cur.x, y: nextNum() + (isRel ? cur.y : 0))
                    path.addLine(to: pt)
                    cur = pt
                    lastCtrl = nil
                }

            case "C", "c":
                let isRel = cmd == "c"
                while hasMoreNumbers() {
                    let c1 = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    let c2 = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    let end = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    path.addCurve(to: end, control1: c1, control2: c2)
                    cur = end
                    lastCtrl = c2
                }

            case "S", "s":
                let isRel = cmd == "s"
                while hasMoreNumbers() {
                    let c1 = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                    let c2 = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    let end = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    path.addCurve(to: end, control1: c1, control2: c2)
                    cur = end
                    lastCtrl = c2
                }

            case "Q", "q":
                let isRel = cmd == "q"
                while hasMoreNumbers() {
                    let c = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    let end = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    path.addQuadCurve(to: end, control: c)
                    cur = end
                    lastCtrl = c
                }

            case "T", "t":
                let isRel = cmd == "t"
                while hasMoreNumbers() {
                    let c = lastCtrl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                    let end = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    path.addQuadCurve(to: end, control: c)
                    cur = end
                    lastCtrl = c
                }

            case "A", "a":
                let isRel = cmd == "a"
                while hasMoreNumbers() {
                    let rx = abs(nextNum())
                    let ry = abs(nextNum())
                    let xRot = nextNum()
                    let largeArc = nextFlag()
                    let sweep = nextFlag()
                    let end = CGPoint(x: nextNum() + (isRel ? cur.x : 0), y: nextNum() + (isRel ? cur.y : 0))
                    addEllipticalArc(to: &path, from: cur, to: end, rx: rx, ry: ry, xAxisRotationDeg: xRot, largeArc: largeArc, sweep: sweep)
                    cur = end
                    lastCtrl = nil
                }

            case "Z", "z":
                path.closeSubpath()
                cur = startPt
                lastCtrl = nil

            default:
                idx += 1
            }
        }
        return path
    }

    private static func addEllipticalArc(
        to path: inout Path,
        from p0: CGPoint,
        to p1: CGPoint,
        rx rawRx: CGFloat,
        ry rawRy: CGFloat,
        xAxisRotationDeg: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        guard p0 != p1 else { return }
        guard rawRx > 0 && rawRy > 0 else {
            path.addLine(to: p1)
            return
        }
        let phi = xAxisRotationDeg * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx2 = (p0.x - p1.x) / 2.0
        let dy2 = (p0.y - p1.y) / 2.0
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        var rx = rawRx
        var ry = rawRy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let s = sqrt(lambda)
            rx *= s
            ry *= s
        }

        let rx2 = rx * rx
        let ry2 = ry * ry
        let x1p2 = x1p * x1p
        let y1p2 = y1p * y1p
        let denom = rx2 * y1p2 + ry2 * x1p2
        guard denom > 0 else { path.addLine(to: p1); return }
        let num = max(0, rx2 * ry2 - rx2 * y1p2 - ry2 * x1p2)
        let factor = (largeArc == sweep ? -1.0 : 1.0) * sqrt(num / denom)
        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (p0.x + p1.x) / 2.0
        let cy = sinPhi * cxp + cosPhi * cyp + (p0.y + p1.y) / 2.0

        func vecAngle(ux: CGFloat, uy: CGFloat, vx: CGFloat, vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt(ux * ux + uy * uy) * sqrt(vx * vx + vy * vy)
            let ratio = max(-1.0, min(1.0, len > 0 ? dot / len : 1.0))
            let sign: CGFloat = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
            return sign * acos(ratio)
        }

        let theta1 = vecAngle(ux: 1, uy: 0, vx: (x1p - cxp) / rx, vy: (y1p - cyp) / ry)
        var dTheta = vecAngle(ux: (x1p - cxp) / rx, uy: (y1p - cyp) / ry, vx: (-x1p - cxp) / rx, vy: (-y1p - cyp) / ry)
        if !sweep && dTheta > 0 { dTheta -= 2 * .pi }
        if sweep && dTheta < 0 { dTheta += 2 * .pi }

        let segments = max(1, Int(ceil(abs(dTheta) / (.pi / 2.0))))
        let delta = dTheta / CGFloat(segments)
        let alpha = (4.0 / 3.0) * tan(delta / 4.0)

        for i in 0..<segments {
            let t1 = theta1 + CGFloat(i) * delta
            let t2 = t1 + delta
            let e1 = CGPoint(x: cos(t1), y: sin(t1))
            let e2 = CGPoint(x: cos(t2), y: sin(t2))
            let q1 = CGPoint(x: e1.x - alpha * e1.y, y: e1.y + alpha * e1.x)
            let q2 = CGPoint(x: e2.x + alpha * e2.y, y: e2.y - alpha * e2.x)

            func mapPt(_ pt: CGPoint) -> CGPoint {
                let x = rx * pt.x
                let y = ry * pt.y
                return CGPoint(x: cosPhi * x - sinPhi * y + cx, y: sinPhi * x + cosPhi * y + cy)
            }
            path.addCurve(to: mapPt(e2), control1: mapPt(q1), control2: mapPt(q2))
        }
    }

    private static func tokenize(_ s: String) -> [String] {
        var result: [String] = []
        var cur = ""
        var seenDot = false
        var seenExp = false

        func flush() {
            if !cur.isEmpty {
                result.append(cur)
                cur = ""
                seenDot = false
                seenExp = false
            }
        }

        let chars = Array(s)
        for i in chars.indices {
            let ch = chars[i]
            if ch.isLetter && ch != "e" && ch != "E" {
                flush()
                result.append(String(ch))
            } else if ch == "-" || ch == "+" {
                if cur.last == "e" || cur.last == "E" {
                    cur.append(ch)
                } else {
                    flush()
                    cur.append(ch)
                }
            } else if ch == "." {
                if seenDot {
                    flush()
                    cur = "0."
                    seenDot = true
                } else {
                    cur.append(ch)
                    seenDot = true
                }
            } else if ch == "e" || ch == "E" {
                if !cur.isEmpty && !seenExp {
                    cur.append(ch)
                    seenExp = true
                } else {
                    flush()
                    result.append(String(ch))
                }
            } else if ch.isNumber {
                cur.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return result
    }
}
