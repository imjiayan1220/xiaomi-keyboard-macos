import AppKit

// 图标设计：小米橙圆角方块底 + 带倾斜透视的键盘 + 键盘上 "mi" 字标。
// 键盘参考小米 K 系列：深灰键帽 + 橙色 ESC 键。用 CoreGraphics 等距变换实现倾斜。
let out = CommandLine.arguments[1]
let S: CGFloat = 1024

func render(px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    let g = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let k: CGFloat = CGFloat(px) / S

    // ---- 橙色圆角方块背景（macOS 图标规范）----
    let bgRect = CGRect(x: S * 0.06 * k, y: S * 0.06 * k, width: S * 0.88 * k, height: S * 0.88 * k)
    let bgPath = CGMutablePath()
    bgPath.addRoundedRect(in: bgRect, cornerWidth: S * 0.20 * k, cornerHeight: S * 0.20 * k)
    g.addPath(bgPath)
    g.setFillColor(CGColor(red: 1.0, green: 0.41, blue: 0.0, alpha: 1))  // #FF6900
    g.fillPath()

    // ---- 倾斜键盘：等距变换 ----
    g.saveGState()
    let kw = S * 0.75 * k, kh = S * 0.49 * k
    g.translateBy(x: S * 0.50 * k, y: S * 0.49 * k)
    g.concatenate(CGAffineTransform(a: 1.0, b: -0.26, c: -0.16, d: 0.74, tx: 0, ty: 0))
    g.translateBy(x: -kw / 2, y: -kh / 2)

    // 键盘底座（深灰圆角，带厚度）
    let base = CGMutablePath()
    base.addRoundedRect(in: CGRect(x: 0, y: 0, width: kw, height: kh),
                        cornerWidth: S * 0.045 * k, cornerHeight: S * 0.045 * k)
    g.addPath(base)
    g.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 1))
    g.fillPath()

    // 键帽：5 行 × 14 列，ESC 橙色
    let gap = S * 0.010 * k
    let cols = 14, rows = 5
    let areaTop = kh * 0.16
    let areaH = kh * 0.72
    let colW = (kw * 0.90) / CGFloat(cols)
    let rowH = areaH / CGFloat(rows)
    let sx = kw * 0.05
    let sy = kh * 0.05

    for r in 0..<rows {
        for c in 0..<cols {
            if r == rows - 1 && c >= 4 && c <= 8 { continue }  // 空格键位置留空
            let x = sx + CGFloat(c) * colW
            let y = areaTop + CGFloat(r) * rowH + sy
            let kr = CGRect(x: x + gap * 0.3, y: y + gap * 0.3,
                            width: colW - gap * 0.6, height: rowH - gap * 0.6)
            let kp = CGMutablePath()
            kp.addRoundedRect(in: kr, cornerWidth: S * 0.006 * k, cornerHeight: S * 0.006 * k)
            g.addPath(kp)
            if r == 0 && c == 0 {
                g.setFillColor(CGColor(red: 1.0, green: 0.30, blue: 0.08, alpha: 1))  // ESC 橙
            } else {
                g.setFillColor(CGColor(red: 0.31, green: 0.33, blue: 0.37, alpha: 1))
            }
            g.fillPath()
        }
    }
    // 空格键
    let spX = sx + 4 * colW
    let spW = 5 * colW
    let spY = areaTop + CGFloat(rows - 1) * rowH + sy
    let spPath = CGMutablePath()
    spPath.addRoundedRect(in: CGRect(x: spX + gap * 0.3, y: spY + gap * 0.3,
                                     width: spW - gap * 0.6, height: rowH - gap * 0.6),
                          cornerWidth: S * 0.006 * k, cornerHeight: S * 0.006 * k)
    g.addPath(spPath)
    g.setFillColor(CGColor(red: 0.31, green: 0.33, blue: 0.37, alpha: 1))
    g.fillPath()

    // "mi" 字标：用 CoreText 在 cgContext 上绘制（NSString.draw 在 CG 坐标系无效）
    let fontSize = S * 0.17 * k
    let font = NSFont.boldSystemFont(ofSize: fontSize)
    let attrStr = NSAttributedString(string: "mi", attributes: [
        .font: font,
        .foregroundColor: NSColor.white,
    ])
    let line = CTLineCreateWithAttributedString(attrStr as CFAttributedString)
    let lineW = CTLineGetTypographicBounds(line, nil, nil, nil)
    g.textPosition = CGPoint(x: (kw - CGFloat(lineW)) / 2, y: kh * 0.36)
    CTLineDraw(line, g)

    g.restoreGState()
    return rep
}

for (name, px) in [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
] {
    let rep = render(px: px)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
}
