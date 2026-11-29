import QuoteKit
import Foundation

/// 收藏与翻页逻辑的自检。用法：FamousPeople --selftest，全部通过退出码为 0，否则为 1。
/// 逻辑部分用不落盘的临时数据，落盘部分用单独的临时偏好域并在结束时清掉，都不会动到真实的收藏。
/// 打包脚本每次打包前会跑一遍。
enum SelfTest {
    static func run() -> Int32 {
        var failures: [String] = []
        func check(_ condition: Bool, _ what: String) {
            if !condition { failures.append(what) }
        }

        let store = QuoteStore(persist: false)
        let n = store.quotes.count
        check(n >= 6, "名言数量至少 6 条才能测（当前 \(n)）")
        guard n >= 6 else { return report(failures) }

        // 不筛选时：相邻就是前后一条，首尾相接
        store.index = 0
        check(store.neighbor(step: 1) == 1, "不筛选时下一张应为第 2 条")
        check(store.neighbor(step: -1) == n - 1, "不筛选时第一条的上一张应为最后一条")
        check(store.position(of: 0) == (1, n), "不筛选时序号应为 1/\(n)")

        // 没有收藏时不能进入只看收藏
        store.setFavoritesOnly(true)
        check(!store.favoritesOnly, "没有收藏时不应进入只看收藏")

        // 收藏第 2、4、6 条
        let picked = [1, 3, 5]
        for i in picked { store.toggleFavorite(store.quotes[i]) }
        check(store.favorites.count == 3, "收藏三条后数量应为 3")
        check(store.isFavorite(store.quotes[3]) && !store.isFavorite(store.quotes[2]), "收藏标记应只落在选中的条目上")

        // 进入只看收藏：当前不是收藏，应跳到下一条收藏
        store.index = 2
        store.setFavoritesOnly(true)
        check(store.favoritesOnly, "有收藏时应能进入只看收藏")
        check(store.index == 3, "进入只看收藏时应从第 3 条跳到第 4 条（下一条收藏），实际在第 \(store.index + 1) 条")
        check(store.visibleIndices == picked, "只看收藏时可见条目应正好是收藏的三条")

        // 只在收藏里翻，且首尾相接
        var walked: [Int] = []
        for _ in 0..<4 {
            store.index = store.neighbor(step: 1)
            walked.append(store.index)
        }
        check(walked == [5, 1, 3, 5], "只看收藏时向后翻应为 6→2→4→6，实际 \(walked.map { $0 + 1 })")
        check(store.neighbor(step: -1) == 3, "只看收藏时向前翻应回到第 4 条")
        check(store.position(of: 3) == (2, 3), "第 4 条在收藏里应是 2/3")
        check(store.position(of: 0) == (0, 3), "未收藏的条目在收藏筛选里序号应为 0")

        // 随机只在收藏里挑，且不挑当前这条
        for _ in 0..<40 {
            let pick = store.randomOtherIndex()
            check(picked.contains(pick) && pick != store.index, "只看收藏时随机到了不该到的第 \(pick + 1) 条")
        }

        // 从语录库跳到未收藏的条目：应退出只看收藏
        store.jump(to: 0)
        check(store.index == 0 && !store.favoritesOnly, "跳到未收藏的条目应退出只看收藏")
        // 跳到收藏的条目：保持只看收藏
        store.setFavoritesOnly(true)
        store.jump(to: 5)
        check(store.index == 5 && store.favoritesOnly, "跳到已收藏的条目应保持只看收藏")

        // 只剩一条收藏：无处可翻，随机也留在原地
        store.toggleFavorite(store.quotes[1])
        store.toggleFavorite(store.quotes[3])
        check(store.neighbor(step: 1) == 5 && store.neighbor(step: -1) == 5, "只剩一条收藏时前后都应是它自己")
        check(store.randomOtherIndex() == 5, "只剩一条收藏时随机应留在原地")

        // 取消最后一条收藏：自动退出只看收藏
        store.toggleFavorite(store.quotes[5])
        check(store.favorites.isEmpty && !store.favoritesOnly, "取消最后一条收藏后应自动退出只看收藏")

        // 数据完整性：每条都找得到肖像，共用肖像的条目指向正确
        for quote in store.quotes where PortraitCache.shared.image(for: quote.portraitID) == nil {
            failures.append("\(quote.id) 找不到肖像 \(quote.portraitID).jpg")
        }
        if let second = store.quotes.first(where: { $0.id == "jobs2" }) {
            check(second.portraitID == "jobs", "jobs2 应共用 jobs 的肖像")
        }

        // 落盘：用一个独立的临时偏好域真实写一次，再用新的实例读回来，模拟重开应用
        let suite = "local.famouspeople.selftest"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        if let scratch = UserDefaults(suiteName: suite) {
            let first = QuoteStore(defaults: scratch)
            check(first.favorites.isEmpty, "全新偏好域里不应有收藏")
            first.toggleFavorite(first.quotes[2])
            first.toggleFavorite(first.quotes[4])
            first.toggleFavorite(first.quotes[2])
            first.chineseFirst = false
            let reopened = QuoteStore(defaults: scratch)
            check(reopened.favorites == [first.quotes[4].id], "重开后收藏应只剩第 5 条，实际 \(reopened.favorites.sorted())")
            check(reopened.chineseFirst == false, "重开后语言设置应保持为英文优先")
            // 数据里已不存在的 id 不应留在收藏里
            scratch.set([first.quotes[4].id, "no-such-quote"], forKey: "favorites")
            check(QuoteStore(defaults: scratch).favorites == [first.quotes[4].id], "收藏里不存在的 id 应被清掉")
        } else {
            failures.append("创建临时偏好域失败")
        }
        UserDefaults.standard.removePersistentDomain(forName: suite)

        // ---- 小组件轮换 ----
        let all = store.quotes
        var ws = WidgetSettings()
        ws.intervalMinutes = 60
        let utc = TimeZone(identifier: "UTC")!
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let a = WidgetSchedule.quote(at: t0, quotes: all, settings: ws, timeZone: utc)
        let b = WidgetSchedule.quote(at: t0.addingTimeInterval(59 * 60 - 1), quotes: all, settings: ws, timeZone: utc)
        let c = WidgetSchedule.quote(at: t0.addingTimeInterval(3600), quotes: all, settings: ws, timeZone: utc)
        check(a != nil && a == b, "同一个小时内小组件应显示同一句")
        check(a != c, "下一个小时应换一句")
        let round = WidgetSchedule.entries(from: t0, count: all.count, quotes: all, settings: ws, timeZone: utc)
        check(Set(round.map(\.quote.id)).count == all.count, "一整轮 \(all.count) 个时段应每句恰好出现一次，实际 \(Set(round.map(\.quote.id)).count) 句")
        if round.count > 2 {
            let firstGap = round[1].date.timeIntervalSince(round[0].date)
            let secondGap = round[2].date.timeIntervalSince(round[1].date)
            check(firstGap <= 3600 && secondGap == 3600, "相邻条目应相隔一个时段")
        }
        ws.favoritesOnly = true
        check(WidgetSchedule.pool(all, settings: ws).count == all.count, "只轮换收藏但没有收藏时应退回全部")
        ws.favorites = [all[3].id, all[7].id, "no-such-quote"]
        let favPool = WidgetSchedule.pool(all, settings: ws)
        check(favPool.map(\.id) == [all[3].id, all[7].id], "只轮换收藏时应只用存在的收藏")
        let favRound = WidgetSchedule.entries(from: t0, count: 6, quotes: all, settings: ws, timeZone: utc)
        check(favRound.allSatisfy { [all[3].id, all[7].id].contains($0.quote.id) }, "只轮换收藏时不应出现别的语录")
        ws.intervalMinutes = 1440
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        // 上海时间 23:59 和次日 00:01 应该是两句，23:59 和 00:01 前一天的 08:00 是同一句
        let dayStartUTC: TimeInterval = 1_800_000_000 - 1_800_000_000.truncatingRemainder(dividingBy: 86_400)
        let lateNight = Date(timeIntervalSince1970: dayStartUTC + 15 * 3600 + 59 * 60) // UTC 15:59 = 上海 23:59
        let morning = lateNight.addingTimeInterval(-15 * 3600)
        let afterMidnight = lateNight.addingTimeInterval(120)
        check(WidgetSchedule.slot(for: lateNight, intervalMinutes: 1440, timeZone: shanghai)
              == WidgetSchedule.slot(for: morning, intervalMinutes: 1440, timeZone: shanghai), "「每天」应按本地日期换：同一天应同一时段")
        check(WidgetSchedule.slot(for: lateNight, intervalMinutes: 1440, timeZone: shanghai)
              != WidgetSchedule.slot(for: afterMidnight, intervalMinutes: 1440, timeZone: shanghai), "「每天」应在本地零点换句")

        // ---- 小组件设置文件 ----
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("famouspeople-selftest-\(UUID().uuidString).json")
        var saved = WidgetSettings()
        saved.chineseFirst = false
        saved.favorites = ["naval"]
        saved.intervalMinutes = 30
        saved.showPortrait = false
        do {
            try saved.save(to: tmp)
            check(WidgetSettings.load(from: tmp) == saved, "小组件设置写入再读回应一致")
            try Data(#"{"intervalMinutes": 15}"#.utf8).write(to: tmp)
            let partial = WidgetSettings.load(from: tmp)
            check(partial.intervalMinutes == 15 && partial.chineseFirst && partial.showPortrait, "旧版设置文件缺字段时应补默认值")
        } catch {
            failures.append("小组件设置文件读写失败：\(error)")
        }
        try? FileManager.default.removeItem(at: tmp)
        check(WidgetSettings.load(from: tmp) == WidgetSettings(), "设置文件不存在时应得到默认设置")
        check(WidgetSettings.fileURL.path.hasSuffix("/Library/Application Support/FamousPeople/widget-settings.json")
              && !WidgetSettings.fileURL.path.contains("/Containers/"), "设置文件应在真实主目录下：\(WidgetSettings.fileURL.path)")

        // ---- 小组件点击链接 ----
        if let naval = all.first(where: { $0.id == "naval" }) {
            let url = QuoteLibrary.url(for: naval)
            check(QuoteLibrary.quoteID(from: url) == "naval", "famouspeople 链接应能解析回 id")
            check(store.jump(toID: "naval") && store.current.id == "naval", "按 id 跳转应停在那一句")
        } else {
            failures.append("数据里应有纳瓦尔（naval）")
        }
        check(QuoteLibrary.quoteID(from: URL(string: "https://example.com/quote/naval")!) == nil, "别的链接不应被当成语录链接")
        check(!store.jump(toID: "no-such-quote"), "跳到不存在的 id 应返回 false")
        check(all.filter { $0.portraitID == "naval" }.count >= 8, "纳瓦尔应至少有 8 句")

        // ---- 桌面卡片 ----
        let card = DesktopCardModel(ticking: false)
        var cardSettings = WidgetSettings()
        cardSettings.intervalMinutes = 60
        card.setNow(t0)
        let auto = card.quote(from: all, settings: cardSettings)
        card.step(1, settings: cardSettings)
        let next = card.quote(from: all, settings: cardSettings)
        check(next != auto && next == WidgetSchedule.quote(at: t0.addingTimeInterval(3600), quotes: all, settings: cardSettings, timeZone: .current),
              "桌面卡片「下一句」应等于下一个时段的那句")
        card.step(-1, settings: cardSettings)
        check(card.quote(from: all, settings: cardSettings) == auto, "「下一句」再「上一句」应回到原来那句")
        card.step(1, settings: cardSettings)
        card.setNow(t0.addingTimeInterval(3600))
        check(card.quote(from: all, settings: cardSettings) == next, "进入下一时段后手动偏移应清零，显示该时段自己的那句")

        // ---- 应用设置 ----
        let app = AppSettings(defaults: nil, applyToApp: false)
        app.showMenuBarIcon = false
        check(app.showDockIcon, "关掉菜单栏图标时程序坞图标必须保留")
        app.showDockIcon = false
        check(app.showMenuBarIcon, "关掉程序坞图标时菜单栏图标必须自动恢复")
        check(app.showMenuBarIcon || app.showDockIcon, "菜单栏和程序坞至少留一个入口")
        check(WidgetBridge.snapshot(store: store, settings: app).intervalMinutes == app.widgetInterval, "写给小组件的频率应与设置一致")

        // ---- 外观 ----
        for (name, palette) in [("深色", Theme.dark), ("浅色", Theme.light)] {
            let textContrast = Palette.contrast(palette.text, palette.surface)
            let accentContrast = Palette.contrast(palette.accent, palette.surface)
            check(textContrast >= 7, "\(name)主文字对卡片底的对比度应 >= 7，实际 \(String(format: "%.2f", textContrast))")
            check(accentContrast >= 4, "\(name)点缀色对卡片底的对比度应 >= 4，实际 \(String(format: "%.2f", accentContrast))")
        }
        check(Palette.contrast(RGB(0, 0, 0), RGB(1, 1, 1)) > 20.9 && Palette.contrast(RGB(1, 1, 1), RGB(1, 1, 1)) == 1,
              "对比度公式应满足黑白 21、同色 1")
        for appearance in AppAppearance.allCases {
            check(AppAppearance(rawValue: appearance.rawValue) == appearance, "外观 \(appearance) 的 rawValue 应能往返")
        }
        check(AppAppearance.system.colorScheme == nil && AppAppearance.light.colorScheme == .light
              && AppAppearance.dark.colorScheme == .dark, "外观到 colorScheme 的映射应为 nil / light / dark")
        let appearanceSuite = "local.famouspeople.selftest.appearance"
        UserDefaults.standard.removePersistentDomain(forName: appearanceSuite)
        if let scratch = UserDefaults(suiteName: appearanceSuite) {
            let first = AppSettings(defaults: scratch, applyToApp: false)
            check(first.appearance == .system, "全新偏好域里外观应为跟随系统")
            first.appearance = .light
            check(AppSettings(defaults: scratch, applyToApp: false).appearance == .light, "设置浅色后新实例应读回浅色")
            first.appearance = .dark
            check(AppSettings(defaults: scratch, applyToApp: false).appearance == .dark, "设置深色后新实例应读回深色")
            check(WidgetBridge.snapshot(store: store, settings: first).appearance == .dark, "写给小组件的外观应与设置一致")
        } else {
            failures.append("创建外观临时偏好域失败")
        }
        UserDefaults.standard.removePersistentDomain(forName: appearanceSuite)
        if let old = try? JSONDecoder().decode(WidgetSettings.self, from: Data(#"{"intervalMinutes": 15}"#.utf8)) {
            check(old.appearance == .system, "旧版设置文件缺 appearance 字段时应解码为跟随系统")
        } else {
            failures.append("缺 appearance 字段的旧设置文件应能解码")
        }
        var withAppearance = WidgetSettings()
        withAppearance.appearance = .light
        if let data = try? JSONEncoder().encode(withAppearance),
           let back = try? JSONDecoder().decode(WidgetSettings.self, from: data) {
            check(back.appearance == .light, "小组件设置里的外观应能写入再读回")
        } else {
            failures.append("带 appearance 的小组件设置编解码失败")
        }

        return report(failures)
    }

    private static func report(_ failures: [String]) -> Int32 {
        if failures.isEmpty {
            print("自检通过")
            return 0
        }
        print("自检未通过，\(failures.count) 项：")
        for failure in failures { print("  - \(failure)") }
        return 1
    }
}
