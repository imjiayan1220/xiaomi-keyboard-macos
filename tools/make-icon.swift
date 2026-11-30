import AppKit

// 生成图标：以小米官方 logo 为基础（小米橙圆角方块 + 白色 "mi" 字标），
// 下方叠加键帽元素，表明这是"小米键盘"的专用管理工具。
let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let icon = NSImage(size: NSSize(width: S, height: S))
icon.lockFocus()

// 小米官方品牌橙 #FF6900，macOS 圆角方块
let bgRect = NSRect(x: S * 0.08, y: S * 0.08, width: S * 0.84, height: S * 0.84)
let bg = NSBezierPath(roundedRect: bgRect, xRadius: S * 0.19, yRadius: S * 0.19)
let bgGradient = NSGradient(colors: [
    NSColor(calibratedRed: 1.00, green: 0.41, blue: 0.00, alpha: 1),  // #FF6900
    NSColor(calibratedRed: 0.94, green: 0.34, blue: 0.02, alpha: 1),
])!
bgGradient.draw(in: bg, angle: -90)

// 白色 "mi" 字标（小米 logo 核心元素），居中偏上
let mi = "mi" as NSString
let font = NSFont.boldSystemFont(ofSize: S * 0.22)
let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor.white,
    .kern: -S * 0.008,
]
let miSize = mi.size(withAttributes: attrs)
let miX = (S - miSize.width) / 2
let miY = S * 0.50
mi.draw(at: NSPoint(x: miX, y: miY), withAttributes: attrs)

// 键帽元素：mi 字标下方两排白色键帽，表明"键盘"用途
let keyW: CGFloat = S * 0.038
let keyH: CGFloat = S * 0.036
let gap: CGFloat = S * 0.011
let white = NSColor.white
white.setFill()
func drawKeyRow(y: CGFloat, count: Int) {
    let w = CGFloat(count) * keyW + CGFloat(count - 1) * gap
    for i in 0..<count {
        let r = NSRect(x: (S - w) / 2 + CGFloat(i) * (keyW + gap), y: y, width: keyW, height: keyH)
        NSBezierPath(roundedRect: r, xRadius: S * 0.007, yRadius: S * 0.007).fill()
    }
}
// 半透明键帽，避免抢 mi 的视觉焦点
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current?.shouldAntialias = true
white.withAlphaComponent(0.92).setFill()
drawKeyRow(y: S * 0.335, count: 10)
drawKeyRow(y: S * 0.275, count: 10)
NSGraphicsContext.restoreGraphicsState()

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
