// Small top-of-screen animation for "אלא האם הדוח ניצח את הציפיות של השוק":
// a navy card with a dashed "ציפיות" line; an orange "הדוח" bar rises past it; a check mark pops.
// usage: beat <font.ttf> <out_dir>  -> transparent 1080x1920 PNG frames b0000.png ... (from T0)
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let fontURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
let W: CGFloat = 1080, H: CGFloat = 1920, FPS: CGFloat = 60

// timing on the edit timeline (before the 1.1x speed-up)
let T0: CGFloat = 35.20, T1: CGFloat = 37.65
let cardIn: (CGFloat, CGFloat) = (35.25, 35.60)     // "הדוח"
let barGrow: (CGFloat, CGFloat) = (35.42, 36.05)    // rises and crosses the line around "ניצח"
let checkPop: (CGFloat, CGFloat) = (36.02, 36.32)
let sparks: (CGFloat, CGFloat) = (36.08, 36.55)
let cardOut: (CGFloat, CGFloat) = (37.35, 37.60)    // after "השוק"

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
func easeOutBack(_ p: CGFloat) -> CGFloat { let c1: CGFloat = 1.7, c3 = c1 + 1; let x = clamp(p) - 1; return 1 + c3 * x * x * x + c1 * x * x }

/// text centred on (x, y) in CG coordinates
func text(_ ctx: CGContext, _ s: String, size: CGFloat, weight: Int, color: CGColor, at p: CGPoint) {
    let attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font(size, weight),
                                                 NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
    let b = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.textPosition = CGPoint(x: p.x - b.midX, y: p.y - b.midY)
    CTLineDraw(line, ctx)
}

// card geometry (CG coordinates, origin bottom-left)
let cardW: CGFloat = 600, cardH: CGFloat = 330
let cardC = CGPoint(x: W / 2, y: H - 330)
let card = CGRect(x: cardC.x - cardW / 2, y: cardC.y - cardH / 2, width: cardW, height: cardH)
let baseY = card.minY + 78                 // bar baseline (labels sit below it)
let chartTop = card.maxY - 40
let lineY = baseY + (chartTop - baseY) * 0.58   // the expectations line
let barW: CGFloat = 120
let barX = card.minX + 150                 // bar on the left half, label of the line on the right
let barMaxTop = baseY + (chartTop - baseY) * 0.92

let n = Int(((T1 - T0) * FPS).rounded())
for f in 0...n {
    let t = T0 + CGFloat(f) / FPS
    let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    let pin = prog(t, cardIn), pout = prog(t, cardOut)
    let alpha = clamp(pin * 2) * (1 - pout)
    if alpha > 0 {
        let scale = (0.82 + 0.18 * easeOutBack(pin)) * (1 - 0.06 * pout)
        ctx.setAlpha(alpha)
        ctx.translateBy(x: cardC.x, y: cardC.y); ctx.scaleBy(x: scale, y: scale); ctx.translateBy(x: -cardC.x, y: -cardC.y)

        // card
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 40, cornerHeight: 40, transform: nil))
        ctx.setFillColor(hlgColor(0x0E354F, 0.94)); ctx.fillPath()
        ctx.addPath(CGPath(roundedRect: card.insetBy(dx: 1, dy: 1), cornerWidth: 40, cornerHeight: 40, transform: nil))
        ctx.setStrokeColor(rgb(0xFFFFFF, 0.16)); ctx.setLineWidth(2); ctx.strokePath()

        // baseline
        ctx.setStrokeColor(rgb(0xFFFFFF, 0.35)); ctx.setLineWidth(3)
        ctx.move(to: CGPoint(x: card.minX + 50, y: baseY)); ctx.addLine(to: CGPoint(x: card.maxX - 50, y: baseY)); ctx.strokePath()

        // bar ("הדוח") rising past the line
        let g = easeOut(prog(t, barGrow))
        let barTop = baseY + (barMaxTop - baseY) * g
        if g > 0 {
            let bar = CGRect(x: barX, y: baseY, width: barW, height: barTop - baseY)
            ctx.addPath(CGPath(roundedRect: bar, cornerWidth: min(14, bar.height / 2), cornerHeight: min(14, bar.height / 2), transform: nil))
            ctx.setFillColor(ORANGE); ctx.fillPath()
        }
        text(ctx, "הדוח", size: 40, weight: 800, color: WHITE, at: CGPoint(x: barX + barW / 2, y: baseY - 36))

        // dashed expectations line (drawn over the bar so the crossing is visible)
        let crossed = barTop > lineY
        ctx.setStrokeColor(crossed ? rgb(0xFFFFFF, 1) : rgb(0xFFFFFF, 0.85)); ctx.setLineWidth(5)
        ctx.setLineDash(phase: 0, lengths: [18, 12])
        ctx.move(to: CGPoint(x: card.minX + 50, y: lineY)); ctx.addLine(to: CGPoint(x: card.maxX - 50, y: lineY)); ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
        text(ctx, "ציפיות", size: 40, weight: 700, color: WHITE, at: CGPoint(x: card.maxX - 130, y: lineY + 36))

        // check mark on top of the bar
        let cp = prog(t, checkPop)
        if cp > 0 {
            let c = CGPoint(x: barX + barW / 2, y: barTop + 46)
            let s = easeOutBack(cp)
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y); ctx.scaleBy(x: s, y: s)
            ctx.addEllipse(in: CGRect(x: -34, y: -34, width: 68, height: 68)); ctx.setFillColor(WHITE); ctx.fillPath()
            ctx.setStrokeColor(NAVY); ctx.setLineWidth(9); ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: -15, y: 0)); ctx.addLine(to: CGPoint(x: -4, y: -12)); ctx.addLine(to: CGPoint(x: 17, y: 13)); ctx.strokePath()
            ctx.restoreGState()
            // small orange sparks around it
            let sp = prog(t, sparks)
            if sp > 0 && sp < 1 {
                ctx.setStrokeColor(hlgColor(0xF37021, 1 - sp)); ctx.setLineWidth(6); ctx.setLineCap(.round)
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3 + .pi / 6
                    let r0 = 44 + 26 * easeOut(sp), r1 = r0 + 18
                    ctx.move(to: CGPoint(x: c.x + cos(a) * r0, y: c.y + sin(a) * r0))
                    ctx.addLine(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1)); ctx.strokePath()
                }
            }
        }
    }
    let img = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(String(format: "b%04d.png", f)) as CFURL,
                                               UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
}
print("rendered \(n + 1) frames from \(T0)s")
