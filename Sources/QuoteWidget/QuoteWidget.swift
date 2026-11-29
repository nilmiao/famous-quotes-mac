import QuoteKit
import SwiftUI
import WidgetKit

/// 桌面小组件扩展。语录和缩小过的肖像打包在扩展自己的 Resources 里；
/// 收藏、语言和轮换设置从主程序写的 widget-settings.json 读（见 WidgetSettings）。

struct QuoteEntry: TimelineEntry {
    let date: Date
    let quote: Quote
    let settings: WidgetSettings
}

private enum WidgetData {
    static let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
    static let quotes = QuoteLibrary.load(from: resources.appendingPathComponent("quotes.json"))
    static let portraits = PortraitStore(directory: resources.appendingPathComponent("Portraits"))

    static let fallback = Quote(id: "missing", nameZh: "名人名言", nameEn: "Quotes", years: "",
                                roleZh: "", roleEn: "",
                                zh: "打开主程序看看今天的语录。", en: "Open the app for today's quote.",
                                sourceZh: "", sourceEn: "")
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> QuoteEntry {
        QuoteEntry(date: .now, quote: WidgetData.quotes.first ?? WidgetData.fallback, settings: WidgetSettings())
    }

    func getSnapshot(in context: Context, completion: @escaping (QuoteEntry) -> Void) {
        let settings = WidgetSettings.load()
        let quote = WidgetSchedule.quote(at: .now, quotes: WidgetData.quotes, settings: settings) ?? WidgetData.fallback
        completion(QuoteEntry(date: .now, quote: quote, settings: settings))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuoteEntry>) -> Void) {
        let settings = WidgetSettings.load()
        // 一次排够约一天的条目（至少 4 条、最多 96 条），排完再让系统来要下一批
        let count = min(max(1440 / max(settings.intervalMinutes, 1), 4), 96)
        var entries = WidgetSchedule.entries(from: .now, count: count, quotes: WidgetData.quotes, settings: settings)
            .map { QuoteEntry(date: $0.date, quote: $0.quote, settings: settings) }
        if entries.isEmpty {
            entries = [QuoteEntry(date: .now, quote: WidgetData.fallback, settings: settings)]
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct QuoteWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuoteEntry

    private var size: WidgetSize {
        switch family {
        case .systemSmall: return .small
        case .systemLarge, .systemExtraLarge: return .large
        default: return .medium
        }
    }

    var body: some View {
        if let scheme = entry.settings.appearance.colorScheme {
            card.environment(\.colorScheme, scheme)
        } else {
            card
        }
    }

    private var card: some View {
        let id = entry.quote.portraitID
        return WidgetCardView(quote: entry.quote,
                       image: WidgetData.portraits.image(for: id),
                       dimming: WidgetData.portraits.dimming(for: id),
                       size: size,
                       chineseFirst: entry.settings.chineseFirst,
                       showPortrait: entry.settings.showPortrait)
            .widgetURL(QuoteLibrary.url(for: entry.quote))
            .containerBackground(Theme.surface, for: .widget)
    }
}

@main
struct QuoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuoteWidget", provider: Provider()) { entry in
            QuoteWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("名人名言")
        .description("按设定的频率轮换一句名言，点一下打开这一句。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
