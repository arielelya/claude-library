// Animated row of company logos (Simple Icons SVG paths, 24x24 viewBox) in dark rounded chips.
// usage: logos <params.json> <out_dir>   -> transparent 1080x1920 PNG frames l0000.png ...
// params: {"fps","frames","t0" (time of frame 0), "logos":[{"name","path"}], "pop_start","stagger",
//          "exit_start","chip","gap","logo","radius","center_y"}
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let P = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[1]))) as! [String: Any]
let outDir = URL(fileURLWithPath: args[2])
let W = 1080, H = 1920
func num(_ k: String) -> CGFloat { CGFloat((P[k] as! NSNumber).doubleValue) }

// ---------- SVG path data -> CGPath (all commands incl. arcs) ----------
struct Scanner2 {
    let s: [Character]; var i = 0
    init(_ str: String) { s = Array(str) }
    mutating func skip() { while i < s.count, " ,\n\t".contains(s[i]) { i += 1 } }
    mutating func peekCommand() -> Character? { skip(); return i < s.count && s[i].isLetter && s[i] != "e" && s[i] != "E" ? s[i] : nil }
    mutating func hasNumber() -> Bool { skip(); return i < s.count && ("-+.".contains(s[i]) || s[i].isNumber) }
    mutating func number() -> CGFloat {
        skip(); let st = i
        if i < s.count, "+-".contains(s[i]) { i += 1 }
        var dot = false
        while i < s.count, s[i].isNumber || (s[i] == "." && !dot) { if s[i] == "." { dot = true }; i += 1 }
        if i < s.count, "eE".contains(s[i]) { i += 1; if i < s.count, "+-".contains(s[i]) { i += 1 }; while i < s.count, s[i].isNumber { i += 1 } }
        return CGFloat(Double(String(s[st..<i]))!)
    }
    mutating func flag() -> Bool { skip(); let c = s[i]; i += 1; return c == "1" }
}

func arc(_ p: CGMutablePath, from p0: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, phi: CGFloat, large: Bool, sweep: Bool, to p1: CGPoint) {
    if p0 == p1 { return }
    var rx = abs(rx0), ry = abs(ry0)
    if rx == 0 || ry == 0 { p.addLine(to: p1); return }
    let cphi = cos(phi * .pi / 180), sphi = sin(phi * .pi / 180)
    let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
    let x1 = cphi * dx + sphi * dy, y1 = -sphi * dx + cphi * dy
    let lam = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
    if lam > 1 { rx *= sqrt(lam); ry *= sqrt(lam) }
    var num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
    if num < 0 { num = 0 }
    var coef = sqrt(num / (rx * rx * y1 * y1 + ry * ry * x1 * x1))
    if large == sweep { coef = -coef }
    let cxp = coef * rx * y1 / ry, cyp = -coef * ry * x1 / rx
    let cx = cphi * cxp - sphi * cyp + (p0.x + p1.x) / 2
    let cy = sphi * cxp + cphi * cyp + (p0.y + p1.y) / 2
    func ang(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
        let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy); return a
    }
    let th1 = ang(1, 0, (x1 - cxp) / rx, (y1 - cyp) / ry)
    var dth = ang((x1 - cxp) / rx, (y1 - cyp) / ry, (-x1 - cxp) / rx, (-y1 - cyp) / ry)
    if !sweep && dth > 0 { dth -= 2 * .pi } else if sweep && dth < 0 { dth += 2 * .pi }
    let segs = Int(ceil(abs(dth) / (.pi / 2)))
    let d = dth / CGFloat(segs)
    let k = 4.0 / 3.0 * tan(d / 4)
    func pt(_ t: CGFloat) -> CGPoint {
        CGPoint(x: cx + rx * cos(t) * cphi - ry * sin(t) * sphi, y: cy + rx * cos(t) * sphi + ry * sin(t) * cphi)
    }
    func der(_ t: CGFloat) -> CGPoint {
        CGPoint(x: -rx * sin(t) * cphi - ry * cos(t) * sphi, y: -rx * sin(t) * sphi + ry * cos(t) * cphi)
    }
    var t = th1
    for _ in 0..<segs {
        let a = pt(t), b = pt(t + d), da = der(t), db = der(t + d)
        p.addCurve(to: b, control1: CGPoint(x: a.x + k * da.x, y: a.y + k * da.y),
                   control2: CGPoint(x: b.x - k * db.x, y: b.y - k * db.y))
        t += d
    }
}

