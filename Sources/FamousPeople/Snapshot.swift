import QuoteKit
import AppKit
import SwiftUI

/// 菜单栏图标在浅色和深色菜单栏上的样子，放大后用来检查造型。
private struct MenuBarIconPreview: View {
    var body: some View {
        HStack(spacing: 0) {
            Image(nsImage: MenuBarIcon.image).renderingMode(.template)
                .foregroundStyle(.black)
                .frame(width: 30, height: 24)
                .background(Color(white: 0.9))
            Image(nsImage: MenuBarIcon.image).renderingMode(.template)
                .foregroundStyle(.white)
                .frame(width: 30, height: 24)
                .background(Color(white: 0.14))
        }
    }
}

/// 离屏把主窗口和菜单栏弹窗渲染成 PNG，不需要屏幕录制权限。
/// 用法：FamousPeople --snapshot <输出目录> [--light] [人物 id ...]，不给 id 时渲染默认的几张。
/// 默认渲染深色，加 --light 渲染浅色（--light 不算人物 id）。
/// 每个 id 输出 main-<id>-zh、main-<id>-en、menubar-<id>-zh 三张；另外固定输出
/// menubar-icon（菜单栏图标放大图）、feature-* 几张（收藏状态、只看收藏、语录库的三种样子）、
/// widget-* 几张（三种尺寸的桌面小组件）和 settings-* 两张（设置窗口与菜单栏里的设置）。
/// 这里用的是不读写系统偏好的临时数据，不会动到真实的收藏和语言设置。
@MainActor
enum Snapshot {
    /// 本次渲染用的外观。ImageRenderer 默认浅色且不看 NSApp.appearance，所以每个根视图都显式设置。
    private static var scheme: ColorScheme = .dark

    static func run(outputDirectory: String) -> Int32 {
        let store = QuoteStore(persist: false)
        let settings = AppSettings(defaults: nil, applyToApp: false)
        let out = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        } catch {
            FileHandle.standardError.write(Data("创建输出目录失败: \(error)\n".utf8))
            return 1
        }

        let args = CommandLine.arguments
        let flag = args.firstIndex(of: "--snapshot") ?? 0
        let light = args.contains("--light")
        scheme = light ? .light : .dark
        var ids = Array(args.dropFirst(flag + 2)).filter { $0 != "--light" }
        if ids.isEmpty { ids = ["einstein", "luxun", "churchill", "libai"] }

        var failures = 0
        failures += save(MenuBarIconPreview(), to: out.appendingPathComponent("menubar-icon.png"), scale: 12)

        for id in ids {
            guard let index = store.quotes.firstIndex(where: { $0.id == id }) else {
                FileHandle.standardError.write(Data("没有这个人物 id: \(id)\n".utf8))
                failures += 1
                continue
            }
            store.index = index

            store.chineseFirst = true
            failures += save(mainWindow(store), to: out.appendingPathComponent("main-\(id)-zh.png"))
            failures += save(MenuBarView(interactive: false).environmentObject(store).environmentObject(settings),
                             to: out.appendingPathComponent("menubar-\(id)-zh.png"))

            store.chineseFirst = false
            failures += save(mainWindow(store), to: out.appendingPathComponent("main-\(id)-en.png"))
        }
        store.chineseFirst = true

