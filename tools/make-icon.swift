import AppKit

// 生成小米键盘应用图标：小米橙渐变背景 + 白色键盘 + "MI" 键帽，输出 iconset 目录
let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let icon = NSImage(size: NSSize(width: S, height: S))
icon.lockFocus()

// 背景：小米橙渐变，macOS 标准圆角方块
let bgRect = NSRect(x: S * 0.08, y: S * 0.08, width: S * 0.84, height: S * 0.84)
let bg = NSBezierPath(roundedRect: bgRect, xRadius: S * 0.19, yRadius: S * 0.19)
let bgGradient = NSGradient(colors: [
    NSColor(calibratedRed: 1.00, green: 0.48, blue: 0.10, alpha: 1),  // 亮橙
    NSColor(calibratedRed: 0.92, green: 0.30, blue: 0.04, alpha: 1),  // 深橙
])!
bgGradient.draw(in: bg, angle: -90)

// 键盘面板（白色圆角矩形）
let panelRect = NSRect(x: S * 0.21, y: S * 0.29, width: S * 0.58, height: S * 0.42)
let panel = NSBezierPath(roundedRect: panelRect, xRadius: S * 0.06, yRadius: S * 0.06)
NSColor.white.setFill()
panel.fill()

// 键帽：两行小键 + 一行带 "MI" 的空格键，深灰色保证在白色面板上清晰
let keyColor = NSColor(calibratedRed: 0.16, green: 0.18, blue: 0.22, alpha: 1)
keyColor.setFill()
let keyW: CGFloat = S * 0.052
let keyH: CGFloat = S * 0.052
let gap: CGFloat = S * 0.014
let startX: CGFloat = S * 0.275
let row1Y: CGFloat = S * 0.575
let row2Y: CGFloat = S * 0.480

for row in [row1Y, row2Y] {
    for i in 0..<6 {
        let r = NSRect(x: startX + CGFloat(i) * (keyW + gap), y: row, width: keyW, height: keyH)
        NSBezierPath(roundedRect: r, xRadius: S * 0.010, yRadius: S * 0.010).fill()
    }
}

// 空格键：宽键 + "MI" 字样
let spaceRect = NSRect(x: S * 0.375, y: S * 0.365, width: S * 0.25, height: keyH)
NSBezierPath(roundedRect: spaceRect, xRadius: S * 0.010, yRadius: S * 0.010).fill()
// 两侧小键
for x in [S * 0.275, S * 0.665] {
    let r = NSRect(x: x, y: S * 0.365, width: keyW, height: keyH)
    NSBezierPath(roundedRect: r, xRadius: S * 0.010, yRadius: S * 0.010).fill()
}

// "MI" 文字（小米橙，居中在深灰空格键上）
let mi = "MI" as NSString
let font = NSFont.boldSystemFont(ofSize: S * 0.040)
let attrs: [NSAttributedString.Key: Any] = [
    .font: font,
    .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.48, blue: 0.10, alpha: 1),
]
let textSize = mi.size(withAttributes: attrs)
let tx = spaceRect.midX - textSize.width / 2
let ty = spaceRect.midY - textSize.height / 2 + S * 0.004
mi.draw(at: NSPoint(x: tx, y: ty), withAttributes: attrs)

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
