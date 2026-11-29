import Foundation

/// 主程序写、小组件读的一份设置。小组件跑在沙盒里，读不到主程序的系统偏好，
/// 所以主程序把需要的状态写成一个 JSON 文件，小组件凭沙盒的只读例外去读它。
public struct WidgetSettings: Codable, Equatable, Sendable {
    /// 中文作大字还是英文作大字，跟随主程序的中 / EN 切换。
    public var chineseFirst = true
    /// 只轮换收藏的语录；收藏为空时自动退回全部。
    public var favoritesOnly = false
    public var favorites: [String] = []
    /// 多久换一句，单位分钟。
    public var intervalMinutes = 60
    /// 是否显示人物照片。
    public var showPortrait = true
    /// 外观偏好；非 system 时小组件固定用对应的浅色或深色。
    public var appearance: AppAppearance = .system

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case chineseFirst, favoritesOnly, favorites, intervalMinutes, showPortrait, appearance
    }

    /// 缺字段时用默认值，这样以后加新设置，旧文件也能读。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        chineseFirst = try c.decodeIfPresent(Bool.self, forKey: .chineseFirst) ?? true
        favoritesOnly = try c.decodeIfPresent(Bool.self, forKey: .favoritesOnly) ?? false
        favorites = try c.decodeIfPresent([String].self, forKey: .favorites) ?? []
        intervalMinutes = try c.decodeIfPresent(Int.self, forKey: .intervalMinutes) ?? 60
        showPortrait = try c.decodeIfPresent(Bool.self, forKey: .showPortrait) ?? true
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .system
    }

    /// 用户真实的主目录。沙盒里 NSHomeDirectory() 指向容器，这里要绕开它。
    public static var realHome: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }

    /// 和小组件沙盒例外里写的路径必须一致：~/Library/Application Support/FamousPeople/
    public static var directory: URL {
        realHome.appendingPathComponent("Library/Application Support/FamousPeople", isDirectory: true)
    }

    public static var fileURL: URL { directory.appendingPathComponent("widget-settings.json") }

    public static func load(from url: URL = fileURL) -> WidgetSettings {
        guard let data = try? Data(contentsOf: url),
              let settings = try? JSONDecoder().decode(WidgetSettings.self, from: data) else {
            return WidgetSettings()
        }
        return settings
    }

    public func save(to url: URL = WidgetSettings.fileURL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

/// 小组件按时间轮换语录的规则。同一时段算出来的永远是同一句，
/// 所以系统什么时候重建时间线都不会让语录乱跳。
public enum WidgetSchedule {
    /// 设置里可选的更换频率（分钟）。
    public static let intervals = [15, 30, 60, 180, 1440]

    public static func intervalLabel(_ minutes: Int) -> String {
        switch minutes {
        case 1440: return "每天"
        case 60: return "每小时"
        case let m where m >= 60: return "每 \(m / 60) 小时"
        default: return "每 \(minutes) 分钟"
        }
    }

    /// 参与轮换的语录：只看收藏且收藏不为空时只用收藏，否则用全部。
    public static func pool(_ quotes: [Quote], settings: WidgetSettings) -> [Quote] {
        guard settings.favoritesOnly else { return quotes }
        let favorites = Set(settings.favorites)
        let picked = quotes.filter { favorites.contains($0.id) }
        return picked.isEmpty ? quotes : picked
    }

    /// 某个时刻落在第几个时段。按本地时间切分，「每天」就是本地零点换。
    public static func slot(for date: Date, intervalMinutes: Int, timeZone: TimeZone = .current) -> Int {
        let length = Double(max(intervalMinutes, 1) * 60)
        let local = date.timeIntervalSince1970 + Double(timeZone.secondsFromGMT(for: date))
        return Int((local / length).rounded(.down))
    }

    public static func slotStart(_ slot: Int, intervalMinutes: Int, timeZone: TimeZone = .current) -> Date {
        let length = Double(max(intervalMinutes, 1) * 60)
        let local = Date(timeIntervalSince1970: Double(slot) * length)
        return local.addingTimeInterval(-Double(timeZone.secondsFromGMT(for: local)))
    }

    /// 第几个时段对应池子里的第几句。用一个和池子大小互质的步长跳着取，
    /// 一整轮下来每句恰好出现一次，又不会按列表顺序挨个往下走。
    public static func index(forSlot slot: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        var step = 7
        while gcd(step, count) != 1 { step += 1 }
        let raw = (slot % count) * step % count
        return (raw + count) % count
    }

    public static func quote(at date: Date, quotes: [Quote], settings: WidgetSettings,
                             timeZone: TimeZone = .current) -> Quote? {
        let pool = pool(quotes, settings: settings)
        guard !pool.isEmpty else { return nil }
        let s = slot(for: date, intervalMinutes: settings.intervalMinutes, timeZone: timeZone)
        return pool[index(forSlot: s, count: pool.count)]
    }

    /// 从 date 所在时段起，往后 count 个时段的（开始时间，语录）。
    public static func entries(from date: Date, count: Int, quotes: [Quote], settings: WidgetSettings,
                               timeZone: TimeZone = .current) -> [(date: Date, quote: Quote)] {
        let pool = pool(quotes, settings: settings)
        guard !pool.isEmpty, count > 0 else { return [] }
        let first = slot(for: date, intervalMinutes: settings.intervalMinutes, timeZone: timeZone)
        return (0..<count).map { offset in
            let s = first + offset
            // 第一条从「现在」开始显示，不用等到时段起点
            let start = offset == 0 ? date : slotStart(s, intervalMinutes: settings.intervalMinutes, timeZone: timeZone)
            return (start, pool[index(forSlot: s, count: pool.count)])
        }
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : gcd(b, a % b)
    }
}
