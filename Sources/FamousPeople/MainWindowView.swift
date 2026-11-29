import QuoteKit
import SwiftUI

/// 窗口背景：把当前人物的肖像放大虚化，压得很暗，给卡片一点环境光。
struct Backdrop: View {
    let quote: Quote

    var body: some View {
        ZStack {
            Theme.background
            if let image = PortraitCache.shared.image(for: quote.portraitID) {
                Color.clear
                    .overlay {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .saturation(0)
                            .blur(radius: 70)
                            .opacity(0.26)
                    }
                    .clipped()
            }
            RadialGradient(colors: [.clear, Theme.background.opacity(0.85)],
                           center: .center, startRadius: 180, endRadius: 760)
        }
    }
}

struct IconButton: View {
    let symbol: String
    let help: String
    /// 给了就用它着色（比如已收藏时的金色心形），不给用默认的象牙色。
    var tint: Color? = nil
    let action: () -> Void

    private let hoveringState = State<Bool>(initialValue: false)
    private var hovering: Bool {
        get { hoveringState.wrappedValue }
        nonmutating set { hoveringState.wrappedValue = newValue }
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(tint ?? Theme.text.opacity(hovering ? 1 : 0.68))
                .frame(width: 32, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.fill(hovering ? 0.1 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

struct MainWindowView: View {
    @EnvironmentObject private var store: QuoteStore
    @Environment(\.openSettings) private var openSettings
    @StateObject private var deck = DeckController()
    /// 离屏渲染截图时关掉事件监听，那里没有真实窗口。
    private let interactive: Bool
    /// 语录库打开时是否直接停在收藏分页，截图验收用。
    private let libraryStartsOnFavorites: Bool

    private let copiedState = State<Bool>(initialValue: false)
    private var copied: Bool {
        get { copiedState.wrappedValue }
        nonmutating set { copiedState.wrappedValue = newValue }
    }
    private let showLibraryState: State<Bool>
    private var showLibrary: Bool {
        get { showLibraryState.wrappedValue }
        nonmutating set { showLibraryState.wrappedValue = newValue }
    }

    init(interactive: Bool = true, showLibrary: Bool = false, libraryStartsOnFavorites: Bool = false) {
        self.interactive = interactive
        self.libraryStartsOnFavorites = libraryStartsOnFavorites
        showLibraryState = State(initialValue: showLibrary)
    }

    var body: some View {
        ZStack {
            Backdrop(quote: store.current)

            VStack(spacing: 20) {
                DeckView(controller: deck) { quote, index in
                    let place = store.position(of: index)
                    QuoteCardView(quote: quote, position: place.position, total: place.total,
                                  chineseFirst: store.chineseFirst, isFavorite: store.isFavorite(quote))
                }
                .padding(.horizontal, 48)
                .padding(.top, 46)

                controlBar
                    .padding(.bottom, 22)
                    // 语录库打开时底栏整体停用：否则在搜索框里打 r、f、空格会触发底栏的单键快捷键
                    .disabled(showLibrary)
            }

            if showLibrary {
                LibraryView(showFavorites: libraryStartsOnFavorites, scrollable: interactive) {
                    showLibrary = false
                }
            }
        }
        .frame(minWidth: 880, minHeight: 600)
        .background {
            if interactive {
                ScrollSwipeMonitor { move in
                    if !showLibrary { deck.send(move) }
                }
            }
        }
        .ignoresSafeArea()
    }

    private var controlBar: some View {
        let favorite = store.isFavorite(store.current)
        return HStack(spacing: 4) {
            IconButton(symbol: "chevron.left", help: "上一张（←）") { deck.send(.previous) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            IconButton(symbol: "chevron.right", help: "下一张（→ 或空格）") { deck.send(.next) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            IconButton(symbol: "shuffle", help: "随机一张（R）") { deck.send(.jump(store.randomOtherIndex())) }
                .keyboardShortcut("r", modifiers: [])
            divider
            IconButton(symbol: favorite ? "heart.fill" : "heart",
                       help: favorite ? "取消收藏（F）" : "收藏这句（F）",
                       tint: favorite ? Theme.accent : nil) {
                store.toggleFavorite(store.current)
            }
            .keyboardShortcut("f", modifiers: [])
            IconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: "复制这句话（⌘C）") { copy() }
                .keyboardShortcut("c", modifiers: .command)
            divider
            favoritesFilter
            IconButton(symbol: "list.bullet", help: "语录库：浏览、搜索、查看收藏（⌘F）") { showLibrary = true }
                .keyboardShortcut("f", modifiers: .command)
            IconButton(symbol: "gearshape", help: "设置：菜单栏、程序坞、登录启动、桌面小组件（⌘,）") { openSettings() }
            divider
            languageToggle
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.fill(0.06)))
        .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
        .background {
            // 空格也能翻到下一张
            Button("") { deck.send(.next) }
                .keyboardShortcut(.space, modifiers: [])
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 16).padding(.horizontal, 6)
    }

    /// 「全部 / 收藏」：切到收藏后，翻页和随机都只在收藏的语录里走。
    private var favoritesFilter: some View {
        let count = store.favorites.count
        return Button {
            store.setFavoritesOnly(!store.favoritesOnly)
        } label: {
            HStack(spacing: 5) {
                Text("全部").opacity(store.favoritesOnly ? 0.4 : 1)
                Text("/").opacity(0.3)
                Text("收藏 \(count)").opacity(store.favoritesOnly ? 1 : 0.4)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(store.favoritesOnly ? Theme.accent : Theme.text)
            .frame(height: 28)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0)
        .opacity(count == 0 ? 0.45 : 1)
        .keyboardShortcut("s", modifiers: [])
        .help(count == 0 ? "还没有收藏，先按 F 收藏几句" : "只翻看收藏的语录（S）")
        .accessibilityLabel("只看收藏")
    }

    private var languageToggle: some View {
        Button {
            store.chineseFirst.toggle()
        } label: {
            HStack(spacing: 5) {
                Text("中").opacity(store.chineseFirst ? 1 : 0.4)
                Text("/").opacity(0.3)
                Text("EN").opacity(store.chineseFirst ? 0.4 : 1)
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.text)
            .frame(height: 28)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut("l", modifiers: [])
        .help("切换中文或英文作大字（L）")
        .accessibilityLabel("切换主语言")
    }

    private func copy() {
        store.copyCurrent()
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}
