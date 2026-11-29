import QuoteKit
import AppKit
import Combine
import SwiftUI

/// 桌面卡片：一个钉在桌面层的无边框窗口，外观和桌面小组件一样。
/// 系统小组件要开发者证书签名才会出现在小组件库里，这个不需要：
/// 压在所有普通窗口下面、每个桌面空间都显示，能拖动，右键可以翻页、收藏、换尺寸。
final class DesktopCardModel: ObservableObject {
    /// 当前时刻，每分钟刷新一次，用来按轮换频率换句。
    @Published private(set) var now = Date()
    /// 右键「下一句 / 上一句」在自动轮换基础上的偏移。到了下一个时段自动清零。
    @Published private(set) var offset = 0
    private var offsetSlot: Int?
    private var timer: AnyCancellable?

    init(ticking: Bool = true) {
        if ticking {
            timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect()
                .sink { [weak self] date in self?.now = date }
        }
    }

    func quote(from quotes: [Quote], settings: WidgetSettings) -> Quote? {
        let pool = WidgetSchedule.pool(quotes, settings: settings)
        guard !pool.isEmpty else { return nil }
        let slot = WidgetSchedule.slot(for: now, intervalMinutes: settings.intervalMinutes)
        let shift = offsetSlot == slot ? offset : 0
        return pool[WidgetSchedule.index(forSlot: slot + shift, count: pool.count)]
    }

    func step(_ delta: Int, settings: WidgetSettings) {
        let slot = WidgetSchedule.slot(for: now, intervalMinutes: settings.intervalMinutes)
        if offsetSlot != slot {
            offsetSlot = slot
            offset = 0
        }
        offset += delta
    }

    /// 自检用：把时间拨到指定时刻。
    func setNow(_ date: Date) { now = date }
}

enum DesktopCardSize: String, CaseIterable {
    case small, medium, large

    var widgetSize: WidgetSize {
        switch self {
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        }
    }

    var label: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .large: return "大"
        }
    }
}

struct DesktopCardView: View {
    @EnvironmentObject private var store: QuoteStore
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject var model: DesktopCardModel

    var body: some View {
        let widgetSettings = WidgetBridge.snapshot(store: store, settings: settings)
        let size = settings.desktopCardSize
        Group {
            if let quote = model.quote(from: store.quotes, settings: widgetSettings) {
                AnyView(card(quote: quote, size: size, widgetSettings: widgetSettings))
            }
        }
        .frame(width: size.widgetSize.previewSize.width, height: size.widgetSize.previewSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }

    private func card(quote: Quote, size: DesktopCardSize, widgetSettings: WidgetSettings) -> some View {
                WidgetCardView(quote: quote,
                               image: PortraitCache.shared.image(for: quote.portraitID),
                               dimming: PortraitCache.shared.dimming(for: quote.portraitID),
                               size: size.widgetSize,
                               chineseFirst: widgetSettings.chineseFirst,
                               showPortrait: widgetSettings.showPortrait)
                    .overlay(alignment: .topTrailing) {
                        if store.isFavorite(quote) {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.accentOnPhoto)
                                .shadow(color: .black.opacity(0.6), radius: 2)
                                .padding(10)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { NSWorkspace.shared.open(QuoteLibrary.url(for: quote)) }
                    .contextMenu { menu(for: quote, widgetSettings: widgetSettings) }
                    .help("拖动可移动位置，双击打开这一句，右键更多操作")
    }

    @ViewBuilder
    private func menu(for quote: Quote, widgetSettings: WidgetSettings) -> some View {
        Button("下一句") { model.step(1, settings: widgetSettings) }
        Button("上一句") { model.step(-1, settings: widgetSettings) }
        Button(store.isFavorite(quote) ? "取消收藏" : "收藏这句") { store.toggleFavorite(quote) }
        Button("复制这句话") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("\(quote.zh)\n\(quote.en)\n—— \(quote.nameZh) \(quote.nameEn)", forType: .string)
        }
        Button("在主窗口打开") { NSWorkspace.shared.open(QuoteLibrary.url(for: quote)) }
        Divider()
        Picker("尺寸", selection: Binding(get: { settings.desktopCardSize }, set: { settings.desktopCardSize = $0 })) {
            ForEach(DesktopCardSize.allCases, id: \.self) { Text($0.label).tag($0) }
        }
        Toggle("显示人物照片", isOn: Binding(get: { settings.widgetShowPortrait }, set: { settings.widgetShowPortrait = $0 }))
        Divider()
        Button("隐藏桌面卡片") { settings.showDesktopCard = false }
    }
}

/// 管理桌面卡片窗口的显示、隐藏和尺寸变化。位置由系统按 autosave 名字记住。
final class DesktopCardController {
    private let store: QuoteStore
    private let settings: AppSettings
    private let model = DesktopCardModel()
    private var window: NSWindow?
    private var cancellables: Set<AnyCancellable> = []

    init(store: QuoteStore, settings: AppSettings) {
        self.store = store
        self.settings = settings
        // 排到主队列下一轮再开始（那时应用已进入运行循环）；之后每次开关或换尺寸也都异步处理，
        // 不在 SwiftUI 正在更新界面的中途去创建另一个 SwiftUI 窗口。
        // 不能等 didFinishLaunching 通知：SwiftUI 创建应用对象时它可能已经发过了，会一直等不到。
        DispatchQueue.main.async { [weak self] in self?.start() }
    }

    private func start() {
        settings.$showDesktopCard.combineLatest(settings.$desktopCardSize)
            .sink { [weak self] show, size in
                DispatchQueue.main.async { self?.update(show: show, size: size) }
            }
            .store(in: &cancellables)
    }

    private func update(show: Bool, size: DesktopCardSize) {
        guard show else {
            window?.orderOut(nil)
            return
        }
        let window = self.window ?? makeWindow()
        self.window = window
        // 尺寸变化时保持右上角不动，卡片向左下伸缩
        let target = size.widgetSize.previewSize
        var frame = window.frame
        if frame.size != target {
            frame.origin.x += frame.width - target.width
            frame.origin.y += frame.height - target.height
            frame.size = target
            window.setFrame(frame, display: true)
        }
        window.orderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let size = settings.desktopCardSize.widgetSize.previewSize
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        // 比桌面图标高一层：盖在壁纸和桌面图标上，压在所有普通窗口下面
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: DesktopCardView(model: model)
            .environmentObject(store)
            .environmentObject(settings))
        if !window.setFrameUsingName("DesktopCard") {
            // 第一次出现：主屏幕右上角
            if let visible = NSScreen.main?.visibleFrame {
                window.setFrameOrigin(CGPoint(x: visible.maxX - size.width - 28, y: visible.maxY - size.height - 28))
            }
        }
        window.setFrameAutosaveName("DesktopCard")
        return window
    }
}
