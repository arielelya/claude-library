// Animated opening overlay: green headline (word by word) at the top, a red X drawn over it,
// and the follow-up line (word by word) at the bottom. Writes transparent 1080x1920 PNG frames.
// usage: opening <font.ttf> <params.json> <out_dir>
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let fontURL = URL(fileURLWithPath: args[1])
let P = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [String: Any]
let outDir = URL(fileURLWithPath: args[3])
let W = 1080, H = 1920

CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let baseDesc = (CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as! [CTFontDescriptor])[0]
func font(_ size: CGFloat, _ weight: Int) -> CTFont {
    CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(baseDesc, 0x77676874 as CFNumber, CGFloat(weight)), size, nil)
}

let alignPtr = UnsafeMutablePointer<CTTextAlignment>.allocate(capacity: 1); alignPtr.initialize(to: .center)
let dirPtr = UnsafeMutablePointer<CTWritingDirection>.allocate(capacity: 1); dirPtr.initialize(to: .rightToLeft)
let paraStyle: CTParagraphStyle = {
    let s = [CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: alignPtr),
             CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: dirPtr)]
    return CTParagraphStyleCreate(s, s.count)
}()

func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
func easeOut(_ p: CGFloat) -> CGFloat { 1 - pow(1 - clamp(p), 3) }
func num(_ d: [String: Any], _ k: String) -> CGFloat { CGFloat((d[k] as! NSNumber).doubleValue) }
func nums(_ d: [String: Any], _ k: String) -> [CGFloat] { (d[k] as! [NSNumber]).map { CGFloat($0.doubleValue) } }

/// word ranges in reading order (split on space / newline)
func wordRanges(_ text: String) -> [NSRange] {
    let ns = text as NSString
    var out: [NSRange] = [], i = 0
    func sep(_ j: Int) -> Bool { let c = ns.character(at: j); return c == 32 || c == 10 }
    while i < ns.length {
        while i < ns.length, sep(i) { i += 1 }
        let s = i
        while i < ns.length, !sep(i) { i += 1 }
        if i > s { out.append(NSRange(location: s, length: i - s)) }
    }
    return out
}

/// text block with per-word alpha; returns the frame and its bounding rect (CG coordinates)
func block(_ text: String, f: CTFont, fill: [CGFloat], alphas: [CGFloat], stroke: CGFloat?, centerY: CGFloat) -> (CTFrame, CGRect) {
    var attrs: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): f,
                                                 NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paraStyle]
    let colorKey = NSAttributedString.Key((stroke != nil ? kCTStrokeColorAttributeName : kCTForegroundColorAttributeName) as String)
    if let s = stroke { attrs[NSAttributedString.Key(kCTStrokeWidthAttributeName as String)] = s * 2 / CTFontGetSize(f) * 100 }
    let str = NSMutableAttributedString(string: text, attributes: attrs)
    for (k, r) in wordRanges(text).enumerated() {
        let a = k < alphas.count ? alphas[k] : 0
        let c = stroke != nil ? CGColor(gray: 0, alpha: a) : CGColor(red: fill[0], green: fill[1], blue: fill[2], alpha: a)
        str.addAttribute(colorKey, value: c, range: r)
    }
    let setter = CTFramesetterCreateWithAttributedString(str)
    let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: 1000, height: 1200), nil)
    let h = ceil(size.height) + 20
    let rect = CGRect(x: 40, y: CGFloat(H) - centerY - h / 2, width: 1000, height: h)
    let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: rect, transform: nil), nil)
    // tight bounds of the drawn lines
    let lines = CTFrameGetLines(frame) as! [CTLine]
    var origins = [CGPoint](repeating: .zero, count: lines.count)
    CTFrameGetLineOrigins(frame, CFRange(), &origins)
    var bounds = CGRect.null
    for (ln, o) in zip(lines, origins) {
        let b = CTLineGetBoundsWithOptions(ln, .useGlyphPathBounds)
        bounds = bounds.union(b.offsetBy(dx: rect.minX + o.x, dy: rect.minY + o.y))
    }
    return (frame, bounds)
}

