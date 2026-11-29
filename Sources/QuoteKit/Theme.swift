import SwiftUI
import AppKit

/// sRGB 分量（0...1）。
public struct RGB: Equatable, Sendable {
    public let r: Double, g: Double, b: Double
    public init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
}

/// 一套外观的四个基础色。存分量而不是 Color，这样自检能直接算对比度。
public struct Palette: Equatable, Sendable {
    public let background: RGB   // 窗口底
    public let surface: RGB      // 卡片底
    public let text: RGB         // 主文字
    public let accent: RGB       // 点缀

    /// WCAG 相对亮度对比度，范围 1...21。
    public static func contrast(_ a: RGB, _ b: RGB) -> Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func lum(_ x: RGB) -> Double { 0.2126 * lin(x.r) + 0.7152 * lin(x.g) + 0.0722 * lin(x.b) }
        let la = lum(a), lb = lum(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

public enum Theme {
    public static let dark = Palette(background: RGB(0.055, 0.051, 0.047),
                                     surface: RGB(0.086, 0.080, 0.074),
                                     text: RGB(0.949, 0.929, 0.894),
                                     accent: RGB(0.784, 0.663, 0.416))
    public static let light = Palette(background: RGB(0.906, 0.882, 0.835),
                                      surface: RGB(0.973, 0.957, 0.925),
                                      text: RGB(0.114, 0.098, 0.082),
                                      accent: RGB(0.549, 0.416, 0.165))

    private static func ns(_ c: RGB, alpha: Double = 1) -> NSColor {
        NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: alpha)
    }

    /// 随外观变化的动态颜色：深色外观取 dark，其余取 light。
    private static func dynamic(dark: @escaping @Sendable () -> NSColor,
                                light: @escaping @Sendable () -> NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark() : light()
        })
    }

    public static let background = dynamic(dark: { ns(Theme.dark.background) }, light: { ns(Theme.light.background) })  // 窗口底色
    public static let surface = dynamic(dark: { ns(Theme.dark.surface) }, light: { ns(Theme.light.surface) })          // 卡片底色
    public static let text = dynamic(dark: { ns(Theme.dark.text) }, light: { ns(Theme.light.text) })                    // 主文字
    public static let accent = dynamic(dark: { ns(Theme.dark.accent) }, light: { ns(Theme.light.accent) })              // 点缀色

    public static let hairline = dynamic(dark: { NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.09) },
                                         light: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.10) })

    /// 控件底色、悬停底色：深色用白、浅色用黑。
    public static func fill(_ opacity: Double) -> Color {
        dynamic(dark: { NSColor(srgbRed: 1, green: 1, blue: 1, alpha: opacity) },
                light: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: opacity) })
    }

    /// 语录库后面的遮罩。
    public static let scrim = dynamic(dark: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.60) },
                                      light: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.32) })

    /// 卡片、面板的投影色，浅色下减弱到 0.4 倍。
    public static func shadow(_ strength: Double) -> Color {
        dynamic(dark: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: strength) },
                light: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: strength * 0.4) })
    }

    /// 肖像上的压暗层。压暗是为深色版统一调子，浅色版不压。
    public static func portraitDim(_ amount: Double) -> Color {
        dynamic(dark: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: amount) },
                light: { NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0) })
    }

    /// 直接压在照片上的文字和心形，不随外观变化。
    public static let onPhoto = Color(nsColor: ns(Theme.dark.text))
    public static let accentOnPhoto = Color(nsColor: ns(Theme.dark.accent))

    /// 中文用宋体出衬线感，英文用系统衬线体 New York。
    public static func zhSerif(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Songti SC Bold" : "Songti SC", size: size)
    }

    public static func enSerif(_ size: CGFloat, italic: Bool = false, weight: Font.Weight = .regular) -> Font {
        let font = Font.system(size: size, weight: weight, design: .serif)
        return italic ? font.italic() : font
    }
}

/// 按字数给主文字选字号，长句不至于撑破卡片。
public enum QuoteSizing {
    public static func zh(_ text: String, base: CGFloat) -> CGFloat {
        switch text.count {
        case ..<14: return base * 1.18
        case ..<26: return base
        case ..<40: return base * 0.86
        default: return base * 0.72
        }
    }

    public static func en(_ text: String, base: CGFloat) -> CGFloat {
        switch text.count {
        case ..<50: return base * 1.12
        case ..<90: return base
        case ..<130: return base * 0.86
        default: return base * 0.76
        }
    }
}
