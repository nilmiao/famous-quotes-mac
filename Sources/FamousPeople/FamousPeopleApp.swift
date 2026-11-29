import QuoteKit
import AppKit
import SwiftUI

/// 应用启动前按设置决定要不要程序坞图标，避免先闪一下再消失。
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        let show = UserDefaults.standard.object(forKey: "showDockIcon") as? Bool ?? true
        NSApp.setActivationPolicy(show ? .regular : .accessory)
        let saved = UserDefaults.standard.string(forKey: "appearance").flatMap(AppAppearance.init(rawValue:)) ?? .system
        AppSettings.applyAppearance(saved)
    }
}

struct FamousPeopleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store: QuoteStore
    @StateObject private var settings: AppSettings
    private let bridge: WidgetBridge
    private let desktopCard: DesktopCardController

    init() {
        let store = QuoteStore()
        let settings = AppSettings()
        _store = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: settings)
        bridge = WidgetBridge(store: store, settings: settings)
        desktopCard = DesktopCardController(store: store, settings: settings)
    }

    var body: some Scene {
        Window("名人名言", id: "main") {
            MainWindowView()
                .environmentObject(store)
                .environmentObject(settings)
                // 小组件点击：famouspeople://quote/<id>，跳到那一句
                .onOpenURL { url in
                    if let id = QuoteLibrary.quoteID(from: url) { store.jump(toID: id) }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1040, height: 680)
        .handlesExternalEvents(matching: ["quote"])

        Settings {
            SettingsView()
                .environmentObject(store)
                .environmentObject(settings)
        }

        // 不能直接绑 $settings.showMenuBarIcon：MenuBarExtra 每次刷新都会把当前值写回来，
        // 而 @Published 只要被赋值就发通知（值没变也发），会引起整个界面重算、再写回，死循环。
        MenuBarExtra(isInserted: Binding(get: { settings.showMenuBarIcon },
                                         set: { if $0 != settings.showMenuBarIcon { settings.showMenuBarIcon = $0 } })) {
            MenuBarView()
                .environmentObject(store)
                .environmentObject(settings)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

@main
enum Main {
    /// 正常启动应用；带 --snapshot <目录> 时改为离屏渲染几张界面截图后退出，用于验收界面；
    /// 带 --selftest 时跑收藏、翻页、小组件轮换与设置的自检后退出。
    @MainActor
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--selftest") {
            exit(SelfTest.run())
        }
        if let flag = args.firstIndex(of: "--snapshot"), flag + 1 < args.count {
            exit(Snapshot.run(outputDirectory: args[flag + 1]))
        }
        FamousPeopleApp.main()
    }
}
