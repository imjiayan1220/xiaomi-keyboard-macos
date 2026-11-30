import AppKit

// 生成图标：以小米官方 logo 图为基础（银白圆角方块 + 定制 mi 字标），
// 叠加在小米橙背景上，下方加键帽表明"键盘"用途。
let out = CommandLine.arguments[1]
let S: CGFloat = 1024
let icon = NSImage(size: NSSize(width: S, height: S))
icon.lockFocus()

// 小米品牌橙 #FF6900 圆角方块背景
let bgRect = NSRect(x: S * 0.08, y: S * 0.08, width: S * 0.84, height: S * 0.84)
let bg = NSBezierPath(roundedRect: bgRect, xRadius: S * 0.19, yRadius: S * 0.19)
let bgGradient = NSGradient(colors: [
    NSColor(calibratedRed: 1.00, green: 0.41, blue: 0.00, alpha: 1),
    NSColor(calibratedRed: 0.94, green: 0.34, blue: 0.02, alpha: 1),
])!
bgGradient.draw(in: bg, angle: -90)

// ---- 读取真实小米 logo 图（银白圆角方块 + mi 字标），裁掉黑底 ----
let logoPath = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "tools/XiaomiLogo.png"
if let logoImg = NSImage(contentsOfFile: logoPath),
   let tiff = logoImg.tiffRepresentation,
   let rep = NSBitmapImageRep(data: tiff) {
    // logo 方块在图里的边界（实测 x=66..197, y=111..241，坐标系 y 从顶部）
    // CoreGraphics 坐标系原点在左下，故 y = 图片高度 - 底部
    let cropRect = CGRect(x: 68, y: 360 - (113 + 127), width: 128, height: 127)
    if let cg = rep.cgImage, let croppedCG = cg.cropping(to: cropRect) {
        let logo = NSImage(cgImage: croppedCG, size: NSSize(width: 128, height: 127))
        let side = S * 0.44
        let dest = NSRect(x: (S - side) / 2, y: S * 0.47, width: side, height: side)
        // 用圆角矩形裁剪路径把 logo 画出来（圆角外的黑底被裁掉）
        let clip = NSBezierPath(roundedRect: dest, xRadius: side * 0.20, yRadius: side * 0.20)
        NSGraphicsContext.saveGraphicsState()
        clip.addClip()
        logo.draw(in: dest)
        NSGraphicsContext.restoreGraphicsState()
    }
}

// ---- 键帽元素：logo 下方两排白色键帽，表明"键盘"用途 ----
let keyW: CGFloat = S * 0.036
let keyH: CGFloat = S * 0.034
let gap: CGFloat = S * 0.011
NSColor.white.withAlphaComponent(0.95).setFill()
func drawKeyRow(y: CGFloat, count: Int) {
    let w = CGFloat(count) * keyW + CGFloat(count - 1) * gap
    for i in 0..<count {
        let r = NSRect(x: (S - w) / 2 + CGFloat(i) * (keyW + gap), y: y, width: keyW, height: keyH)
        NSBezierPath(roundedRect: r, xRadius: S * 0.007, yRadius: S * 0.007).fill()
    }
}
drawKeyRow(y: S * 0.265, count: 11)
drawKeyRow(y: S * 0.210, count: 11)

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
