// Disegna l'icona di Verticar: un iPad in verticale con una faccina felice e una freccia di rotazione.
// Uso: swift make_icon.swift <cartella-output.iconset>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Verticar.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)

    // Sfondo: "squircle" stile macOS con gradiente arancio -> rosa
    let bg = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    NSColor.white.setFill(); bg.fill()
    ctx.restoreGState()
    NSGradient(colors: [NSColor(red: 1.00, green: 0.62, blue: 0.25, alpha: 1),
                        NSColor(red: 1.00, green: 0.36, blue: 0.52, alpha: 1),
                        NSColor(red: 0.62, green: 0.32, blue: 0.95, alpha: 1)])!.draw(in: bg, angle: -60)

    // Freccia di rotazione (arco) dietro l'iPad
    let arc = NSBezierPath()
    arc.appendArc(withCenter: NSPoint(x: 512, y: 512), radius: 330, startAngle: 200, endAngle: 330, clockwise: false)
    arc.lineWidth = 34; arc.lineCapStyle = .round
    NSColor.white.withAlphaComponent(0.85).setStroke(); arc.stroke()
    // punta della freccia (alla fine dell'arco, 330°)
    let a = 330.0 * .pi / 180, tip = NSPoint(x: 512 + 330 * cos(a), y: 512 + 330 * sin(a))
    let head = NSBezierPath()
    head.move(to: NSPoint(x: tip.x + 46, y: tip.y + 40))
    head.line(to: NSPoint(x: tip.x + 20, y: tip.y - 62))
    head.line(to: NSPoint(x: tip.x - 70, y: tip.y - 2))
    head.close()
    NSColor.white.withAlphaComponent(0.85).setFill(); head.fill()

    // iPad in verticale, leggermente inclinato
    ctx.saveGState()
    ctx.translateBy(x: 512, y: 520); ctx.rotate(by: -8 * .pi / 180); ctx.translateBy(x: -512, y: -520)
    let body = NSBezierPath(roundedRect: NSRect(x: 352, y: 270, width: 320, height: 470), xRadius: 46, yRadius: 46)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor(white: 0.12, alpha: 1).setFill(); body.fill()
    ctx.restoreGState()
    let screen = NSBezierPath(roundedRect: NSRect(x: 374, y: 292, width: 276, height: 426), xRadius: 28, yRadius: 28)
    NSGradient(colors: [NSColor(red: 0.75, green: 0.95, blue: 1.0, alpha: 1),
                        NSColor(red: 0.45, green: 0.78, blue: 1.0, alpha: 1)])!.draw(in: screen, angle: -90)

    // Faccina felice
    NSColor(white: 0.12, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 445, y: 540, width: 40, height: 52)).fill()
    NSBezierPath(ovalIn: NSRect(x: 540, y: 540, width: 40, height: 52)).fill()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: 458, y: 568, width: 14, height: 14)).fill()
    NSBezierPath(ovalIn: NSRect(x: 553, y: 568, width: 14, height: 14)).fill()
    let smile = NSBezierPath()
    smile.appendArc(withCenter: NSPoint(x: 512, y: 500), radius: 62, startAngle: 200, endAngle: 340, clockwise: false)
    smile.lineWidth = 18; smile.lineCapStyle = .round
    NSColor(white: 0.12, alpha: 1).setStroke(); smile.stroke()
    // guance
    NSColor(red: 1.0, green: 0.45, blue: 0.55, alpha: 0.55).setFill()
    NSBezierPath(ovalIn: NSRect(x: 412, y: 480, width: 46, height: 28)).fill()
    NSBezierPath(ovalIn: NSRect(x: 566, y: 480, width: 46, height: 28)).fill()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
