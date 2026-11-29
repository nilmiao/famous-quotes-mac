import QuoteKit
import SwiftUI

/// 语录库：把所有语录列出来，可按「全部 / 收藏」切换、按人名或内容搜索，点一条跳到那张卡片。
struct LibraryView: View {
    @EnvironmentObject private var store: QuoteStore
    let onClose: () -> Void
    /// 离屏截图不渲染 ScrollView，那种情况下改用普通纵向排布并只画前几条。
    var scrollable = true

    private let queryState: State<String>
    private var query: String {
        get { queryState.wrappedValue }
        nonmutating set { queryState.wrappedValue = newValue }
    }
    private let favoritesTabState: State<Bool>
    private var favoritesTab: Bool {
        get { favoritesTabState.wrappedValue }
        nonmutating set { favoritesTabState.wrappedValue = newValue }
    }

    init(showFavorites: Bool = false, query: String = "", scrollable: Bool = true, onClose: @escaping () -> Void) {
        favoritesTabState = State(initialValue: showFavorites)
        queryState = State(initialValue: query)
        self.scrollable = scrollable
        self.onClose = onClose
    }

    private struct Entry: Identifiable {
        let index: Int
        let quote: Quote
        var id: String { quote.id }
    }

    /// 当前分页和搜索词下要显示的条目。搜索不分大小写，人名、身份、中英文内容都算。
    private var results: [Entry] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.quotes.enumerated().compactMap { index, quote in
            if favoritesTab, !store.isFavorite(quote) { return nil }
            if !needle.isEmpty {
                let haystack = [quote.nameZh, quote.nameEn, quote.zh, quote.en, quote.roleZh, quote.roleEn]
                    .joined(separator: "\n").lowercased()
                if !haystack.contains(needle) { return nil }
            }
            return Entry(index: index, quote: quote)
        }
    }

    var body: some View {
        ZStack {
            Theme.scrim
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)

            VStack(spacing: 0) {
                header
                Rectangle().fill(Theme.hairline).frame(height: 1)
                content
            }
            .frame(maxWidth: 760, maxHeight: 580)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .compositingGroup()
            .shadow(color: Theme.shadow(0.5), radius: 40, y: 20)
            .padding(.horizontal, 60)
            .padding(.vertical, 44)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text("语录库")
                .font(Theme.zhSerif(19, bold: true))
                .tracking(1.5)
                .foregroundStyle(Theme.text)

            HStack(spacing: 4) {
                tab("全部", count: store.quotes.count, selected: !favoritesTab) { favoritesTab = false }
                tab("收藏", count: store.favorites.count, selected: favoritesTab) { favoritesTab = true }
            }

            Spacer(minLength: 8)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text.opacity(0.45))
                TextField("搜索人名或内容", text: Binding(get: { query }, set: { query = $0 }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 10)
            .frame(width: 210, height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.fill(0.07)))

            IconButton(symbol: "xmark", help: "关闭（Esc）", action: onClose)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    private func tab(_ title: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                Text("\(count)").opacity(0.55)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.text.opacity(selected ? 1 : 0.5))
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Capsule().fill(Theme.fill(selected ? 0.12 : 0)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        let entries = results
        if entries.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: favoritesTab && query.isEmpty ? "heart" : "magnifyingglass")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Theme.accent.opacity(0.8))
                Text(emptyMessage)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text.opacity(0.55))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(40)
        } else if scrollable {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(entries) { entry in row(entry) }
                }
                .padding(.vertical, 6)
            }
        } else {
            VStack(spacing: 0) {
                ForEach(entries.prefix(7)) { entry in row(entry) }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
        }
    }

    private var emptyMessage: String {
        if favoritesTab, query.isEmpty {
            return "还没有收藏。\n看到喜欢的语录时点底栏的心形按钮，或按 F。"
        }
        return "没有找到匹配的语录。"
    }

    private func row(_ entry: Entry) -> some View {
        LibraryRow(quote: entry.quote,
                   chineseFirst: store.chineseFirst,
                   isFavorite: store.isFavorite(entry.quote),
                   isCurrent: entry.index == store.index,
                   onPick: {
                       store.jump(to: entry.index)
                       onClose()
                   },
                   onToggleFavorite: { store.toggleFavorite(entry.quote) })
    }
}

private struct LibraryRow: View {
    let quote: Quote
    let chineseFirst: Bool
    let isFavorite: Bool
    let isCurrent: Bool
    let onPick: () -> Void
    let onToggleFavorite: () -> Void

    private let hoveringState = State<Bool>(initialValue: false)
    private var hovering: Bool {
        get { hoveringState.wrappedValue }
        nonmutating set { hoveringState.wrappedValue = newValue }
    }

    var body: some View {
        HStack(spacing: 14) {
            PortraitView(quote: quote)
                .frame(width: 40, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                Group {
                    if chineseFirst {
                        Text(quote.zh).font(Theme.zhSerif(15))
                    } else {
                        Text(quote.en).font(Theme.enSerif(14.5))
                    }
                }
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.tail)

                HStack(spacing: 6) {
                    if isCurrent {
                        Text("当前")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.6), lineWidth: 0.8))
                    }
                    Text("\(quote.nameZh)  ·  \(quote.nameEn)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.text.opacity(0.5))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // 收藏按钮单独响应点击，不触发整行的跳转
            Button(action: onToggleFavorite) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.system(size: 13))
                    .foregroundStyle(isFavorite ? Theme.accent : Theme.text.opacity(hovering ? 0.6 : 0.25))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isFavorite ? "取消收藏" : "收藏")
            .accessibilityLabel(isFavorite ? "取消收藏" : "收藏")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 9)
        .background(Theme.fill(hovering ? 0.05 : 0))
        .contentShape(Rectangle())
        .onTapGesture(perform: onPick)
        .onHover { hovering = $0 }
    }
}
