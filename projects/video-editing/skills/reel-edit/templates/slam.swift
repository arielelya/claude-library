// Two-line "headline slam" for the closing lesson, built on HyperFrames' headline-slam spec:
// scale 1.6 -> 1 with expo.out over 0.58 s, three-frame stage shake on landing (+0.55cqw/-0.3cqh,
// -0.38cqw/+0.2cqh, 0), soft drift while holding, whip up by 120cqh with power4.in over 0.46 s,
// drop shadow 0 1.2cqh 4.5cqh #000 52%. Added: white dust and amber sparks on each landing.
// usage: slam <font.ttf> <out_dir>  -> transparent 1080x1920 PNG frames h0000.png ... (from T0)
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let fontURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
let W: CGFloat = 1080, H: CGFloat = 1920, FPS: CGFloat = 60
let cqw = W / 100, cqh = H / 100

// ---- timing (edit timeline, before the 1.1x speed-up) ----
let T0: CGFloat = 48.00, T1: CGFloat = 51.83
let LAND: CGFloat = 0.58, SHAKE: CGFloat = 1 / 30, OUT: CGFloat = 0.46
struct Line { let text: String; let size: CGFloat; let color: CGColor; let centerY: CGFloat; let impact: CGFloat; let outStart: CGFloat }
let WHITE = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
// Brand colours are sRGB; the video is HLG / BT.2020. Convert so the colour *displays* as the hex value:
// sRGB -> linear BT.709 -> BT.2020 primaries -> scale SDR white to HLG reference white (75% signal) -> HLG OETF.
func hlgColor(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    let r = lin(Double((hex >> 16) & 0xff) / 255), g = lin(Double((hex >> 8) & 0xff) / 255), b = lin(Double(hex & 0xff) / 255)
    let R = 0.6274 * r + 0.3293 * g + 0.0433 * b
    let G = 0.0691 * r + 0.9195 * g + 0.0114 * b
    let B = 0.0164 * r + 0.0880 * g + 0.8956 * b
    func oetf(_ x: Double) -> CGFloat {
        let e = max(0, x * 0.2650)
        let a = 0.17883277, bb = 0.28466892, c = 0.55991073
        return CGFloat(e <= 1.0 / 12 ? (3 * e).squareRoot() : a * log(12 * e - bb) + c)
    }
    // the exact HDR conversion reads too dark in some players; blend halfway toward the plain sRGB value
    // so the brand colour glows a bit more while keeping its hue
    let w: CGFloat = 0.5
    let sr = CGFloat((hex >> 16) & 0xff) / 255, sg = CGFloat((hex >> 8) & 0xff) / 255, sb = CGFloat(hex & 0xff) / 255
    return CGColor(red: oetf(R) * (1 - w) + sr * w, green: oetf(G) * (1 - w) + sg * w, blue: oetf(B) * (1 - w) + sb * w, alpha: alpha)
}

let AMBER = hlgColor(0xF37021)     // was amber #FFB020; now Shilman Finance orange, HDR-converted
let lines = [
    // the white "דוחות שיא?" line is replaced by the news-article card below
    Line(text: "האם זה כבר מתומחר?", size: 100, color: AMBER, centerY: 290, impact: 50.27, outStart: 51.36), // "האם"
]

