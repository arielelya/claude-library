// Full-screen Shilman Finance animation: "price includes expectations" pie chart.
// usage: pie <font.ttf> <out_dir>   -> 1080x1920 PNG frames p0000.png ... (alpha only for the fade in/out)
// Times are seconds on the edit timeline (before the 1.1x speed-up).
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let fontURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
let W: CGFloat = 1080, H: CGFloat = 1920, FPS: CGFloat = 60

// ---- timing (edit timeline) ----
let T0: CGFloat = 17.52          // first frame (start of the transition into the section)
let T1: CGFloat = 26.16          // last frame
let fadeIn: (CGFloat, CGFloat) = (17.52, 17.72), fadeOut: (CGFloat, CGFloat) = (25.96, 26.16)
let pieDraw: (CGFloat, CGFloat) = (17.72, 18.55)     // "אז למה זה קורה?" - pie draws in
let sliceGrow: (CGFloat, CGFloat) = (21.25, 21.85)   // "הציפיות" - orange slice fills in
let breakOff: CGFloat = 24.45    // "בתוך המחיר" - slice breaks away
let dropOut: CGFloat = 24.95     // slice falls out of the frame
let relabel: CGFloat = 25.10     // title becomes "מחיר בלי הציפיות"
let share: CGFloat = 0.30        // illustrative size of the expectations slice

// ---- brand ----
func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}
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

let NAVY = hlgColor(0x0E354F), ORANGE = hlgColor(0xF37021), WHITE = rgb(0xFFFFFF)

CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let baseDesc = (CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as! [CTFontDescriptor])[0]
func font(_ size: CGFloat, _ weight: Int) -> CTFont {
    CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(baseDesc, 0x77676874 as CFNumber, CGFloat(weight)), size, nil)
}

func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
func prog(_ t: CGFloat, _ r: (CGFloat, CGFloat)) -> CGFloat { clamp((t - r.0) / (r.1 - r.0)) }
func easeOut(_ p: CGFloat) -> CGFloat { 1 - pow(1 - clamp(p), 3) }
func easeInOut(_ p: CGFloat) -> CGFloat { let x = clamp(p); return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
func easeIn(_ p: CGFloat) -> CGFloat { let x = clamp(p); return x * x * x }

/// centered single-line text; y is from the top of the frame
func text(_ ctx: CGContext, _ s: String, size: CGFloat, weight: Int, color: CGColor, x: CGFloat = W / 2, y: CGFloat, alpha: CGFloat = 1) {
    if alpha <= 0 { return }
    let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font(size, weight),
                                                 NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.copy(alpha: color.alpha * alpha)!]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
    let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.textPosition = CGPoint(x: x - b.midX, y: H - y - b.midY)
    CTLineDraw(line, ctx)
}

/// sector from the top (12 o'clock) going clockwise, fractions of a full turn
func sector(_ c: CGPoint, _ r: CGFloat, from a: CGFloat, to b: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: c)
    p.addArc(center: c, radius: r, startAngle: .pi / 2 - 2 * .pi * a, endAngle: .pi / 2 - 2 * .pi * b, clockwise: true)
    p.closeSubpath()
    return p
}

let center = CGPoint(x: W / 2, y: H - 780), R: CGFloat = 300
let n = Int(((T1 - T0) * FPS).rounded())

for f in 0...n {
    let t = T0 + CGFloat(f) / FPS
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    ctx.setAlpha(easeInOut(prog(t, fadeIn)) * (1 - easeInOut(prog(t, fadeOut))))
    ctx.setFillColor(NAVY); ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    // subtle ring behind the pie
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.08)); ctx.setLineWidth(2)
    ctx.addEllipse(in: CGRect(x: center.x - R - 28, y: center.y - R - 28, width: 2 * (R + 28), height: 2 * (R + 28))); ctx.strokePath()

    let draw = easeInOut(prog(t, pieDraw))
    let grow = easeOut(prog(t, sliceGrow)) * share          // how much of the pie is orange
    // white = the price that is not expectations
    if draw > 0 {
        let whiteFrom = grow
        let whiteTo = max(whiteFrom, draw)
        if whiteTo > whiteFrom {
            ctx.addPath(sector(center, R, from: whiteFrom, to: whiteTo)); ctx.setFillColor(WHITE); ctx.fillPath()
        }
    }
    // orange = expectations; breaks off along its bisector, then falls away
    if grow > 0 {
        let mid = grow / 2
        let ang = CGFloat.pi / 2 - 2 * .pi * mid
        let pop = 60 * easeOut((t - breakOff) / 0.35)
        let fall = easeIn((t - dropOut) / 0.55)
        let off = CGPoint(x: cos(ang) * pop + 120 * fall, y: sin(ang) * pop - 900 * fall)
        let a = 1 - clamp((t - dropOut - 0.25) / 0.3)
        if a > 0 {
            ctx.saveGState()
            ctx.setAlpha(a)
            ctx.translateBy(x: center.x + off.x, y: center.y + off.y)
            ctx.rotate(by: -0.35 * fall)
            ctx.translateBy(x: -center.x, y: -center.y)
            ctx.addPath(sector(center, R, from: 0, to: grow)); ctx.setFillColor(ORANGE); ctx.fillPath()
            // slice label
            let lr = R * 0.62
            let lp = CGPoint(x: center.x + cos(ang) * lr, y: center.y + sin(ang) * lr)
            text(ctx, "ציפיות", size: 54, weight: 800, color: NAVY, x: lp.x, y: H - lp.y, alpha: clamp((t - sliceGrow.0 - 0.3) / 0.25))
            ctx.restoreGState()
        }
    }
    // a thin navy line separates the slice from the rest while they are together
    if grow > 0 && t < breakOff + 0.1 {
        for e in [CGFloat(0), grow] {
            let ang = CGFloat.pi / 2 - 2 * .pi * e
            ctx.setStrokeColor(NAVY); ctx.setLineWidth(6)
            ctx.move(to: center); ctx.addLine(to: CGPoint(x: center.x + cos(ang) * (R + 2), y: center.y + sin(ang) * (R + 2))); ctx.strokePath()
        }
    }

    // titles above the pie: "מחיר המניה" -> "מחיר בלי הציפיות"
    let titleIn = easeOut(prog(t, (pieDraw.0 + 0.1, pieDraw.0 + 0.45)))
    let swap = easeInOut(prog(t, (relabel, relabel + 0.3)))
    text(ctx, "מחיר המניה", size: 84, weight: 850, color: WHITE, y: 330 + 20 * (1 - titleIn), alpha: titleIn * (1 - swap))
    text(ctx, "מחיר בלי הציפיות", size: 84, weight: 850, color: WHITE, y: 330 + 20 * (1 - swap), alpha: swap)
    // orange underline accent
    let ul = titleIn * 220
    ctx.setStrokeColor(ORANGE); ctx.setLineWidth(8); ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: W / 2 - ul / 2, y: H - 395)); ctx.addLine(to: CGPoint(x: W / 2 + ul / 2, y: H - 395)); ctx.strokePath()

    // footnote: the size of the slice is illustrative
    text(ctx, "להמחשה בלבד", size: 34, weight: 400, color: rgb(0xFFFFFF, 0.6), y: 1150, alpha: titleIn)

    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(String(format: "p%04d.png", f)) as CFURL,
                                               UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
}
print("rendered \(n + 1) frames from \(T0)s")
