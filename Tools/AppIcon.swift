// Draws the app icon in code (option 1, "school slate with chalk lines"; the other sketches are kept
// for reference). Regenerate the asset catalog with:
//   swiftc -O Tools/AppIcon.swift -o /tmp/appicon && /tmp/appicon App/Assets.xcassets/AppIcon.appiconset export
import AppKit
func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
}
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
func grad(_ c: [CGColor], _ l: [CGFloat]? = nil) -> CGGradient { CGGradient(colorsSpace: sRGB, colors: c as CFArray, locations: l)! }
struct RNG { var s: UInt64; mutating func next() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(s >> 33) / CGFloat(1 << 31) } }
func squircle(_ r: CGRect) -> CGPath {
    let p = CGMutablePath(); let n: CGFloat = 5
    for i in 0...400 {
        let t = CGFloat(i) / 400 * 2 * .pi, c = cos(t), s = sin(t)
        let pt = CGPoint(x: r.midX + pow(abs(c), 2 / n) * (c < 0 ? -1 : 1) * r.width / 2, y: r.midY + pow(abs(s), 2 / n) * (s < 0 ? -1 : 1) * r.height / 2)
        i == 0 ? p.move(to: pt) : p.addLine(to: pt)
    }
    p.closeSubpath(); return p
}
func rr(_ r: CGRect, _ rad: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil) }
let body = CGRect(x: 100, y: 100, width: 824, height: 824)

func grain(_ ctx: CGContext, _ r: CGRect, _ amount: CGFloat, _ count: Int, seed: UInt64) {
    var g = RNG(s: seed)
    for _ in 0..<count {
        let x = r.minX + g.next() * r.width, y = r.minY + g.next() * r.height, d = 0.8 + g.next() * 1.8
        ctx.setFillColor(g.next() > 0.5 ? hex(0xFFFFFF, amount * g.next()) : hex(0x000000, amount * g.next()))
        ctx.fillEllipse(in: CGRect(x: x, y: y, width: d, height: d))
    }
}
func slateFill(_ ctx: CGContext, _ path: CGPath, _ r: CGRect, top: UInt32 = 0x3E4655, bottom: UInt32 = 0x1E222B, seed: UInt64 = 1) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(grad([hex(top), hex(bottom)]), start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY), options: [])
    grain(ctx, r, 0.07, Int(r.width * r.height / 70), seed: seed)
    ctx.restoreGState()
}
/// Cursive-looking chalk line: a looping trochoid, like handwritten "llll".
func cursive(from p: CGPoint, width: CGFloat, loops: Int, height: CGFloat) -> CGPath {
    let path = CGMutablePath(); let T = CGFloat(loops) * 2 * .pi + .pi * 0.9
    let s = width / (T + 1.6), r: CGFloat = 1.55
    var first = true
    for i in 0...900 {
        let t = 0.2 * .pi + T * CGFloat(i) / 900
        let pt = CGPoint(x: p.x + s * (t + r * sin(t)), y: p.y + height / 2 * cos(t))
        first ? path.move(to: pt) : path.addLine(to: pt); first = false
    }
    return path
}
func chalk(_ ctx: CGContext, _ path: CGPath, width: CGFloat, seed: UInt64) {
    ctx.saveGState()
    ctx.addPath(path); ctx.setLineWidth(width); ctx.setLineCap(.round); ctx.setLineJoin(.round)
    ctx.replacePathWithStrokedPath(); ctx.clip()
    let box = path.boundingBox.insetBy(dx: -width, dy: -width)
    ctx.setFillColor(hex(0xF4F1EA, 0.93)); ctx.fill(box)
    var g = RNG(s: seed)   // chalk texture: the slate shows through in specks
    for _ in 0..<Int(box.width * box.height / 9) {
        let x = box.minX + g.next() * box.width, y = box.minY + g.next() * box.height, d = 1 + g.next() * 2.6
        ctx.setFillColor(hex(0x2A2F38, 0.55 * g.next())); ctx.fillEllipse(in: CGRect(x: x, y: y, width: d, height: d))
    }
    ctx.restoreGState()
}
func chalkStick(_ ctx: CGContext, center: CGPoint, angle: CGFloat, length: CGFloat = 250, thick: CGFloat = 52) {
    ctx.saveGState(); ctx.translateBy(x: center.x, y: center.y); ctx.rotate(by: angle)
    let r = CGRect(x: -length / 2, y: -thick / 2, width: length, height: thick)
    ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 22, color: hex(0x000000, 0.45))
    ctx.addPath(rr(r, thick / 2.4)); ctx.setFillColor(hex(0xF6F3EC)); ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    ctx.saveGState(); ctx.addPath(rr(r, thick / 2.4)); ctx.clip()
    ctx.drawLinearGradient(grad([hex(0xFFFFFF, 0.9), hex(0xE9E4D8, 0.0), hex(0xB9B2A3, 0.6)], [0, 0.45, 1]),
                           start: CGPoint(x: 0, y: r.minY), end: CGPoint(x: 0, y: r.maxY), options: [])
    ctx.restoreGState(); ctx.restoreGState()
}
func shadowed(_ ctx: CGContext, _ path: CGPath, blur: CGFloat, dy: CGFloat, alpha: CGFloat) {
    ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: dy), blur: blur, color: hex(0x000000, alpha))
    ctx.addPath(path); ctx.setFillColor(hex(0x000000)); ctx.fillPath(); ctx.restoreGState()
}
func sheen(_ ctx: CGContext, _ path: CGPath, _ r: CGRect, _ a: CGFloat) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(grad([hex(0xFFFFFF, a), hex(0xFFFFFF, 0)]), start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.minY + r.height * 0.45), options: [])
    ctx.restoreGState()
}