// ---- news-article card: "a story whose headline is דוחות שיא" (generic, not a real outlet) ----
let cardIn: (CGFloat, CGFloat) = (48.05, 48.45)      // "את הכותרת"
let marker: (CGFloat, CGFloat) = (48.64, 49.10)      // marker sweeps over the headline on "דוחות שיא"
let cardOutStart: CGFloat = 49.38, cardOutDur: CGFloat = 0.30   // thrown up before "האם"
func easeOutBackC(_ p: CGFloat) -> CGFloat { let c1: CGFloat = 1.4, c3 = c1 + 1; let x = clamp(p) - 1; return 1 + c3 * x * x * x + c1 * x * x }
func drawArticle(_ ctx: CGContext, _ t: CGFloat) {
    if t < cardIn.0 { return }
    let pin = clamp((t - cardIn.0) / (cardIn.1 - cardIn.0))
    let whip = 120 * cqh * power4In((t - cardOutStart) / cardOutDur)
    let w: CGFloat = 840, h: CGFloat = 372
    let c = CGPoint(x: W / 2, y: H - 290 + whip - 50 * (1 - easeOutBackC(pin)))
    ctx.saveGState()
    ctx.setAlpha(clamp(pin * 2.5))
    ctx.translateBy(x: c.x, y: c.y)
    ctx.rotate(by: (-1.6 - 2.0 * (1 - easeOutBackC(pin))) * .pi / 180)
    let sc = 0.9 + 0.1 * easeOutBackC(pin); ctx.scaleBy(x: sc, y: sc)
    let card = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 48, color: CGColor(gray: 0, alpha: 0.45))
    ctx.addPath(CGPath(roundedRect: card, cornerWidth: 26, cornerHeight: 26, transform: nil))
    ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fillPath()
    ctx.restoreGState()
    // top row (right-aligned for Hebrew): section pill + time
    let pill = CGRect(x: w / 2 - 44 - 150, y: h / 2 - 44 - 50, width: 150, height: 50)
    ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 25, cornerHeight: 25, transform: nil))
    ctx.setFillColor(CGColor(red: 0.85, green: 0.12, blue: 0.15, alpha: 1)); ctx.fillPath()
    drawText(ctx, "כלכלה", size: 30, weight: 800, color: CGColor(gray: 1, alpha: 1), center: CGPoint(x: pill.midX, y: pill.midY))
    drawText(ctx, "עכשיו", size: 28, weight: 500, color: CGColor(gray: 0.5, alpha: 1), center: CGPoint(x: pill.minX - 70, y: pill.midY))
    // headline + marker sweeping right-to-left behind it
    let hl = makeLine("דוחות שיא", size: 112, weight: 900, color: CGColor(red: 0.07, green: 0.07, blue: 0.09, alpha: 1))
    let hb = CTLineGetBoundsWithOptions(hl, .useGlyphPathBounds)
    let hy: CGFloat = 4
    let mp = clamp((t - marker.0) / (marker.1 - marker.0)); let me = 1 - pow(1 - mp, 3)
    if me > 0 {
        let mw = (hb.width + 36) * me
        ctx.setFillColor(CGColor(red: 1.0, green: 0.86, blue: 0.2, alpha: 0.75))
        ctx.fill(CGRect(x: hb.width / 2 + 18 - mw, y: hy - hb.height * 0.5, width: mw, height: hb.height * 0.62))
    }
    ctx.textPosition = CGPoint(x: -hb.midX, y: hy - hb.midY)
    CTLineDraw(hl, ctx)
    // article body placeholders
    ctx.setFillColor(CGColor(gray: 0.86, alpha: 1))
    for (k, lw) in [CGFloat(700), 560].enumerated() {
        let y = -h / 2 + 96 - CGFloat(k) * 40
        ctx.addPath(CGPath(roundedRect: CGRect(x: w / 2 - 50 - lw, y: y, width: lw, height: 20), cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.fillPath()
    }
    ctx.restoreGState()
}
func makeLine(_ s: String, size: CGFloat, weight: Int, color: CGColor) -> CTLine {
    let f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(baseDesc, 0x77676874 as CFNumber, CGFloat(weight)), size, nil)
    let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): f,
                                                 NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
    return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
}
func drawText(_ ctx: CGContext, _ s: String, size: CGFloat, weight: Int, color: CGColor, center: CGPoint) {
    let ln = makeLine(s, size: size, weight: weight, color: color)
    let b = CTLineGetBoundsWithOptions(ln, .useGlyphPathBounds)
    ctx.textPosition = CGPoint(x: center.x - b.midX, y: center.y - b.midY)
    CTLineDraw(ln, ctx)
}

CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let baseDesc = (CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as! [CTFontDescriptor])[0]
func font(_ size: CGFloat) -> CTFont {
    CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(baseDesc, 0x77676874 as CFNumber, 900), size, nil)
}
func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
func expoOut(_ p: CGFloat) -> CGFloat { let x = clamp(p); return x >= 1 ? 1 : 1 - pow(2, -10 * x) }
func power2Out(_ p: CGFloat) -> CGFloat { let x = clamp(p); return 1 - (1 - x) * (1 - x) }
func power4In(_ p: CGFloat) -> CGFloat { let x = clamp(p); return x * x * x * x }

// deterministic particles
struct RNG { var s: UInt64; mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 100000) / 100000 } }
struct Particle { let x, y, vx, vy, r, life: CGFloat; let spark: Bool }
func burst(_ line: Line, seed: UInt64, width: CGFloat) -> [Particle] {
    var g = RNG(s: seed), out: [Particle] = []
    let baseY = H - line.centerY - line.size * 0.42            // bottom edge of the line (CG coords)
    for _ in 0..<28 {                                            // white dust from the bottom edge
        let x = W / 2 + (g.next() - 0.5) * width
        out.append(Particle(x: x, y: baseY + g.next() * 10, vx: (x - W / 2) / width * 260 + (g.next() - 0.5) * 120,
                            vy: 80 + g.next() * 260, r: 3 + g.next() * 7, life: 0.55 + g.next() * 0.35, spark: false))
    }
    for k in 0..<18 {                                            // amber sparks from both ends and below
        let side: CGFloat = k % 2 == 0 ? -1 : 1
        let a = (side < 0 ? CGFloat.pi : 0) + (g.next() - 0.5) * 1.4 + (k % 3 == 0 ? -side * 0.6 : 0)
        let sp = 650 + g.next() * 550
        out.append(Particle(x: W / 2 + side * width / 2 * (0.7 + 0.3 * g.next()), y: H - line.centerY + (g.next() - 0.5) * line.size * 0.6,
                            vx: cos(a) * sp, vy: sin(a) * sp, r: 4, life: 0.28 + g.next() * 0.18, spark: true))
    }
    return out
}

