import AppKit
// 生成应用图标：深色圆角方块 + 白色键盘符号 + 橙色圆点；输出 iconset 目录
let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let icon = NSImage(size: NSSize(width: S, height: S))
icon.lockFocus()
let bg = NSBezierPath(roundedRect: NSRect(x: S * 0.08, y: S * 0.08, width: S * 0.84, height: S * 0.84), xRadius: S * 0.19, yRadius: S * 0.19)
NSGradient(colors: [NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.31, alpha: 1), NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 1)])!.draw(in: bg, angle: -90)
let cfg = NSImage.SymbolConfiguration(pointSize: S * 0.44, weight: .regular)
let sym = NSImage(systemSymbolName: "keyboard.fill", accessibilityDescription: nil)!.withSymbolConfiguration(cfg)!
let glyph = NSImage(size: sym.size, flipped: false) { r in sym.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true }
glyph.draw(in: NSRect(x: (S - glyph.size.width) / 2, y: (S - glyph.size.height) / 2 + S * 0.02, width: glyph.size.width, height: glyph.size.height))
NSColor(calibratedRed: 1.0, green: 0.52, blue: 0.10, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: S * 0.68, y: S * 0.20, width: S * 0.13, height: S * 0.13)).fill()
icon.unlockFocus()
for (name, px) in [("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64), ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512), ("icon_512x512", 512), ("icon_512x512@2x", 1024)] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    icon.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
