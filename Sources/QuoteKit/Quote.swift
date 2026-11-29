import AppKit
import Foundation

public struct Quote: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let nameZh: String
    public let nameEn: String
    public let years: String
    public let roleZh: String
    public let roleEn: String
    public let zh: String
    public let en: String
    public let sourceZh: String
    public let sourceEn: String
    /// 同一个人的又一句话时，指向提供肖像的那一条的 id。
    public var portrait: String? = nil

    /// 肖像和照片署名都按这个 id 找。
    public var portraitID: String { portrait ?? id }

    public init(id: String, nameZh: String, nameEn: String, years: String, roleZh: String, roleEn: String,
                zh: String, en: String, sourceZh: String, sourceEn: String, portrait: String? = nil) {
        self.id = id
        self.nameZh = nameZh
        self.nameEn = nameEn
        self.years = years
        self.roleZh = roleZh
        self.roleEn = roleEn
        self.zh = zh
        self.en = en
        self.sourceZh = sourceZh
        self.sourceEn = sourceEn
        self.portrait = portrait
    }
}

public enum QuoteLibrary {
    /// 读取 quotes.json；文件缺失或格式不对时返回空数组，由调用方决定怎么兜底。
    public static func load(from url: URL) -> [Quote] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Quote].self, from: data)) ?? []
    }

    /// 打开主程序并跳到某一句的链接，小组件点击时用。
    public static func url(for quote: Quote) -> URL {
        URL(string: "famouspeople://quote/\(quote.id)")!
    }

    /// 从 famouspeople://quote/<id> 里取出 id，不是这种链接时返回 nil。
    public static func quoteID(from url: URL) -> String? {
        guard url.scheme == "famouspeople", url.host == "quote" else { return nil }
        let id = url.pathComponents.dropFirst().first ?? ""
        return id.isEmpty ? nil : id
    }
}

/// 按目录加载肖像并缓存。主程序和小组件各用各的目录（小组件里是缩小过的副本）。
/// 小组件的时间线在后台线程生成，所以内部加了锁。
public final class PortraitStore: @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()
    private var images: [String: NSImage] = [:]
    private var missing: Set<String> = []
    private var dimmings: [String: Double] = [:]

    public init(directory: URL) {
        self.directory = directory
    }

    public func image(for id: String) -> NSImage? {
        lock.lock()
        defer { lock.unlock() }
        return imageLocked(for: id)
    }

    private func imageLocked(for id: String) -> NSImage? {
        if let hit = images[id] { return hit }
        if missing.contains(id) { return nil }
        guard let image = NSImage(contentsOf: directory.appendingPathComponent("\(id).jpg")) else {
            missing.insert(id)
            return nil
        }
        images[id] = image
        return image
    }

    /// 浅底的画像（水墨、素描）整块偏亮，和暗调照片放一起会抢文字。
    /// 按平均亮度算一个压暗量，把整体亮度拉到和照片相近的水平；本来就暗的返回 0。
    public func dimming(for id: String) -> Double {
        lock.lock()
        defer { lock.unlock() }
        if let hit = dimmings[id] { return hit }
        var result = 0.0
        if let cg = imageLocked(for: id)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
           let context = CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 16,
                                   space: CGColorSpaceCreateDeviceGray(),
                                   bitmapInfo: CGImageAlphaInfo.none.rawValue) {
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: 16, height: 16))
            if let data = context.data {
                let pixels = data.bindMemory(to: UInt8.self, capacity: 256)
                let average = (0..<256).reduce(0.0) { $0 + Double(pixels[$1]) } / 256 / 255
                let target = 0.30
                if average > target { result = min(1 - target / average, 0.55) }
            }
        }
        dimmings[id] = result
        return result
    }
}