let fps = num(P, "fps"), nFrames = Int(num(P, "frames"))
let top = P["top"] as! [String: Any], bot = P["bottom"] as! [String: Any]
let xP = P["x"] as! [String: Any], dimP = P["dim"] as! [String: Any], fadeP = P["fade_out"] as! [String: Any]
let topText = top["text"] as! String, botText = bot["text"] as! String
let topFont = font(num(top, "size"), 850), botFont = font(num(bot, "size"), 900)
let topOn = nums(top, "onsets"), botOn = nums(bot, "onsets")
let green = nums(top, "fill"), white: [CGFloat] = [1, 1, 1], red = nums(xP, "color")
let appear: CGFloat = 0.09

for n in 0..<nFrames {
    let t = CGFloat(n) / fps
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    ctx.setAlpha(1 - clamp((t - num(fadeP, "start")) / (num(fadeP, "end") - num(fadeP, "start"))))
    ctx.setLineJoin(.round)

    // top headline (green), dims after the X lands
    let dim = 1 - (1 - num(dimP, "to")) * easeOut((t - num(dimP, "start")) / num(dimP, "dur"))
    // whole headline slams in at once: appears oversized and settles to full size
    let slam = num(top, "slam_at")
    let ta = topOn.map { _ in clamp((t - slam) / 0.05) * dim }
    let (tf1, tBounds) = block(topText, f: topFont, fill: green, alphas: ta, stroke: num(top, "stroke"), centerY: num(top, "center_y"))
    let (tf2, _) = block(topText, f: topFont, fill: green, alphas: ta, stroke: nil, centerY: num(top, "center_y"))
    let sc = 1 + 0.35 * (1 - easeOut((t - slam) / 0.2))
    ctx.saveGState()
    ctx.translateBy(x: tBounds.midX, y: tBounds.midY); ctx.scaleBy(x: sc, y: sc); ctx.translateBy(x: -tBounds.midX, y: -tBounds.midY)
    // no black outline: green text on a soft dark shadow, like the subtitles
    if num(top, "stroke") > 0 { CTFrameDraw(tf1, ctx) }
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 20, color: CGColor(gray: 0, alpha: 0.7))
    CTFrameDraw(tf2, ctx)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: CGColor(gray: 0, alpha: 0.45))
    CTFrameDraw(tf2, ctx)
    ctx.restoreGState()
    ctx.restoreGState()

    // red X over the headline: two strokes drawn in quick succession
    let box = tBounds.insetBy(dx: -num(xP, "pad"), dy: -num(xP, "pad"))
    let x0 = num(xP, "start"), xd = num(xP, "dur"), xg = num(xP, "gap")
    let strokes: [(CGPoint, CGPoint, CGFloat)] = [
        (CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.minY), easeOut((t - x0) / xd)),
        (CGPoint(x: box.minX, y: box.maxY), CGPoint(x: box.maxX, y: box.minY), easeOut((t - x0 - xg) / xd)),
    ]
    for (a, b, p) in strokes where p > 0 {
        let end = CGPoint(x: a.x + (b.x - a.x) * p, y: a.y + (b.y - a.y) * p)
        // same look as the text: no black outline, a soft dark shadow underneath
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 18, color: CGColor(gray: 0, alpha: 0.6))
        ctx.setStrokeColor(CGColor(red: red[0], green: red[1], blue: red[2], alpha: 1)); ctx.setLineWidth(num(xP, "width"))
        ctx.move(to: a); ctx.addLine(to: end); ctx.strokePath()
        ctx.restoreGState()
    }

    // bottom line, same look as the subtitles
    let ba = botOn.map { clamp((t - $0) / appear) }
    // same look as the subtitles: heavy white text, no outline, soft dark shadow
    let (bf2, _) = block(botText, f: botFont, fill: white, alphas: ba, stroke: nil, centerY: num(bot, "center_y"))
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 16, color: CGColor(gray: 0, alpha: 0.75))
    CTFrameDraw(bf2, ctx)
    ctx.restoreGState()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: CGColor(gray: 0, alpha: 0.45))
    CTFrameDraw(bf2, ctx)
    ctx.restoreGState()

    let img = ctx.makeImage()!
    let url = outDir.appendingPathComponent(String(format: "o%04d.png", n))
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
}
print("rendered \(nFrames) opening frames")
