import QuoteKit
import AppKit
import Foundation

/// 资源目录：打包后是 .app/Contents/Resources，直接 swift run 时回退到仓库里的 Resources。
enum AppResources {
    static let root: URL = {
        if let bundled = Bundle.main.resourceURL,
           FileManager.default.fileExists(atPath: bundled.appendingPathComponent("quotes.json").path) {
            return bundled
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources")
    }()

    static func portraitURL(for id: String) -> URL {
        root.appendingPathComponent("Portraits").appendingPathComponent("\(id).jpg")
    }
}

/// 主程序用的肖像缓存，读应用资源里的原尺寸肖像。
enum PortraitCache {
    static let shared = PortraitStore(directory: AppResources.root.appendingPathComponent("Portraits"))
}

/// 照片来源。署名类授权（CC BY、CC BY-SA）要求标出作者和授权，卡片据此显示一行小字；
/// 公有领域和 CC0 的不显示。
final class PhotoCredits {
    static let shared = PhotoCredits()

    private struct Entry: Decodable {
        let id: String
        let author: String
        let license: String
        let attribution: Bool?
    }

    private let captions: [String: String]

    private init() {
        let url = AppResources.root.appendingPathComponent("CREDITS.json")
        let entries = (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        var result: [String: String] = [:]
        for entry in entries where entry.attribution == true {
            // 作者名可能很长；截断只截作者，授权名必须完整显示
            let author = entry.author.count > 30 ? String(entry.author.prefix(29)) + "…" : entry.author
            result[entry.id] = "Photo: \(author) · \(entry.license)"
        }
        captions = result
    }

    func caption(for id: String) -> String? { captions[id] }
}

final class QuoteStore: ObservableObject {
    @Published private(set) var quotes: [Quote]
    @Published var index: Int
    @Published var chineseFirst: Bool {
        didSet { defaults?.set(chineseFirst, forKey: Self.languageKey) }
    }
    /// 收藏的语录 id。存在系统偏好里，和应用包分开，更新应用不会丢。
    @Published private(set) var favorites: Set<String> {
        didSet { defaults?.set(favorites.sorted(), forKey: Self.favoritesKey) }
    }
    /// 打开后翻页、随机都只在收藏里走。
    @Published private(set) var favoritesOnly = false

    private static let languageKey = "chineseFirst"
    private static let favoritesKey = "favorites"
    /// 收藏和语言设置存到哪个偏好域；为 nil 时完全不落盘。
    private let defaults: UserDefaults?

    /// 正常运行用系统标准偏好。离屏截图和自检传 persist: false（不落盘）
    /// 或单独的临时偏好域，免得动到用户真实的收藏和语言设置。
    convenience init(persist: Bool = true) {
        self.init(defaults: persist ? .standard : nil)
    }

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let loaded = QuoteLibrary.load(from: AppResources.root.appendingPathComponent("quotes.json"))
        quotes = loaded.isEmpty ? [Self.fallback] : loaded
        chineseFirst = defaults?.object(forKey: Self.languageKey) as? Bool ?? true
        // 数据里已经删掉的条目不留在收藏里
        let known = Set(loaded.map(\.id))
        let saved = defaults?.stringArray(forKey: Self.favoritesKey) ?? []
        favorites = Set(saved).intersection(known)
        // 每天从不同的一张开始，同一天内重开应用看到的是同一句
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        index = day % max(loaded.count, 1)
    }

    var current: Quote { quotes[index] }

    func wrapped(_ i: Int) -> Int {
        let n = quotes.count
        return ((i % n) + n) % n
    }

    func quote(at i: Int) -> Quote { quotes[wrapped(i)] }

    // MARK: 收藏

    func isFavorite(_ quote: Quote) -> Bool { favorites.contains(quote.id) }

    func toggleFavorite(_ quote: Quote) {
        if favorites.contains(quote.id) {
            favorites.remove(quote.id)
        } else {
            favorites.insert(quote.id)
        }
        if favorites.isEmpty { favoritesOnly = false }
    }

    /// 切换「只看收藏」。打开时如果当前这张不在收藏里，直接跳到下一张收藏。
    func setFavoritesOnly(_ on: Bool) {
        guard on != favoritesOnly else { return }
        guard on else { favoritesOnly = false; return }
        guard !favorites.isEmpty else { return }
        favoritesOnly = true
        if !isFavorite(current) { index = neighbor(step: 1) }
    }

    /// 从语录库里点选某一条。选的不是收藏时顺带退出「只看收藏」，否则会翻不回它。
    func jump(to i: Int) {
        let target = wrapped(i)
        if favoritesOnly, !isFavorite(quotes[target]) { favoritesOnly = false }
        index = target
    }

    /// 按 id 跳到某一句（小组件点击打开时用）。找不到返回 false。
    @discardableResult
    func jump(toID id: String) -> Bool {
        guard let i = quotes.firstIndex(where: { $0.id == id }) else { return false }
        jump(to: i)
        return true
    }

    // MARK: 翻页

    /// 当前筛选下可以翻到的条目下标。
    var visibleIndices: [Int] {
        favoritesOnly ? quotes.indices.filter { favorites.contains(quotes[$0].id) } : Array(quotes.indices)
    }

    /// 往前或往后的相邻一张；只看收藏时跳过未收藏的。没有别的可去时返回当前下标。
    func neighbor(step: Int) -> Int {
        guard favoritesOnly else { return wrapped(index + step) }
        var i = index
        for _ in 0..<quotes.count {
            i = wrapped(i + step)
            if favorites.contains(quotes[i].id) { return i }
        }
        return index
    }

    /// 某一条在当前筛选里的序号和总数，序号从 1 起；不在筛选里时序号为 0。
    func position(of i: Int) -> (position: Int, total: Int) {
        guard favoritesOnly else { return (i + 1, quotes.count) }
        let visible = visibleIndices
        return ((visible.firstIndex(of: i) ?? -1) + 1, visible.count)
    }

    func randomOtherIndex() -> Int {
        visibleIndices.filter { $0 != index }.randomElement() ?? index
    }

    func copyCurrent() {
        let q = current
        let text = "\(q.zh)\n\(q.en)\n—— \(q.nameZh) \(q.nameEn)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private static let fallback = Quote(
        id: "missing", nameZh: "数据缺失", nameEn: "Data missing", years: "",
        roleZh: "", roleEn: "",
        zh: "没有读到 quotes.json，请检查应用资源目录。",
        en: "quotes.json could not be loaded from the app resources.",
        sourceZh: "", sourceEn: "")
}