func lineCT(_ l: Line) -> (CTLine, CGRect) {
    let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font(l.size),
                                                 NSAttributedString.Key(kCTForegroundColorAttributeName as String): l.color,
                                                 NSAttributedString.Key(kCTKernAttributeName as String): -0.5 * cqw * l.size / 156]
    let ln = CTLineCreateWithAttributedString(NSAttributedString(string: l.text, attributes: attrs))
    return (ln, CTLineGetBoundsWithOptions(ln, .useGlyphPathBounds))
}
let laid = lines.map { lineCT($0) }
let bursts = lines.enumerated().map { (i, l) in burst(l, seed: UInt64(1234 + i * 77), width: laid[i].1.width) }

let n = Int(((T1 - T0) * FPS).rounded())
for f in 0...n {
    let t = T0 + CGFloat(f) / FPS
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))

    // stage shake: three 1/30 s steps after each landing (CSS y is down, CG y is up)
    var sx: CGFloat = 0, sy: CGFloat = 0
    for l in lines {
        let d = t - l.impact
        let k1 = CGPoint(x: 0.55 * cqw, y: 0.3 * cqh), k2 = CGPoint(x: -0.38 * cqw, y: -0.2 * cqh)
        if d >= 0 && d < SHAKE { let p = power2Out(d / SHAKE); sx += k1.x * p; sy += k1.y * p }
        else if d >= SHAKE && d < 2 * SHAKE { let p = power2Out((d - SHAKE) / SHAKE); sx += k1.x + (k2.x - k1.x) * p; sy += k1.y + (k2.y - k1.y) * p }
        else if d >= 2 * SHAKE && d < 3 * SHAKE { let p = power2Out((d - 2 * SHAKE) / SHAKE); sx += k2.x * (1 - p); sy += k2.y * (1 - p) }
    }
    drawArticle(ctx, t)
    ctx.translateBy(x: sx, y: sy)

    for (i, l) in lines.enumerated() {
        let start = l.impact - LAND
        if t < start { continue }
        let p = (t - start) / LAND
        let scale = 1.6 - 0.6 * expoOut(p)
        let alpha = expoOut(p)
        // soft drift while holding, then the whip upward
        let hold = max(0.001, l.outStart - l.impact)
        let drift = (t > l.impact && t < l.outStart) ? 0.55 * cqh * sin(.pi * (t - l.impact) / hold) : 0
        let whip = 120 * cqh * power4In((t - l.outStart) / OUT)
        let (ln, b) = laid[i]
        let cy = H - l.centerY + drift + whip
        if cy - b.height > H + 50 { continue }
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: W / 2, y: cy); ctx.scaleBy(x: scale, y: scale)
        ctx.setShadow(offset: CGSize(width: 0, height: -1.2 * cqh), blur: 4.5 * cqh, color: CGColor(gray: 0, alpha: 0.52))
        ctx.textPosition = CGPoint(x: -b.midX, y: -b.midY)
        CTLineDraw(ln, ctx)
        ctx.restoreGState()
    }

    // dust + sparks (not shaken with the stage)
    ctx.translateBy(x: -sx, y: -sy)
    for (i, l) in lines.enumerated() {
        for q in bursts[i] {
            let a = t - l.impact
            if a < 0 || a > q.life { continue }
            let life = a / q.life
            let drag = (1 - exp(-3.2 * a)) / 3.2                     // eases the travel out
            let x = q.x + q.vx * drag, y = q.y + q.vy * drag - (q.spark ? 220 * a * a : -40 * a * a)
            if q.spark {
                let len: CGFloat = 0.035
                ctx.setStrokeColor(AMBER.copy(alpha: 1 - life)!); ctx.setLineWidth(5 * (1 - 0.5 * life)); ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x - q.vx * len * exp(-3.2 * a), y: y - q.vy * len * exp(-3.2 * a)))
                ctx.strokePath()
            } else {
                let r = q.r * (1 + 0.8 * life)
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.75 * (1 - life)))
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(String(format: "h%04d.png", f)) as CFURL,
                                               UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
}
print("rendered \(n + 1) frames from \(T0)s")
