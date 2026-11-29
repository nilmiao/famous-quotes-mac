import QuoteKit
import AppKit
import CoreText

/// 菜单栏图标：和应用图标同一个造型的单色版本，两张叠放的卡片，上面一张镂出引号。
/// 作为模板图像交给系统着色，深浅色菜单栏下都能自动适配。
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let card = CGRect(x: -5.4, y: -6.9, width: 10.8, height: 13.8)
            let shape = CGPath(roundedRect: card, cornerWidth: 2.3, cornerHeight: 2.3, transform: nil)

            // 后面一张：半透明，只露出左侧和上沿
            ctx.saveGState()
            ctx.translateBy(x: 7.6, y: 9.0)
            ctx.rotate(by: 13 * .pi / 180)
            ctx.addPath(shape)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.42))
            ctx.fillPath()
            ctx.restoreGState()

            // 前面一张：先挖出一圈间隙把两张卡分开，再填实，最后镂出引号。
            // 引号下面不要再加横线，一对引号配一横在这个尺寸下会被看成一张脸
            ctx.saveGState()
            ctx.translateBy(x: 10.3, y: 8.8)
            ctx.rotate(by: -5 * .pi / 180)

            ctx.setBlendMode(.clear)
            let gap = CGPath(roundedRect: card.insetBy(dx: -1.1, dy: -1.1),
                             cornerWidth: 3.2, cornerHeight: 3.2, transform: nil)
            ctx.addPath(gap)
            ctx.fillPath()

            ctx.setBlendMode(.normal)
            ctx.addPath(shape)
            ctx.setFillColor(CGColor(gray: 0, alpha: 1))
            ctx.fillPath()

            ctx.setBlendMode(.clear)
            if let mark = quoteMark(inkHeight: 5.6, center: CGPoint(x: card.midX, y: card.midY + 0.6)) {
                ctx.addPath(mark)
                ctx.fillPath()
            }
            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "名人名言"
        return image
    }()

    /// 取开引号字形的轮廓，按墨迹高度缩放并把墨迹中心对到指定点。
    private static func quoteMark(inkHeight: CGFloat, center: CGPoint) -> CGPath? {
        let font = CTFontCreateWithName("Georgia-Bold" as CFString, 100, nil)
        var chars: [UniChar] = [0x201C]
        var glyphs: [CGGlyph] = [0]
        guard CTFontGetGlyphsForCharacters(font, &chars, &glyphs, 1),
              let path = CTFontCreatePathForGlyph(font, glyphs[0], nil) else { return nil }
        let box = path.boundingBoxOfPath
        let scale = inkHeight / box.height
        var transform = CGAffineTransform(translationX: center.x - box.midX * scale,
                                          y: center.y - box.midY * scale)
            .scaledBy(x: scale, y: scale)
        return path.copy(using: &transform)
    }
}
