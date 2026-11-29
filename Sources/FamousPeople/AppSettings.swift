import QuoteKit
import AppKit
import Combine
import ServiceManagement
import WidgetKit

/// 应用级开关：菜单栏图标、程序坞图标、登录时启动，以及桌面小组件的轮换设置。
/// 存在系统偏好里；小组件相关的部分另由 WidgetBridge 写成文件给小组件读。
final class AppSettings: ObservableObject {
    @Published var showMenuBarIcon: Bool {
        didSet {
            // 菜单栏和程序坞至少留一个入口，否则应用打开后就找不到了
            if !showMenuBarIcon && !showDockIcon { showDockIcon = true }
            defaults?.set(showMenuBarIcon, forKey: Keys.menuBar)
        }
    }
    @Published var showDockIcon: Bool {
        didSet {
            if !showDockIcon && !showMenuBarIcon { showMenuBarIcon = true }
            defaults?.set(showDockIcon, forKey: Keys.dock)
            if applyToApp { Self.applyDockPolicy(showDockIcon) }
        }
    }
    @Published var widgetFavoritesOnly: Bool {
        didSet { defaults?.set(widgetFavoritesOnly, forKey: Keys.widgetFavorites) }
    }
    @Published var widgetInterval: Int {
        didSet { defaults?.set(widgetInterval, forKey: Keys.widgetInterval) }
    }
    @Published var widgetShowPortrait: Bool {
        didSet { defaults?.set(widgetShowPortrait, forKey: Keys.widgetPortrait) }
    }
    /// 钉在桌面层的卡片（系统小组件的替代，不需要开发者签名）。
    @Published var showDesktopCard: Bool {
        didSet { defaults?.set(showDesktopCard, forKey: Keys.desktopCard) }
    }
    @Published var desktopCardSize: DesktopCardSize {
        didSet { defaults?.set(desktopCardSize.rawValue, forKey: Keys.desktopCardSize) }
    }
    /// 外观：跟随系统、浅色、深色。切换靠设置 NSApp.appearance，所有窗口随之变化。
    @Published var appearance: AppAppearance {
        didSet {
            guard oldValue != appearance else { return }
            defaults?.set(appearance.rawValue, forKey: Keys.appearance)
            if applyToApp { Self.applyAppearance(appearance) }
        }
    }
    /// 登录时启动的实际状态，以系统登记为准，不存偏好。
    @Published private(set) var launchAtLogin: LoginItemState = .off

    enum LoginItemState: Equatable {
        case off, on, needsApproval, unavailable(String)
    }

    private enum Keys {
        static let menuBar = "showMenuBarIcon"
        static let dock = "showDockIcon"
        static let widgetFavorites = "widgetFavoritesOnly"
        static let widgetInterval = "widgetIntervalMinutes"
        static let widgetPortrait = "widgetShowPortrait"
        static let desktopCard = "showDesktopCard"
        static let desktopCardSize = "desktopCardSize"
        static let appearance = "appearance"
    }

    private let defaults: UserDefaults?
    /// 为 false 时只改数值，不去动程序坞和登录项（截图、自检用）。
    private let applyToApp: Bool

    init(defaults: UserDefaults? = .standard, applyToApp: Bool = true) {
        self.defaults = defaults
        self.applyToApp = applyToApp
        showMenuBarIcon = defaults?.object(forKey: Keys.menuBar) as? Bool ?? true
        showDockIcon = defaults?.object(forKey: Keys.dock) as? Bool ?? true
        widgetFavoritesOnly = defaults?.object(forKey: Keys.widgetFavorites) as? Bool ?? false
        let interval = defaults?.object(forKey: Keys.widgetInterval) as? Int ?? 60
        widgetInterval = WidgetSchedule.intervals.contains(interval) ? interval : 60
        widgetShowPortrait = defaults?.object(forKey: Keys.widgetPortrait) as? Bool ?? true
        showDesktopCard = defaults?.object(forKey: Keys.desktopCard) as? Bool ?? true
        desktopCardSize = (defaults?.string(forKey: Keys.desktopCardSize)).flatMap(DesktopCardSize.init(rawValue:)) ?? .medium
        appearance = (defaults?.string(forKey: Keys.appearance)).flatMap(AppAppearance.init(rawValue:)) ?? .system
        if !showMenuBarIcon && !showDockIcon { showMenuBarIcon = true }
        if applyToApp { refreshLoginItem() }
    }

    static func applyAppearance(_ appearance: AppAppearance) {
        switch appearance {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
    }

    static func applyDockPolicy(_ show: Bool) {
        NSApp?.setActivationPolicy(show ? .regular : .accessory)
        if show { NSApp?.activate(ignoringOtherApps: true) }
    }

    // MARK: 登录时启动

    /// 应用不在「应用程序」文件夹里时，登录项登记的是这个临时位置，挪走就失效，所以不让开。
    var isInstalledInApplications: Bool {
        Bundle.main.bundlePath.hasPrefix("/Applications/")
    }

    func refreshLoginItem() {
        guard isInstalledInApplications else {
            launchAtLogin = .unavailable("先用 scripts/build_app.sh --install 安装到「应用程序」再开启")
            return
        }
        switch SMAppService.mainApp.status {
        case .enabled: launchAtLogin = .on
        case .requiresApproval: launchAtLogin = .needsApproval
        default: launchAtLogin = .off
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        guard applyToApp, isInstalledInApplications else { return }
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            launchAtLogin = .unavailable("系统拒绝了：\(error.localizedDescription)")
            return
        }
        refreshLoginItem()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

/// 把小组件需要的状态写成文件，并通知系统刷新小组件。
/// 收藏、语言或小组件设置任一变化后 0.4 秒合并写一次。
final class WidgetBridge {
    private var cancellables: Set<AnyCancellable> = []
    private var lastWritten: WidgetSettings?

    init(store: QuoteStore, settings: AppSettings) {
        Publishers.Merge(store.objectWillChange.map { _ in () }, settings.objectWillChange.map { _ in () })
            .debounce(for: .milliseconds(400), scheduler: RunLoop.main)
            .sink { [weak self, weak store, weak settings] in
                guard let store, let settings else { return }
                self?.publish(store: store, settings: settings)
            }
            .store(in: &cancellables)
        publish(store: store, settings: settings)
    }

    static func snapshot(store: QuoteStore, settings: AppSettings) -> WidgetSettings {
        var w = WidgetSettings()
        w.chineseFirst = store.chineseFirst
        w.favorites = store.favorites.sorted()
        w.favoritesOnly = settings.widgetFavoritesOnly
        w.intervalMinutes = settings.widgetInterval
        w.showPortrait = settings.widgetShowPortrait
        w.appearance = settings.appearance
        return w
    }

    private func publish(store: QuoteStore, settings: AppSettings) {
        let current = Self.snapshot(store: store, settings: settings)
        guard current != lastWritten else { return }   // 翻页之类不影响小组件的变化不写盘
        do {
            try current.save()
            lastWritten = current
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            NSLog("写入小组件设置失败: \(error)")
        }
    }
}