        failures += renderFeatures(store: store, settings: settings, to: out)
        failures += renderWidgets(store: store, to: out)
        failures += renderSettings(store: store, settings: settings, to: out)
        return failures == 0 ? 0 : 1
    }

    /// 收藏相关的几种状态各出一张图。
    private static func renderFeatures(store: QuoteStore, settings: AppSettings, to out: URL) -> Int {
        var failures = 0
        // 语录库：还没有任何收藏时的收藏分页
        failures += save(mainWindow(store, showLibrary: true, libraryStartsOnFavorites: true),
                         to: out.appendingPathComponent("feature-library-empty.png"))

        // 收藏几句，停在其中一句上
        let picks = ["einstein", "luxun", "jobs", "libai", "mandela"]
        for quote in store.quotes where picks.contains(quote.id) { store.toggleFavorite(quote) }
        if let index = store.quotes.firstIndex(where: { $0.id == "luxun" }) { store.index = index }

        failures += save(mainWindow(store), to: out.appendingPathComponent("feature-favorited.png"))
        failures += save(MenuBarView(interactive: false).environmentObject(store).environmentObject(settings),
                         to: out.appendingPathComponent("feature-menubar-favorited.png"))
        failures += save(mainWindow(store, showLibrary: true),
                         to: out.appendingPathComponent("feature-library-all.png"))
        failures += save(mainWindow(store, showLibrary: true, libraryStartsOnFavorites: true),
                         to: out.appendingPathComponent("feature-library-favorites.png"))

        store.setFavoritesOnly(true)
        failures += save(mainWindow(store), to: out.appendingPathComponent("feature-favorites-only.png"))
        store.setFavoritesOnly(false)
        return failures
    }

    /// 桌面小组件：挑几句长短、古今、有无照片各不相同的，三种尺寸各出一张，中英各一组。
    private static func renderWidgets(store: QuoteStore, to out: URL) -> Int {
        var failures = 0
        let samples = ["naval", "churchill", "libai", "jobs2", "mencius", "naval8"]
        for id in samples {
            guard let quote = store.quotes.first(where: { $0.id == id }) else {
                failures += 1
                continue
            }
            for (lang, zh) in [("zh", true), ("en", false)] {
                let row = HStack(alignment: .top, spacing: 24) {
                    ForEach(WidgetSize.allCases, id: \.self) { size in
                        widget(quote, size: size, chineseFirst: zh, showPortrait: true)
                    }
                    widget(quote, size: .medium, chineseFirst: zh, showPortrait: false)
                }
                .padding(24)
                .background(Color(white: 0.32))
                failures += save(row, to: out.appendingPathComponent("widget-\(id)-\(lang).png"))
            }
        }
        return failures
    }

    private static func widget(_ quote: Quote, size: WidgetSize, chineseFirst: Bool, showPortrait: Bool) -> some View {
        WidgetCardView(quote: quote,
                       image: PortraitCache.shared.image(for: quote.portraitID),
                       dimming: PortraitCache.shared.dimming(for: quote.portraitID),
                       size: size, chineseFirst: chineseFirst, showPortrait: showPortrait)
            .frame(width: size.previewSize.width, height: size.previewSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// 设置界面是系统原生控件，ImageRenderer 画不出来，改为放进不上屏的窗口里抓图。
    private static func renderSettings(store: QuoteStore, settings: AppSettings, to out: URL) -> Int {
        var failures = 0
        failures += saveViaWindow(SettingsView().environmentObject(store).environmentObject(settings),
                                  size: CGSize(width: 460, height: 700),
                                  to: out.appendingPathComponent("settings-window.png"))
        failures += saveViaWindow(MenuBarView(interactive: false, showSettings: true)
                                    .environmentObject(store).environmentObject(settings),
                                  size: CGSize(width: 348, height: 510),
                                  to: out.appendingPathComponent("settings-menubar.png"))
        return failures
    }

    private static func saveViaWindow(_ view: some View, size: CGSize, to url: URL) -> Int {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme))
        hosting.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: CGRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .light ? .aqua : .darkAqua)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        // 让 SwiftUI 跑完一轮布局再抓
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            FileHandle.standardError.write(Data("渲染失败: \(url.lastPathComponent)\n".utf8))
            return 1
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { return 1 }
        do {
            try data.write(to: url)
            print("已渲染 \(url.path)  \(rep.pixelsWide)x\(rep.pixelsHigh)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("写入失败: \(error)\n".utf8))
            return 1
        }
    }

    private static func mainWindow(_ store: QuoteStore, showLibrary: Bool = false,
                                   libraryStartsOnFavorites: Bool = false) -> some View {
        MainWindowView(interactive: false, showLibrary: showLibrary,
                       libraryStartsOnFavorites: libraryStartsOnFavorites)
            .environmentObject(store)
            .frame(width: 1040, height: 680)
    }

    private static func save(_ view: some View, to url: URL, scale: CGFloat = 2) -> Int {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = scale
        guard let cgImage = renderer.cgImage else {
            FileHandle.standardError.write(Data("渲染失败: \(url.lastPathComponent)\n".utf8))
            return 1
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        guard let data = rep.representation(using: .png, properties: [:]) else { return 1 }
        do {
            try data.write(to: url)
            print("已渲染 \(url.path)  \(cgImage.width)x\(cgImage.height)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("写入失败: \(error)\n".utf8))
            return 1
        }
    }
}