func svgPath(_ d: String) -> CGPath {
    var sc = Scanner2(d)
    let p = CGMutablePath()
    var cur = CGPoint.zero, start = CGPoint.zero, lastC: CGPoint? = nil, lastQ: CGPoint? = nil
    var cmd: Character = "M"
    while true {
        if let c = sc.peekCommand() { cmd = c; sc.i += 1 } else if !sc.hasNumber() { break }
        let rel = cmd.isLowercase
        func P2() -> CGPoint { let x = sc.number(), y = sc.number(); return rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y) }
        switch cmd.uppercased() {
        case "M":
            cur = P2(); start = cur; p.move(to: cur); lastC = nil; lastQ = nil
            cmd = rel ? "l" : "L"   // further pairs are line-tos
        case "L": cur = P2(); p.addLine(to: cur); lastC = nil; lastQ = nil
        case "H": let x = sc.number(); cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); p.addLine(to: cur); lastC = nil; lastQ = nil
        case "V": let y = sc.number(); cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); p.addLine(to: cur); lastC = nil; lastQ = nil
        case "C": let c1 = P2(), c2 = P2(), e = P2(); p.addCurve(to: e, control1: c1, control2: c2); lastC = c2; lastQ = nil; cur = e
        case "S":
            let c1 = lastC.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
            let c2 = P2(), e = P2(); p.addCurve(to: e, control1: c1, control2: c2); lastC = c2; lastQ = nil; cur = e
        case "Q": let c = P2(), e = P2(); p.addQuadCurve(to: e, control: c); lastQ = c; lastC = nil; cur = e
        case "T":
            let c = lastQ.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
            let e = P2(); p.addQuadCurve(to: e, control: c); lastQ = c; lastC = nil; cur = e
        case "A":
            let rx = sc.number(), ry = sc.number(), phi = sc.number(), la = sc.flag(), sw = sc.flag()
            let e = P2(); arc(p, from: cur, rx: rx, ry: ry, phi: phi, large: la, sweep: sw, to: e); cur = e; lastC = nil; lastQ = nil
        case "Z": p.closeSubpath(); cur = start; lastC = nil; lastQ = nil
            if !sc.hasNumber() { continue }
        default: fatalError("unknown command \(cmd)")
        }
    }
    return p
}

// ---------- animation ----------
func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
func easeOutBack(_ p: CGFloat) -> CGFloat { let c1: CGFloat = 1.5, c3 = c1 + 1; let x = clamp(p) - 1; return 1 + c3 * x * x * x + c1 * x * x }

let logos = (P["logos"] as! [[String: String]]).map { svgPath($0["path"]!) }
let fps = num("fps"), n = Int(num("frames")), t0 = num("t0")
let chip = num("chip"), gap = num("gap"), logoSize = num("logo"), radius = num("radius"), cy = num("center_y")
let popStart = num("pop_start"), stagger = num("stagger"), exitStart = num("exit_start"), popDur = num("pop_dur")
let totalW = CGFloat(logos.count) * chip + CGFloat(logos.count - 1) * gap

for f in 0..<n {
    let t = t0 + CGFloat(f) / fps
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    let exitP = clamp((t - exitStart) / 0.25)
    for (i, path) in logos.enumerated() {
        // right-to-left order (Hebrew reading direction)
        let k = logos.count - 1 - i
        let x0 = (CGFloat(W) - totalW) / 2 + CGFloat(i) * (chip + gap)
        let pin = clamp((t - (popStart + CGFloat(k) * stagger)) / popDur)
        if pin <= 0 { continue }
        let scale = (0.55 + 0.45 * easeOutBack(pin)) * (1 - 0.12 * exitP)
        let alpha = clamp(pin / 0.5) * (1 - exitP)
        if alpha <= 0 { continue }
        let center = CGPoint(x: x0 + chip / 2, y: CGFloat(H) - cy)
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: center.x, y: center.y); ctx.scaleBy(x: scale, y: scale)
        // chip
        let r = CGRect(x: -chip / 2, y: -chip / 2, width: chip, height: chip)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(CGColor(gray: 0.06, alpha: 0.72)); ctx.fillPath()
        ctx.addPath(CGPath(roundedRect: r.insetBy(dx: 1, dy: 1), cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.18)); ctx.setLineWidth(2); ctx.strokePath()
        // logo (24x24 viewBox, y down -> flip)
        let s = logoSize / 24
        var tr = CGAffineTransform(translationX: -logoSize / 2, y: logoSize / 2).scaledBy(x: s, y: -s)
        if let lp = path.copy(using: &tr) { ctx.addPath(lp) }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fillPath()
        ctx.restoreGState()
    }
    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(String(format: "l%04d.png", f)) as CFURL,
                                               UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
}
print("rendered \(n) logo frames")
