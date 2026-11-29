import QuoteKit
import SwiftUI

/// 肖像统一去色、略提对比，顶部对齐裁切，保证人脸留在画面里。
struct PortraitView: View {
    let quote: Quote

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                if let image = PortraitCache.shared.image(for: quote.portraitID) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFill()
                        .saturation(0)
                        .contrast(1.08)
                        .brightness(-0.02)
                        .overlay(Theme.portraitDim(PortraitCache.shared.dimming(for: quote.portraitID)))
                } else {
                    placeholder
                }
            }
            .clipped()
    }

    private var placeholder: some View {
        ZStack {
            Theme.surface
            LinearGradient(colors: [Theme.fill(0.20), Theme.fill(0.08)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(String(quote.nameZh.prefix(1)))
                .font(Theme.zhSerif(120, bold: true))
                .foregroundStyle(Theme.accent.opacity(0.55))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 署名类授权照片的作者与授权说明，很小很淡，不抢画面但确实在。
struct PhotoCreditLabel: View {
    let quote: Quote
    /// true：直接压在照片上，浅字加黑影；false：落在肖像底部渐隐区，随外观取字色和阴影色。
    let onPhoto: Bool

    var body: some View {
        if let caption = PhotoCredits.shared.caption(for: quote.portraitID) {
            Text(caption)
                .font(.system(size: 8.5))
                .foregroundStyle((onPhoto ? Theme.onPhoto : Theme.text).opacity(0.5))
                .shadow(color: onPhoto ? .black.opacity(0.7) : Theme.surface.opacity(0.7), radius: 2)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}

/// 开引号装饰。字形自带很大的行高，用固定高度的框把它收住。
struct QuoteMark: View {
    let size: CGFloat

    var body: some View {
        Text("\u{201C}")
            .font(.system(size: size, weight: .bold, design: .serif))
            .foregroundStyle(Theme.accent)
            .frame(height: size * 0.46, alignment: .top)
            .offset(x: -size * 0.04)
            .accessibilityHidden(true)
    }
}

/// 中英两段名言：主语言大字，另一种语言作小字对照。
struct QuoteTexts: View {
    let quote: Quote
    let chineseFirst: Bool
    let base: CGFloat
    let secondary: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: base * 0.62) {
            if chineseFirst {
                zhText(QuoteSizing.zh(quote.zh, base: base), primary: true)
                enText(secondary, primary: false)
            } else {
                enText(QuoteSizing.en(quote.en, base: base * 0.94), primary: true)
                zhText(secondary * 1.04, primary: false)
            }
        }
    }

    private func zhText(_ size: CGFloat, primary: Bool) -> some View {
        Text(quote.zh)
            .font(Theme.zhSerif(size, bold: primary))
            .tracking(primary ? size * 0.05 : 0.6)
            .lineSpacing(size * (primary ? 0.4 : 0.5))
            .foregroundStyle(Theme.text.opacity(primary ? 1 : 0.62))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func enText(_ size: CGFloat, primary: Bool) -> some View {
        Text(quote.en)
            .font(Theme.enSerif(size, italic: !primary, weight: primary ? .medium : .regular))
            .lineSpacing(size * (primary ? 0.34 : 0.42))
            .foregroundStyle(Theme.text.opacity(primary ? 1 : 0.6))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 署名区：金色短线、姓名、生卒年、身份与出处。
struct Byline: View {
    let quote: Quote
    let chineseFirst: Bool
    var nameSize: CGFloat = 20
    var showSource = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(Theme.accent)
                .frame(width: 34, height: 1.5)
                .padding(.bottom, nameSize * 0.7)

            Group {
                if chineseFirst {
                    Text(quote.nameZh).font(Theme.zhSerif(nameSize, bold: true)).tracking(1.5)
                } else {
                    Text(quote.nameEn).font(Theme.enSerif(nameSize, weight: .semibold))
                }
            }
            .foregroundStyle(Theme.text)

            Text(subline)
                .font(.system(size: nameSize * 0.52, weight: .medium))
                .tracking(1.8)
                .foregroundStyle(Theme.text.opacity(0.5))
                .padding(.top, 7)

            if showSource {
                Text(detail)
                    .font(.system(size: nameSize * 0.58))
                    .foregroundStyle(Theme.text.opacity(0.4))
                    .padding(.top, 12)
            }
        }
    }

    private var subline: String {
        let other = chineseFirst ? quote.nameEn.uppercased() : quote.nameZh
        return quote.years.isEmpty ? other : "\(other)   \(quote.years)"
    }

    private var detail: String {
        let role = chineseFirst ? quote.roleZh : quote.roleEn
        let source = chineseFirst ? quote.sourceZh : quote.sourceEn
        return [role, source].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// 主窗口的大卡片：左侧肖像向右渐隐进卡片底色，右侧排文字。
struct QuoteCardView: View {
    let quote: Quote
    let position: Int
    let total: Int
    let chineseFirst: Bool
    var isFavorite = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let portraitWidth = min(w * 0.45, h * 0.86)
            let base = min(max(w / 29, 23), 36)

            HStack(spacing: 0) {
                PortraitView(quote: quote)
                    .frame(width: portraitWidth, height: h)
                    .overlay(
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.42),
                            .init(color: Theme.surface.opacity(0.7), location: 0.82),
                            .init(color: Theme.surface, location: 1),
                        ], startPoint: .leading, endPoint: .trailing)
                    )
                    .overlay(
                        LinearGradient(colors: [.clear, Theme.surface.opacity(0.6)],
                                       startPoint: .center, endPoint: .bottom)
                    )
                    .overlay(alignment: .bottomLeading) {
                        PhotoCreditLabel(quote: quote, onPhoto: false)
                            .padding(.leading, 16)
                            .padding(.bottom, 12)
                            .frame(maxWidth: portraitWidth * 0.8, alignment: .leading)
                    }

                // 字数只能粗估，真正放不放得下要看折行后的高度，逐档缩小直到装进卡片
                ViewThatFits(in: .vertical) {
                    textColumn(base: base)
                    textColumn(base: base * 0.9)
                    textColumn(base: base * 0.8)
                    textColumn(base: base * 0.7)
                    textColumn(base: base * 0.6)
                }
                .padding(.leading, w * 0.03)
                .padding(.trailing, w * 0.06)
                .padding(.vertical, h * 0.085)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func textColumn(base: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            counter
            Spacer(minLength: 14)
            QuoteMark(size: base * 2.9)
            QuoteTexts(quote: quote, chineseFirst: chineseFirst,
                       base: base, secondary: max(base * 0.52, 13))
                .padding(.top, base * 0.5)
            Spacer(minLength: 14)
            Byline(quote: quote, chineseFirst: chineseFirst,
                   nameSize: max(base * 0.66, 16))
        }
    }

    private var counter: some View {
        HStack(spacing: 10) {
            // 只看收藏时，刚取消收藏的这张已不在筛选里，序号用占位符
            Text(position > 0 ? String(format: "%02d", position) : "··")
                .foregroundStyle(Theme.accent)
            Rectangle().fill(Theme.text.opacity(0.22)).frame(width: 26, height: 1)
            Text(String(format: "%02d", total))
                .foregroundStyle(Theme.text.opacity(0.38))
            Spacer(minLength: 8)
            if isFavorite {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("已收藏")
            }
        }
        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
    }
}

/// 菜单栏弹窗里的竖版卡片：肖像铺满，文字压在底部渐变上。
struct CompactCardView: View {
    let quote: Quote
    let chineseFirst: Bool
    var isFavorite = false
    @Environment(\.colorScheme) private var colorScheme

    private func textBlock(base: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            QuoteMark(size: base * 2.4)
            QuoteTexts(quote: quote, chineseFirst: chineseFirst,
                       base: base, secondary: max(base * 0.63, 10.5))
                .padding(.top, 8)
            Byline(quote: quote, chineseFirst: chineseFirst, nameSize: 15, showSource: false)
                .padding(.top, 16)
        }
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PortraitView(quote: quote)

            LinearGradient(stops: colorScheme == .dark ? [
                .init(color: .clear, location: 0.18),
                .init(color: Theme.surface.opacity(0.86), location: 0.56),
                .init(color: Theme.surface, location: 0.82),
            ] : [
                // 浅色是深字压在照片上，要更早、更实地过渡到纸色
                .init(color: .clear, location: 0.10),
                .init(color: Theme.surface.opacity(0.90), location: 0.42),
                .init(color: Theme.surface, location: 0.68),
            ], startPoint: .top, endPoint: .bottom)

            PhotoCreditLabel(quote: quote, onPhoto: true)
                .padding(.horizontal, 14)
                .padding(.top, 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

            if isFavorite {
                Image(systemName: "heart.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.accentOnPhoto)
                    .shadow(color: .black.opacity(0.6), radius: 3)
                    .padding(14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityLabel("已收藏")
            }

            ViewThatFits(in: .vertical) {
                textBlock(base: 19)
                textBlock(base: 17)
                textBlock(base: 15)
                textBlock(base: 13.5)
            }
            .frame(maxHeight: 268, alignment: .bottom)
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
