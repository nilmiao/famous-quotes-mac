import AppKit
import SwiftUI

public enum WidgetSize: CaseIterable, Sendable {
    case small, medium, large

    /// macOS 桌面小组件的标称尺寸（点），离屏预览时用。
    public var previewSize: CGSize {
        switch self {
        case .small: return CGSize(width: 170, height: 170)
        case .medium: return CGSize(width: 364, height: 170)
        case .large: return CGSize(width: 364, height: 382)
        }
    }
}

/// 桌面小组件的卡片。和主窗口同一套视觉：去色肖像、宋体大字、金色引号。
/// 小组件不能交互，只负责好看和可读；点击由外层的 widgetURL 打开主程序。
public struct WidgetCardView: View {
    let quote: Quote
    let image: NSImage?
    let dimming: Double
    let size: WidgetSize
    let chineseFirst: Bool
    let showPortrait: Bool

    public init(quote: Quote, image: NSImage?, dimming: Double, size: WidgetSize,
                chineseFirst: Bool, showPortrait: Bool) {
        self.quote = quote
        self.image = image
        self.dimming = dimming
        self.size = size
        self.chineseFirst = chineseFirst
        self.showPortrait = showPortrait
    }

    @Environment(\.colorScheme) private var colorScheme

    private var portrait: NSImage? { showPortrait ? image : nil }

    public var body: some View {
        ZStack {
            Theme.surface
            switch size {
            case .small: small
            case .medium: medium
            case .large: large
            }
        }
    }

    // MARK: 小：肖像铺底，文字压在下半部

    private var small: some View {
        ZStack(alignment: .bottomLeading) {
            if let portrait {
                photo(portrait)
                LinearGradient(stops: colorScheme == .dark ? [
                    .init(color: .clear, location: 0.05),
                    .init(color: Theme.surface.opacity(0.88), location: 0.5),
                    .init(color: Theme.surface, location: 0.8),
                ] : [
                    // 浅色是深字压在照片上，要更早、更实地过渡到纸色
                    .init(color: .clear, location: 0.0),
                    .init(color: Theme.surface.opacity(0.92), location: 0.30),
                    .init(color: Theme.surface, location: 0.55),
                ], startPoint: .top, endPoint: .bottom)
            }
            VStack(alignment: .leading, spacing: 0) {
                if portrait == nil { mark(22).padding(.bottom, 4) }
                Spacer(minLength: 0)
                ViewThatFits(in: .vertical) {
                    primary(15)
                    primary(13.5)
                    primary(12)
                    primary(11, lineLimit: 5)
                }
                name(10.5).padding(.top, 7)
            }
            .padding(13)
        }
    }

    // MARK: 中：左肖像，右文字

    private var medium: some View {
        HStack(spacing: 0) {
            if let portrait {
                photo(portrait)
                    .frame(width: 128)
                    .overlay(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.45),
                            .init(color: Theme.surface, location: 1),
                        ], startPoint: .leading, endPoint: .trailing)
                    )
            }
            VStack(alignment: .leading, spacing: 0) {
                mark(20)
                Spacer(minLength: 4)
                ViewThatFits(in: .vertical) {
                    texts(primary: 16, secondary: 10.5)
                    texts(primary: 14.5, secondary: 10)
                    primary(14.5)
                    primary(13)
                    primary(11.5, lineLimit: 6)
                }
                Spacer(minLength: 6)
                name(11)
            }
            .padding(.leading, portrait == nil ? 18 : 6)
            .padding(.trailing, 18)
            .padding(.vertical, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 大：上肖像，下文字

    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let portrait {
                photo(portrait, focus: 0.12)
                    .frame(height: 190)
                    .overlay(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.4),
                            .init(color: Theme.surface, location: 1),
                        ], startPoint: .top, endPoint: .bottom)
                    )
            }
            VStack(alignment: .leading, spacing: 0) {
                mark(portrait == nil ? 34 : 24)
                ViewThatFits(in: .vertical) {
                    texts(primary: 20, secondary: 12)
                    texts(primary: 17, secondary: 11)
                    texts(primary: 15, secondary: 10.5)
                    primary(15)
                    primary(13, lineLimit: 8)
                }
                .padding(.top, 4)
                Spacer(minLength: 8)
                name(12.5, withYears: true)
            }
            .padding(.horizontal, 20)
            .padding(.top, portrait == nil ? 22 : 0)
            .padding(.bottom, 18)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: 零件

    /// focus 是把画面往上挪多少（占图片缩放后高度的比例）。肖像的脸多在上部三成，
    /// 又宽又矮的取景框只贴顶边对齐会只剩额头，挪一点让脸落在框里。挪动不会露出图片下边缘。
    private func photo(_ image: NSImage, focus: CGFloat = 0) -> some View {
        GeometryReader { geo in
            let aspect = image.size.width > 0 ? image.size.height / image.size.width : 1
            let scaledHeight = max(geo.size.width * aspect, geo.size.height)
            let shift = min(scaledHeight * focus, max(scaledHeight - geo.size.height, 0))
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .saturation(0)
                .contrast(1.08)
                .overlay(Theme.portraitDim(dimming))
                .frame(width: geo.size.width, height: scaledHeight, alignment: .top)
                .offset(y: -shift)
        }
        .clipped()
    }

    private func mark(_ size: CGFloat) -> some View {
        Text("\u{201C}")
            .font(.system(size: size * 1.6, weight: .bold, design: .serif))
            .foregroundStyle(Theme.accent)
            .frame(height: size * 0.75, alignment: .top)
            .accessibilityHidden(true)
    }

    /// 主语言的一段。lineLimit 只在最后一档兜底时用，前几档要求完整放下。
    private func primary(_ size: CGFloat, lineLimit: Int? = nil) -> some View {
        Group {
            if chineseFirst {
                Text(quote.zh)
                    .font(Theme.zhSerif(size, bold: true))
                    .lineSpacing(size * 0.28)
            } else {
                Text(quote.en)
                    .font(Theme.enSerif(size, weight: .medium))
                    .lineSpacing(size * 0.18)
            }
        }
        .foregroundStyle(Theme.text)
        .lineLimit(lineLimit)
        .fixedSize(horizontal: false, vertical: lineLimit == nil)
    }

    private func texts(primary size: CGFloat, secondary: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: size * 0.5) {
            primary(size)
            Group {
                if chineseFirst {
                    Text(quote.en).font(Theme.enSerif(secondary, italic: true))
                } else {
                    Text(quote.zh).font(Theme.zhSerif(secondary))
                }
            }
            .foregroundStyle(Theme.text.opacity(0.58))
            .lineSpacing(secondary * 0.3)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func name(_ size: CGFloat, withYears: Bool = false) -> some View {
        HStack(spacing: 7) {
            Rectangle().fill(Theme.accent).frame(width: 14, height: 1.2)
            Text(chineseFirst ? quote.nameZh : quote.nameEn)
                .font(chineseFirst ? Theme.zhSerif(size, bold: true) : Theme.enSerif(size, weight: .semibold))
                .foregroundStyle(Theme.text.opacity(0.85))
                .lineLimit(1)
            if withYears, !quote.years.isEmpty {
                Text(quote.years)
                    .font(.system(size: size * 0.78, weight: .medium))
                    .tracking(1)
                    .foregroundStyle(Theme.text.opacity(0.4))
                    .lineLimit(1)
            }
        }
    }
}
