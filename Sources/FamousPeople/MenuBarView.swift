import QuoteKit
import AppKit
import SwiftUI

/// 菜单栏图标点开后的弹窗：一张竖版卡片加一排操作；齿轮把卡片区换成设置面板。
struct MenuBarView: View {
    @EnvironmentObject private var store: QuoteStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.openWindow) private var openWindow
    @StateObject private var deck = DeckController()
    private let copiedState = State<Bool>(initialValue: false)
    private var copied: Bool {
        get { copiedState.wrappedValue }
        nonmutating set { copiedState.wrappedValue = newValue }
    }
    private let showSettingsState: State<Bool>
    private var showSettings: Bool {
        get { showSettingsState.wrappedValue }
        nonmutating set { showSettingsState.wrappedValue = newValue }
    }
    private let interactive: Bool

    init(interactive: Bool = true, showSettings: Bool = false) {
        self.interactive = interactive
        showSettingsState = State(initialValue: showSettings)
    }

    var body: some View {
        let favorite = store.isFavorite(store.current)
        VStack(spacing: 12) {
            Group {
                if showSettings {
                    AnyView(SettingsView(compact: true)
                        .scrollContentBackground(.hidden)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)))
                } else {
                    AnyView(DeckView(controller: deck) { quote, _ in
                        CompactCardView(quote: quote, chineseFirst: store.chineseFirst,
                                        isFavorite: store.isFavorite(quote))
                    })
                }
            }
            .frame(height: 440)

            HStack(spacing: 2) {
                IconButton(symbol: "chevron.left", help: "上一张") { deck.send(.previous) }
                IconButton(symbol: "chevron.right", help: "下一张") { deck.send(.next) }
                IconButton(symbol: "shuffle", help: "随机一张") { deck.send(.jump(store.randomOtherIndex())) }
                IconButton(symbol: favorite ? "heart.fill" : "heart",
                           help: favorite ? "取消收藏" : "收藏这句",
                           tint: favorite ? Theme.accent : nil) {
                    store.toggleFavorite(store.current)
                }
                IconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: "复制这句话") { copy() }
                IconButton(symbol: "gearshape", help: showSettings ? "回到卡片" : "设置",
                           tint: showSettings ? Theme.accent : nil) { showSettings.toggle() }

                Spacer(minLength: 4)

                Button {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text("主窗口")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text.opacity(0.85))
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Theme.fill(0.08)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                IconButton(symbol: "power", help: "退出") { NSApp.terminate(nil) }
            }
        }
        .padding(14)
        .frame(width: 348)
        .background(Theme.background)
        .background {
            if interactive {
                ScrollSwipeMonitor { move in
                    if !showSettings { deck.send(move) }
                }
            }
        }
    }

    private func copy() {
        store.copyCurrent()
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
    }
}
