// 生成应用图标的 1024 像素母版 PNG：深色圆角底上叠三张错开的卡片，
// 最上面一张象牙色卡片印着引号和几行文字，对应应用里可滑动的名言卡堆。
// 用法：swift scripts/make_icon.swift <输出.png>
// 一般不用单独跑：scripts/build_app.sh 发现图标不存在或本文件比现有图标新时会自动调用它。
import AppKit
import CoreText

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("用法: swift scripts/make_icon.swift <输出.png>\n".utf8))
    exit(2)
}

let size = 1024
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let graphics = NSGraphicsContext(bitmapImageRep: rep) else {
    FileHandle.standardError.write(Data("创建画布失败\n".utf8))
    exit(1)
}
NSGraphicsContext.current = graphics
let ctx = graphics.cgContext

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(red: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

// MARK: 底板。macOS 图标规范：1024 画布里放 824 的圆角方块，四周留透明边

let plate = NSRect(x: 100, y: 100, width: 824, height: 824)
let plateShape = NSBezierPath(roundedRect: plate, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let plateShadow = NSShadow()
plateShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
plateShadow.shadowBlurRadius = 28
plateShadow.shadowOffset = NSSize(width: 0, height: -12)
plateShadow.set()
rgb(18, 16, 15).setFill()
plateShape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
plateShape.addClip()
NSGradient(colors: [rgb(52, 46, 40), rgb(24, 21, 19), rgb(11, 10, 9)],
           atLocations: [0, 0.55, 1], colorSpace: .deviceRGB)?
    .draw(in: plate, angle: -90)
// 卡片背后一团暖色的光，让金色卡片不至于贴在纯黑上
NSGradient(colors: [rgb(200, 169, 106, 0.30), rgb(200, 169, 106, 0)])?
    .draw(fromCenter: NSPoint(x: 470, y: 560), radius: 0,
          toCenter: NSPoint(x: 470, y: 560), radius: 430, options: [])

// MARK: 三张卡片

let cardSize = NSSize(width: 404, height: 528)
let cardCenter = NSPoint(x: plate.midX, y: plate.midY - 4)

/// 以卡片中心为原点旋转并平移后绘制一张卡，body 里的坐标以卡片左下角为 (0, 0)。
func drawCard(angle: CGFloat, shift: NSPoint, colors: [NSColor], shadowAlpha: CGFloat,
              body: (NSRect) -> Void = { _ in }) {
    NSGraphicsContext.saveGraphicsState()
    let transform = NSAffineTransform()
    transform.translateX(by: cardCenter.x + shift.x, yBy: cardCenter.y + shift.y)
    transform.rotate(byDegrees: angle)
    transform.translateX(by: -cardSize.width / 2, yBy: -cardSize.height / 2)
    transform.concat()

    let rect = NSRect(origin: .zero, size: cardSize)
    let shape = NSBezierPath(roundedRect: rect, xRadius: 50, yRadius: 50)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(shadowAlpha)
    shadow.shadowBlurRadius = 34
    shadow.shadowOffset = NSSize(width: 0, height: -16)
    shadow.set()
    colors[0].setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGradient(colors: colors)?.draw(in: shape, angle: -90)
    // 顶边一道细高光，卡片才有厚度
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    NSColor.white.withAlphaComponent(0.28).setStroke()
    let edge = NSBezierPath(roundedRect: rect.insetBy(dx: 1.5, dy: 1.5), xRadius: 49, yRadius: 49)
    edge.lineWidth = 3
    edge.stroke()
    NSGraphicsContext.restoreGraphicsState()

    body(rect)
    NSGraphicsContext.restoreGraphicsState()
}

func bar(_ rect: NSRect, _ color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
}

/// 把开引号的字形按墨迹范围缩放后画到指定位置，避免靠行框估位置。
func drawQuoteMark(topLeft: NSPoint, inkHeight: CGFloat, color: NSColor) {
    let font = CTFontCreateWithName("Georgia-Bold" as CFString, 400, nil)
    var chars: [UniChar] = [0x201C]
    var glyphs: [CGGlyph] = [0]
    guard CTFontGetGlyphsForCharacters(font, &chars, &glyphs, 1),
          let path = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return }
    let box = path.boundingBoxOfPath
    let scale = inkHeight / box.height
    var transform = CGAffineTransform(translationX: topLeft.x - box.minX * scale,
                                      y: topLeft.y - inkHeight - box.minY * scale)
        .scaledBy(x: scale, y: scale)
    guard let placed = path.copy(using: &transform) else { return }
    ctx.addPath(placed)
    ctx.setFillColor(color.cgColor)
    ctx.fillPath()
}

// 最底下一张：暗金
drawCard(angle: 15, shift: NSPoint(x: -58, y: 2),
         colors: [rgb(150, 122, 70), rgb(104, 83, 46)], shadowAlpha: 0.45)
// 中间一张：亮金
drawCard(angle: 6.5, shift: NSPoint(x: -22, y: 6),
         colors: [rgb(222, 194, 134), rgb(182, 150, 88)], shadowAlpha: 0.45)
// 最上面一张：象牙色，印着引号、两行文字、署名短线
drawCard(angle: -4, shift: NSPoint(x: 26, y: 0),
         colors: [rgb(250, 246, 238), rgb(229, 221, 205)], shadowAlpha: 0.55) { rect in
    let ink = rgb(26, 22, 18)
    let left: CGFloat = 54
    drawQuoteMark(topLeft: NSPoint(x: left - 4, y: rect.maxY - 68), inkHeight: 132, color: ink)
    bar(NSRect(x: left, y: 252, width: 296, height: 26), ink.withAlphaComponent(0.80))
    bar(NSRect(x: left, y: 200, width: 214, height: 26), ink.withAlphaComponent(0.80))
    bar(NSRect(x: left, y: 122, width: 70, height: 10), rgb(184, 148, 78))
    bar(NSRect(x: left, y: 78, width: 150, height: 16), ink.withAlphaComponent(0.30))
}

NSGraphicsContext.restoreGraphicsState()   // 结束底板裁切

NSColor.white.withAlphaComponent(0.10).setStroke()
plateShape.lineWidth = 3
plateShape.stroke()

graphics.flushGraphics()
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
} catch {
    FileHandle.standardError.write(Data("写入失败: \(error)\n".utf8))
    exit(1)
}
