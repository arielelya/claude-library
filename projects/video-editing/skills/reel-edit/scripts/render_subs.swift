// Renders subtitle states to transparent 1080x1920 PNGs.
// usage: render_subs <font.ttf> <states.json> <out_dir> [hdr|sdr]   (default hdr = iPhone HLG footage)
// states.json: [{"file": "s0001.png", "text": "..."}]   (empty text -> blank frame)
import Foundation
import CoreText
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let fontURL = URL(fileURLWithPath: args[1])
let states = try! JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: args[2]))) as! [[String: String]]
let outDir = URL(fileURLWithPath: args[3])
let isHDR = args.count < 5 || args[4] != "sdr"

let W = 1080, H = 1920
let fontSize: CGFloat = 90        // bigger and heavier, like the reference reel
let maxTextWidth: CGFloat = 980   // line breaks are decided by the caller ("\n"); this is only a safety limit
let centerY: CGFloat = 1390          // vertical centre of the text block, from the top
let strokePx: CGFloat = 10           // black outline thickness
// HLG video: a mid-light grey lands at "reference white"; pure white would be HDR-peak bright
let fillGray: CGFloat = 1.0       // pure white (requested; 0.78 read as grey)

CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
let descs = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as! [CTFontDescriptor]
let wghtTag = 0x77676874 // 'wght'
let boldDesc = CTFontDescriptorCreateCopyWithVariation(descs[0], wghtTag as CFNumber, 900)
let font = CTFontCreateWithFontDescriptor(boldDesc, fontSize, nil)

// paragraph settings need pointers that stay valid while the style is created
let alignPtr = UnsafeMutablePointer<CTTextAlignment>.allocate(capacity: 1)
alignPtr.initialize(to: .center)
let dirPtr = UnsafeMutablePointer<CTWritingDirection>.allocate(capacity: 1)
dirPtr.initialize(to: .rightToLeft)
let spacingPtr = UnsafeMutablePointer<CGFloat>.allocate(capacity: 1)
spacingPtr.initialize(to: 2)
let paraStyle: CTParagraphStyle = {
    let settings = [
        CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: alignPtr),
        CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: MemoryLayout<CTWritingDirection>.size, value: dirPtr),
        CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: spacingPtr),
    ]
    return CTParagraphStyleCreate(settings, settings.count)
}()
func paragraphStyle() -> CTParagraphStyle { paraStyle }

// words after the first `visible` ones are laid out but drawn fully transparent,
// so the layout of the whole chunk is fixed and words never shift as they appear
// Brand colours are sRGB; the video is HLG / BT.2020. Convert so the colour *displays* as the hex value:
// sRGB -> linear BT.709 -> BT.2020 primaries -> scale SDR white to HLG reference white (75% signal) -> HLG OETF.
func hlgColor(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    if !isHDR {   // regular SDR video: the brand hex is used as is
        return CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                       blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
    }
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

// highlighted words are coloured Shilman Finance blue (#0E354F) -- the word itself, no box.
// Two passes over the same layout: white words (dark shadow), then blue words (soft light glow so
// they stay readable on the dark sweater). Hidden words keep their place, so nothing shifts.
let highlight = hlgColor(0xF37021)  // Shilman Finance orange #F37021 (HDR-adjusted when needed)
var emphasized = Set<Int>()   // word indices (0-based, in the chunk) to highlight

func attributed(_ text: String, emPass: Bool, visible: Int) -> NSAttributedString {
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraphStyle(),
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 0),
    ]
    let colorKey = NSAttributedString.Key(kCTForegroundColorAttributeName as String)
    let s = NSMutableAttributedString(string: text, attributes: attrs)
    let ns = text as NSString
    var count = 0
    var idx = 0
    while idx < ns.length {
        while idx < ns.length, " \n".contains(Character(UnicodeScalar(ns.character(at: idx))!)) { idx += 1 }
        let start = idx
        while idx < ns.length, !" \n".contains(Character(UnicodeScalar(ns.character(at: idx))!)) { idx += 1 }
        if idx > start {
            count += 1
            if count > visible { continue }
            let isEm = emphasized.contains(count - 1)
            if isEm == emPass {
                s.addAttribute(colorKey, value: emPass ? highlight : CGColor(gray: fillGray, alpha: 1),
                               range: NSRange(location: start, length: idx - start))
            }
        }
    }
    return s
}

func frame(for s: NSAttributedString, in ctx: CGContext) -> CTFrame {
    let setter = CTFramesetterCreateWithAttributedString(s)
    let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                            CGSize(width: maxTextWidth, height: 800), nil)
    let h = ceil(size.height) + 20
    // CoreGraphics origin is bottom-left
    let rect = CGRect(x: (CGFloat(W) - maxTextWidth) / 2, y: CGFloat(H) - centerY - h / 2,
                      width: maxTextWidth, height: h)
    return CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: rect, transform: nil), nil)
}

for st in states {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.clear(CGRect(x: 0, y: 0, width: W, height: H))
    let text = st["text"] ?? ""
    let visible = Int(st["visible"] ?? "1000") ?? 1000
    emphasized = Set((st["em"] ?? "").split(separator: ",").compactMap { Int($0) })
    if !text.isEmpty && visible > 0 {
        ctx.setLineJoin(.round)
        ctx.setShouldAntialias(true)
        let white = frame(for: attributed(text, emPass: false, visible: visible), in: ctx)
        let blue = frame(for: attributed(text, emPass: true, visible: visible), in: ctx)
        // white words: soft dark shadow, no outline
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 16, color: CGColor(gray: 0, alpha: 0.75))
        CTFrameDraw(white, ctx)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: CGColor(gray: 0, alpha: 0.45))
        CTFrameDraw(white, ctx)
        ctx.restoreGState()
        // highlighted words: orange, same soft dark shadow as the white words (no light glow)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 16, color: CGColor(gray: 0, alpha: 0.75))
        CTFrameDraw(blue, ctx)
        ctx.restoreGState()
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: CGColor(gray: 0, alpha: 0.45))
        CTFrameDraw(blue, ctx)
        ctx.restoreGState()
    }
    let img = ctx.makeImage()!
    let url = outDir.appendingPathComponent(st["file"]!)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}
print("rendered \(states.count) states")
