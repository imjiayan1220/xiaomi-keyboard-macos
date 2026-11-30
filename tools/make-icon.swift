import AppKit

// 生成图标：以小米官方标准 logo（橙底 + 白色 mi 字标）为基础，
// 在 mi 字标下方叠加一排细键帽，表明"小米键盘"专用工具的设计初衷。
let out = CommandLine.arguments[1]
let logoPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "tools/XiaomiLogo.png"

let S: CGFloat = 1024
let icon = NSImage(size: NSSize(width: S, height: S))
icon.lockFocus()

// 真实小米 logo（447×447，橙底白 mi，圆角方块）铺满画布
if let logo = NSImage(contentsOfFile: logoPath) {
    logo.draw(in: NSRect(x: 0, y: 0, width: S, height: S))
}

// mi 字标下方的细键帽行（表明键盘用途，不遮挡 mi）
// logo 的 mi 字标约位于画布 y=35%~65%，键帽放在 y=80%~86%
let keyW: CGFloat = S * 0.052
let keyH: CGFloat = S * 0.030
let gap: CGFloat = S * 0.014
let count = 8
let totalW = CGFloat(count) * keyW + CGFloat(count - 1) * gap
let startX = (S - totalW) / 2
let keyY = S * 0.805
NSColor.white.withAlphaComponent(0.92).setFill()
for i in 0..<count {
    let r = NSRect(x: startX + CGFloat(i) * (keyW + gap), y: keyY, width: keyW, height: keyH)
    NSBezierPath(roundedRect: r, xRadius: S * 0.006, yRadius: S * 0.006).fill()
}

icon.unlockFocus()

// 输出各尺寸 PNG
for (name, px) in [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
] {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    icon.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