func handLine(_ a: CGPoint, _ length: CGFloat, wobble: CGFloat) -> CGPath {
    let p = CGMutablePath(); p.move(to: a)
    p.addCurve(to: CGPoint(x: a.x + length, y: a.y - wobble * 0.4),
               control1: CGPoint(x: a.x + length * 0.33, y: a.y + wobble), control2: CGPoint(x: a.x + length * 0.66, y: a.y - wobble))
    return p
}
func chalkLines(_ ctx: CGContext, x: CGFloat, y: CGFloat, lengths: [CGFloat], gap: CGFloat, width: CGFloat, seed: UInt64) {
    for (i, l) in lengths.enumerated() {
        chalk(ctx, handLine(CGPoint(x: x, y: y + CGFloat(i) * gap), l, wobble: 5), width: width, seed: seed + UInt64(i))
    }
}
func chalkText(_ ctx: CGContext, _ text: String, at p: CGPoint, size: CGFloat) {
    let font = NSFont(name: "Chalkduster", size: size)!
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 0.95)]))
    ctx.saveGState(); ctx.translateBy(x: p.x, y: p.y); ctx.scaleBy(x: 1, y: -1); ctx.textMatrix = .identity
    CTLineDraw(line, ctx); ctx.restoreGState()
}
enum Mark { case lines, text }
var mark = Mark.lines
// A: school slate, wooden frame, cursive chalk line.
func schoolSlate(_ ctx: CGContext) {
    let shape = squircle(body)
    shadowed(ctx, shape, blur: 30, dy: 12, alpha: 0.4)
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    ctx.drawLinearGradient(grad([hex(0xD49A5E), hex(0x9A5E33)]), start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    var g = RNG(s: 7)   // wood grain
    for i in 0..<70 {
        let y = 100 + CGFloat(i) * 12 + g.next() * 6
        let p = CGMutablePath(); p.move(to: CGPoint(x: 90, y: y))
        for x in stride(from: 90.0, through: 934.0, by: 24) { p.addLine(to: CGPoint(x: x, y: y + sin(x / 90 + CGFloat(i)) * 4)) }
        ctx.addPath(p); ctx.setStrokeColor(hex(0x5A3418, 0.08 + 0.1 * g.next())); ctx.setLineWidth(1 + g.next() * 2.5); ctx.strokePath()
    }
    ctx.restoreGState()
    let inner = CGRect(x: 176, y: 176, width: 672, height: 672), innerPath = rr(inner, 92)
    slateFill(ctx, innerPath, inner, seed: 3)
    // Recess: inner shadow along the top edge.
    ctx.saveGState(); ctx.addPath(innerPath); ctx.clip()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 22, color: hex(0x000000, 0.7))
    let ring = CGMutablePath(); ring.addRect(inner.insetBy(dx: -60, dy: -60)); ring.addPath(innerPath)
    ctx.addPath(ring); ctx.setFillColor(hex(0x000000)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
    switch mark {
    case .lines: chalkLines(ctx, x: 270, y: 380, lengths: [480, 400, 470, 250], gap: 88, width: 34, seed: 11)
    case .text:
        chalkText(ctx, "Aa", at: CGPoint(x: 268, y: 590), size: 300)
        chalk(ctx, handLine(CGPoint(x: 280, y: 690), 440, wobble: 6), width: 22, seed: 12)
    }
    sheen(ctx, shape, body, 0.14)
}
// B: stacked slates on blue.
func stacked(_ ctx: CGContext) {
    let shape = squircle(body)
    shadowed(ctx, shape, blur: 30, dy: 12, alpha: 0.4)
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    ctx.drawLinearGradient(grad([hex(0x5B8CFF), hex(0x2A3BC4)]), start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    let slab = CGRect(x: -270, y: -205, width: 540, height: 410)
    for (i, (dx, dy, a)) in [(-34.0, -70.0, -0.16), (-8.0, -30.0, -0.07), (20.0, 20.0, 0.03)].enumerated() {
        ctx.saveGState(); ctx.translateBy(x: 512 + dx, y: 540 + dy); ctx.rotate(by: a)
        let p = rr(slab, 64)
        shadowed(ctx, p, blur: 34, dy: 18, alpha: 0.45)
        let shade: [UInt32] = i == 2 ? [0x48505F, 0x232832] : [0x394150, 0x1D2129]
        slateFill(ctx, p, slab, top: shade[0], bottom: shade[1], seed: UInt64(20 + i))
        ctx.addPath(p); ctx.setStrokeColor(hex(0xFFFFFF, 0.18)); ctx.setLineWidth(3); ctx.strokePath()
        if i == 2 {
            chalk(ctx, cursive(from: CGPoint(x: -190, y: -40), width: 330, loops: 3, height: 110), width: 20, seed: 31)
            let u = CGMutablePath(); u.move(to: CGPoint(x: -185, y: 95)); u.addLine(to: CGPoint(x: 60, y: 90))
            chalk(ctx, u, width: 18, seed: 32)
        }
        ctx.restoreGState()
    }
    ctx.restoreGState()
    sheen(ctx, shape, body, 0.16)
}
// C: full-bleed slate, chalk stick writing a line.
func chalkWriting(_ ctx: CGContext) {
    let shape = squircle(body)
    shadowed(ctx, shape, blur: 30, dy: 12, alpha: 0.4)
    slateFill(ctx, shape, body, top: 0x434C5D, bottom: 0x1B1F27, seed: 5)
    chalkLines(ctx, x: 230, y: 340, lengths: [470, 390], gap: 100, width: 36, seed: 41)
    chalk(ctx, handLine(CGPoint(x: 230, y: 540), 250, wobble: 4), width: 36, seed: 44)
    // Chalk dust trail under the line
    ctx.saveGState(); ctx.addPath(shape); ctx.clip()
    ctx.drawRadialGradient(grad([hex(0xFFFFFF, 0.06), hex(0xFFFFFF, 0)]), startCenter: CGPoint(x: 460, y: 470), startRadius: 0,
                           endCenter: CGPoint(x: 460, y: 470), endRadius: 330, options: [])
    ctx.restoreGState()
    chalkStick(ctx, center: CGPoint(x: 590, y: 650), angle: -0.95, length: 300, thick: 60)
    sheen(ctx, shape, body, 0.14)
    ctx.addPath(shape); ctx.setStrokeColor(hex(0xFFFFFF, 0.14)); ctx.setLineWidth(3); ctx.strokePath()
}

func render(_ f: (CGContext) -> Void, size: Int) -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024); ctx.translateBy(x: 0, y: 1024); ctx.scaleBy(x: 1, y: -1)
    f(ctx); NSGraphicsContext.restoreGraphicsState()
    let img = NSImage(size: NSSize(width: size, height: size)); img.addRepresentation(rep); return img
}
// Icon Composer layers for macOS 26: the system applies the shape, shadow and glass, so each layer
// is drawn full-bleed on a 1024 canvas with no mask of its own.
func woodLayer(_ ctx: CGContext) {
    let full = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    ctx.drawLinearGradient(grad([hex(0xD49A5E), hex(0x9A5E33)]), start: CGPoint(x: 512, y: 0), end: CGPoint(x: 512, y: 1024), options: [])
    var g = RNG(s: 7)
    for i in 0..<88 {
        let y = CGFloat(i) * 12 + g.next() * 6
        let p = CGMutablePath(); p.move(to: CGPoint(x: -10, y: y))
        for x in stride(from: -10.0, through: 1034.0, by: 24) { p.addLine(to: CGPoint(x: x, y: y + sin(x / 90 + CGFloat(i)) * 4)) }
        ctx.addPath(p); ctx.setStrokeColor(hex(0x5A3418, 0.08 + 0.1 * g.next())); ctx.setLineWidth(1 + g.next() * 2.5); ctx.strokePath()
    }
    _ = full
}
func slateLayer(_ ctx: CGContext) {
    let inner = CGRect(x: 116, y: 116, width: 792, height: 792), innerPath = rr(inner, 120)
    slateFill(ctx, innerPath, inner, seed: 3)
    ctx.saveGState(); ctx.addPath(innerPath); ctx.clip()
    ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 26, color: hex(0x000000, 0.7))
    let ring = CGMutablePath(); ring.addRect(inner.insetBy(dx: -60, dy: -60)); ring.addPath(innerPath)
    ctx.addPath(ring); ctx.setFillColor(hex(0x000000)); ctx.fillPath(using: .evenOdd)
    ctx.restoreGState()
    chalkLines(ctx, x: 222, y: 352, lengths: [580, 485, 570, 300], gap: 108, width: 42, seed: 11)
}
let out = CommandLine.arguments[1]
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "layers" {
    for (name, f) in [("wood", woodLayer), ("slate", slateLayer)] as [(String, (CGContext) -> Void)] {
        let rep = render(f, size: 1024).representations[0] as! NSBitmapImageRep
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
    }
    print("layers"); exit(0)
}
if CommandLine.arguments.count > 2, CommandLine.arguments[2] == "export" {
    mark = .lines
    var images: [[String: String]] = []
    for base in [16, 32, 128, 256, 512] {
        for factor in [1, 2] {
            let px = base * factor, name = "icon_\(base)x\(base)\(factor == 2 ? "@2x" : "").png"
            let rep = render(schoolSlate, size: px).representations[0] as! NSBitmapImageRep
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
            images.append(["idiom": "mac", "size": "\(base)x\(base)", "scale": "\(factor)x", "filename": name])
        }
    }
    let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
    try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(out)/Contents.json"))
    print("exported"); exit(0)
}
let variants: [(String, (CGContext) -> Void)] = [("1. Slate, chalk lines", { mark = .lines; schoolSlate($0) }), ("2. Slate, chalk Aa", { mark = .text; schoolSlate($0) }), ("3. Chalk writing", chalkWriting)]
var imgs: [NSImage] = []
for (i, v) in variants.enumerated() {
    let img = render(v.1, size: 1024); imgs.append(img)
    let rep = img.representations[0] as! NSBitmapImageRep
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(["a", "b", "c"][i]).png"))
}
let W = 1200, H = 560
let strip = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: W, pixelsHigh: H, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: strip)
NSColor(srgbRed: 0.17, green: 0.17, blue: 0.18, alpha: 1).setFill(); NSRect(x: 0, y: H / 2, width: W, height: H / 2).fill()
NSColor(srgbRed: 0.93, green: 0.93, blue: 0.94, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: W, height: H / 2).fill()
for (i, img) in imgs.enumerated() {
    let x = CGFloat(40 + i * 390)
    for y0 in [CGFloat(H / 2 + 50), 50] {
        img.draw(in: NSRect(x: x, y: y0, width: 180, height: 180))
        img.draw(in: NSRect(x: x + 196, y: y0 + 58, width: 64, height: 64))
        img.draw(in: NSRect(x: x + 276, y: y0 + 74, width: 32, height: 32))
        img.draw(in: NSRect(x: x + 324, y: y0 + 82, width: 16, height: 16))
    }
    (variants[i].0 as NSString).draw(at: NSPoint(x: x + 10, y: CGFloat(H / 2 + 14)), withAttributes: [.font: NSFont.systemFont(ofSize: 20, weight: .semibold), .foregroundColor: NSColor.white])
}
NSGraphicsContext.restoreGraphicsState()
try! strip.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/preview.png"))
print("ok")
