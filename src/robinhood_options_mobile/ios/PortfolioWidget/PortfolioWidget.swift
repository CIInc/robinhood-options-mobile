import WidgetKit
import SwiftUI
import AppIntents

// MARK: - App Intents

// Removed AppIntent approach - using widgetURL instead for simplicity
import Intents

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> SimpleEntry {
        SimpleEntry(
            date: Date(),
            equity: 0.0,
            change: 0.0,
            changePercent: 0.0,
            balancesHidden: false,
            marketStatus: "OPEN",
            marketStatusLabel: "Open",
            lastUpdatedMillis: nil
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (SimpleEntry) -> ()) {
        let entry = SimpleEntry(
            date: Date(),
            equity: 12345.67,
            change: 123.45,
            changePercent: 0.01,
            balancesHidden: false,
            marketStatus: "OPEN",
            marketStatusLabel: "Open",
            lastUpdatedMillis: Date().timeIntervalSince1970 * 1000
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> ()) {
        let userDefaults = UserDefaults(suiteName: "group.com.robinhood_options_mobile")
        let balancesHidden = userDefaults?.bool(forKey: "portfolio_balances_hidden") ?? false
        let equity = balancesHidden ? 0.0 : (userDefaults?.double(forKey: "portfolio_equity") ?? 0.0)
        let change = balancesHidden ? 0.0 : (userDefaults?.double(forKey: "portfolio_change") ?? 0.0)
        let changePercent = userDefaults?.double(forKey: "portfolio_change_percent") ?? 0.0
        let marketStatus = userDefaults?.string(forKey: "market_status") ?? "CLOSED"
        let marketStatusLabel = userDefaults?.string(forKey: "market_status_label") ?? "Closed"
        let lastUpdatedRaw = userDefaults?.double(forKey: "portfolio_last_updated_ms") ?? 0
        let lastUpdatedMillis = lastUpdatedRaw > 0 ? lastUpdatedRaw : nil

        let entry = SimpleEntry(
            date: Date(),
            equity: equity,
            change: change,
            changePercent: changePercent,
            balancesHidden: balancesHidden,
            marketStatus: marketStatus,
            marketStatusLabel: marketStatusLabel,
            lastUpdatedMillis: lastUpdatedMillis,
            relevance: TimelineEntryRelevance(score: {
                switch marketStatus {
                case "OPEN": return 80
                case "PRE_MKT", "AFTER_HRS": return 50
                default: return 15
                }
            }())
        )

        // Update every 15 minutes, though the app will trigger updates manually
        let nextUpdateDate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdateDate))
        completion(timeline)
    }
}

struct SimpleEntry: TimelineEntry {
    let date: Date
    let equity: Double
    let change: Double
    let changePercent: Double
    var balancesHidden: Bool = false
    var marketStatus: String = "CLOSED"
    var marketStatusLabel: String = "Closed"
    var lastUpdatedMillis: Double? = nil
    var relevance: TimelineEntryRelevance? = nil

    var statusColor: Color {
        switch marketStatus {
        case "OPEN": return .green
        case "PRE_MKT", "AFTER_HRS": return .orange
        default: return .secondary
        }
    }

    var formattedLastUpdated: String? {
        guard let ms = lastUpdatedMillis, ms > 0 else { return nil }
        let updated = Date(timeIntervalSince1970: ms / 1000.0)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: updated, relativeTo: date)
    }
}

struct PortfolioWidgetEntryView : View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var widgetFamily

    var body: some View {
        if #available(iOS 16.0, *) {
            switch widgetFamily {
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            default:
                homeScreenView
            }
        } else {
            homeScreenView
        }
    }

    @available(iOS 16.0, *)
    private var accessoryCircularView: some View {
        let pct = entry.changePercent * 100
        let sign = pct >= 0 ? "+" : ""
        return ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: pct >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 11, weight: .bold))
                Text(String(format: "%@%.1f%%", sign, pct))
                    .font(.system(size: 12, weight: .bold))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(entry.marketStatus == "OPEN" ? "LIVE" : "CLSD")
                    .font(.system(size: 7, weight: .semibold))
                    .opacity(0.75)
            }
            .padding(4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: "Portfolio daily change %@%.2f percent, market %@", sign, pct, entry.marketStatusLabel))
    }

    @available(iOS 16.0, *)
    private var accessoryRectangularView: some View {
        let pct = entry.changePercent * 100
        let sign = pct >= 0 ? "+" : ""
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text("RealizeAlpha")
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(entry.marketStatusLabel)
                    .font(.system(size: 8, weight: .semibold))
                    .opacity(0.8)
            }
            Text(entry.balancesHidden ? "$••••••" : String(format: "$%.2f", entry.equity))
                .font(.system(size: 15, weight: .bold))
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            HStack(spacing: 4) {
                Image(systemName: pct >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.system(size: 9, weight: .bold))
                Text(String(format: "%@%.2f%%", sign, pct))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            entry.balancesHidden
                ? String(format: "Portfolio balance hidden, daily change %@%.2f percent, market %@", sign, pct, entry.marketStatusLabel)
                : String(format: "Portfolio value $%.2f, daily change %@%.2f percent, market %@", entry.equity, sign, pct, entry.marketStatusLabel)
        )
    }

    @available(iOS 16.0, *)
    private var accessoryInlineView: some View {
        let pct = entry.changePercent * 100
        let sign = pct >= 0 ? "+" : ""
        return Label(
            entry.balancesHidden
                ? String(format: "RA %@%.2f%%", sign, pct)
                : String(format: "RA $%.0f (%@%.1f%%)", entry.equity, sign, pct),
            systemImage: pct >= 0 ? "arrow.up.right" : "arrow.down.right"
        )
    }

    private var homeScreenView: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Header with app name, market-hours badge & stale indicator
            HStack(spacing: 4) {
                Circle()
                    .fill(Color.blue.opacity(0.8))
                    .frame(width: 8, height: 8)
                Text("RealizeAlpha")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                HStack(spacing: 3) {
                    Circle()
                        .fill(entry.statusColor)
                        .frame(width: 5, height: 5)
                    Text(entry.marketStatusLabel)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(entry.statusColor.opacity(0.12))
                .cornerRadius(6)
                if #available(iOS 17.0, *) {
                    Button(intent: ToggleBalanceMaskIntent()) {
                        Image(systemName: entry.balancesHidden ? "eye.slash.fill" : "eye.fill")
                            .font(.system(size: 9))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(entry.balancesHidden ? "Show portfolio balance" : "Hide portfolio balance")
                }
            }
            
            Spacer()
            
            // Main equity value with enhanced styling
            VStack(alignment: .leading, spacing: 2) {
                Text("Portfolio Value")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.8))
                    .textCase(.uppercase)
                    .tracking(0.5)
                
                Text(entry.balancesHidden ? "$••••••" : String(format: "$%.2f", entry.equity))
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.primary)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityLabel(entry.balancesHidden ? "Portfolio balance hidden" : String(format: "Portfolio value $%.2f", entry.equity))
            }
            
            // Change indicators with better layout
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Day Change")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary.opacity(0.7))
                    
                    HStack(spacing: 2) {
                        Image(systemName: entry.changePercent >= 0 ? "arrow.up" : "arrow.down")
                            .font(.system(size: 8))
                            .foregroundColor(entry.changePercent >= 0 ? .green : .red)
                        
                        Text(entry.balancesHidden ? "$••••••" : String(format: "$%.2f", entry.change))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(entry.changePercent >= 0 ? .green : .red)
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                    }
                }
                
                VStack(alignment: .leading, spacing: 1) {
                    Text("Change %")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary.opacity(0.7))
                    
                    Text(String(format: "%.2f%%", entry.changePercent * 100))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(entry.changePercent >= 0 ? .green : .red)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                }
            }

            if let updated = entry.formattedLastUpdated, entry.marketStatus != "OPEN" {
                Text("Updated \(updated)")
                    .font(.system(size: 8))
                    .foregroundColor(.secondary.opacity(0.75))
                    .lineLimit(1)
            }
        }
        .padding(16)
    }
}

struct PortfolioWidget: Widget {
    let kind: String = "PortfolioWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            if #available(iOS 17.0, *) {
                PortfolioWidgetEntryView(entry: entry)
                    .containerBackground(for: .widget) {
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color.blue.opacity(0.08),
                                Color.purple.opacity(0.04)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
            } else {
                PortfolioWidgetEntryView(entry: entry)
                    .background(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                Color.blue.opacity(0.08),
                                Color.purple.opacity(0.04)
                            ]),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        }
        .configurationDisplayName("Portfolio Summary")
        .description("Track your portfolio value and daily performance at a glance.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}

// MARK: - Watchlist Widget

struct WatchlistItem: Decodable, Hashable {
    let symbol: String
    let price: Double
    let changePercent: Double
}

struct WatchlistEntry: TimelineEntry {
    let date: Date
    let items: [WatchlistItem]
    let groupWatchlistName: String?
    let groupWatchlistId: String?
    let groupId: String?
}

struct WatchlistProvider: TimelineProvider {
    
    func placeholder(in context: Context) -> WatchlistEntry {
        WatchlistEntry(date: Date(), items: [
            WatchlistItem(symbol: "AAPL", price: 150.0, changePercent: 0.015),
            WatchlistItem(symbol: "TSLA", price: 250.0, changePercent: -0.02),
            WatchlistItem(symbol: "NVDA", price: 400.0, changePercent: 0.012),
            WatchlistItem(symbol: "MSFT", price: 300.0, changePercent: 0.005)
        ], groupWatchlistName: nil, groupWatchlistId: nil, groupId: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (WatchlistEntry) -> ()) {
        let entry = WatchlistEntry(date: Date(), items: [
            WatchlistItem(symbol: "AAPL", price: 150.0, changePercent: 0.015),
            WatchlistItem(symbol: "TSLA", price: 250.0, changePercent: -0.02),
            WatchlistItem(symbol: "MSFT", price: 300.0, changePercent: 0.005),
            WatchlistItem(symbol: "NVDA", price: 400.0, changePercent: 0.012)
        ], groupWatchlistName: nil, groupWatchlistId: nil, groupId: nil)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchlistEntry>) -> ()) {
        let userDefaults = UserDefaults(suiteName: "group.com.robinhood_options_mobile")
        var items: [WatchlistItem] = []
        var groupWatchlistName: String? = nil
        var groupWatchlistId: String? = nil
        var groupId: String? = nil
        
        // Check for group watchlist data first
        if let jsonString = userDefaults?.string(forKey: "group_watchlist_data"),
           let data = jsonString.data(using: .utf8) {
            do {
                items = try JSONDecoder().decode([WatchlistItem].self, from: data)
                groupWatchlistName = userDefaults?.string(forKey: "group_watchlist_name")
                groupWatchlistId = userDefaults?.string(forKey: "group_watchlist_id")
                groupId = userDefaults?.string(forKey: "group_watchlist_group_id")
            } catch {
                print("Error decoding group watchlist: \(error)")
            }
        }
        // Fall back to regular watchlist data if no group watchlist
        else if let jsonString = userDefaults?.string(forKey: "watchlist_data"),
           let data = jsonString.data(using: .utf8) {
            do {
                items = try JSONDecoder().decode([WatchlistItem].self, from: data)
            } catch {
                print("Error decoding watchlist: \(error)")
            }
        }
        
        let entry = WatchlistEntry(date: Date(), items: items, groupWatchlistName: groupWatchlistName, groupWatchlistId: groupWatchlistId, groupId: groupId)
        let nextUpdateDate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdateDate))
        completion(timeline)
    }
}

struct WatchlistWidgetEntryView: View {
    var entry: WatchlistProvider.Entry
    
    @Environment(\.widgetFamily) var widgetFamily
    
    var body: some View {
        VStack(alignment: .leading, spacing: widgetFamily == .systemSmall ? 6 : 8) {
            // Header
            HStack(spacing: 4) {
                Image(systemName: entry.groupWatchlistName != nil ? "person.2.fill" : "star.fill")
                    .font(.system(size: widgetFamily == .systemSmall ? 9 : 10))
                    .foregroundColor(entry.groupWatchlistName != nil ? .blue : .orange)
                Text(entry.groupWatchlistName ?? "Watchlist")
                    .font(.system(size: widgetFamily == .systemSmall ? 12 : 13, weight: .semibold))
                    .foregroundColor(.primary)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            
            if entry.items.isEmpty {
                VStack(spacing: widgetFamily == .systemSmall ? 4 : 6) {
                    Image(systemName: "list.bullet")
                        .font(.system(size: widgetFamily == .systemSmall ? 18 : 20))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("No symbols added")
                        .font(.system(size: widgetFamily == .systemSmall ? 10 : 11))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: widgetFamily == .systemSmall ? 3 : 4) {
                    ForEach(Array(entry.items.prefix(widgetFamily == .systemSmall ? 3 : 4).enumerated()), id: \.element.symbol) { index, item in
                        HStack(spacing: widgetFamily == .systemSmall ? 4 : 6) {
                            // Symbol
                            Text(item.symbol)
                                .font(.system(size: widgetFamily == .systemSmall ? 12 : 13, weight: .semibold))
                                .foregroundColor(.primary)
                                .minimumScaleFactor(0.8)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(width: widgetFamily == .systemSmall ? 40 : 50, alignment: .leading)
                            
                            Spacer()
                            
                            // Price
                            Text(String(format: widgetFamily == .systemSmall ? "%.1f" : "%.2f", item.price))
                                .font(.system(size: widgetFamily == .systemSmall ? 12 : 13, weight: .medium))
                                .foregroundColor(.primary)
                                .minimumScaleFactor(0.8)
                                .lineLimit(1)
                                .frame(minWidth: widgetFamily == .systemSmall ? 40 : 50, alignment: .trailing)
                            
                            // Change percent with arrow
                            HStack(spacing: 1) {
                                Image(systemName: item.changePercent >= 0 ? "arrow.up.right" : "arrow.down.right")
                                    .font(.system(size: widgetFamily == .systemSmall ? 6 : 7))
                                    .foregroundColor(item.changePercent >= 0 ? .green : .red)
                                
                                Text(String(format: "%.1f%%", item.changePercent * 100))
                                    .font(.system(size: widgetFamily == .systemSmall ? 10 : 11, weight: .medium))
                                    .foregroundColor(item.changePercent >= 0 ? .green : .red)
                                    .minimumScaleFactor(0.9)
                                    .lineLimit(1)
                                    .frame(minWidth: widgetFamily == .systemSmall ? 30 : 35, alignment: .trailing)
                            }
                        }
                        .padding(.vertical, widgetFamily == .systemSmall ? 3 : 4)
                        .padding(.horizontal, widgetFamily == .systemSmall ? 4 : 6)
                        .background(
                            RoundedRectangle(cornerRadius: widgetFamily == .systemSmall ? 4 : 6)
                                .fill(Color(UIColor.systemBackground).opacity(0.8))
                                .shadow(color: Color.black.opacity(0.03), radius: 1, x: 0, y: 0.5)
                        )
                    }
                }
            }
        }
        .padding(.horizontal, widgetFamily == .systemSmall ? 8 : 10)
        .padding(.vertical, widgetFamily == .systemSmall ? 10 : 12)
        .widgetURL(getWidgetURL(entry: entry))
    }
    
    private func getWidgetURL(entry: WatchlistEntry) -> URL? {
        if let groupWatchlistId = entry.groupWatchlistId, let groupId = entry.groupId {
            return URL(string: "realizealpha://group-watchlist?groupId=\(groupId)&watchlistId=\(groupWatchlistId)")
        } else {
            return URL(string: "realizealpha://watchlist")
        }
    }
}

struct WatchlistWidget: Widget {
    let kind: String = "WatchlistWidget"
    
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WatchlistProvider()) { entry in
            if #available(iOS 17.0, *) {
                WatchlistWidgetEntryView(entry: entry)
                    .containerBackground(for: .widget) {
                        Color(UIColor.secondarySystemBackground).opacity(0.3)
                    }
            } else {
                WatchlistWidgetEntryView(entry: entry)
                    .background(Color(UIColor.secondarySystemBackground).opacity(0.3))
            }
        }
        .configurationDisplayName("Watchlist")
        .description("Monitor your favorite stocks and their price movements.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}


// @main removed, using PortfolioWidgetBundle.swift instead

#Preview(as: .systemSmall) {
    PortfolioWidget()
} timeline: {
    SimpleEntry(date: .now, equity: 12543.67, change: 234.56, changePercent: 0.019, balancesHidden: false)
}

#Preview(as: .systemSmall) {
    WatchlistWidget()
} timeline: {
    WatchlistEntry(date: .now, items: [
        WatchlistItem(symbol: "AAPL", price: 182.52, changePercent: 0.023),
        WatchlistItem(symbol: "TSLA", price: 248.42, changePercent: -0.015),
        WatchlistItem(symbol: "NVDA", price: 875.28, changePercent: 0.045)
    ], groupWatchlistName: nil, groupWatchlistId: nil, groupId: nil)
}

#Preview(as: .systemMedium) {
    WatchlistWidget()
} timeline: {
    WatchlistEntry(date: .now, items: [
        WatchlistItem(symbol: "AAPL", price: 182.52, changePercent: 0.023),
        WatchlistItem(symbol: "TSLA", price: 248.42, changePercent: -0.015),
        WatchlistItem(symbol: "NVDA", price: 875.28, changePercent: 0.045),
        WatchlistItem(symbol: "MSFT", price: 334.12, changePercent: -0.008)
    ], groupWatchlistName: nil, groupWatchlistId: nil, groupId: nil)
}

struct TradeSignalItem: Decodable, Hashable {
    let symbol: String
    let signalType: String // "BUY", "SELL", "HOLD"
    let strength: Int // 0-100
    let timestamp: Date
    
    init(symbol: String, signalType: String, strength: Int, timestamp: Date = Date()) {
        self.symbol = symbol
        self.signalType = signalType
        self.strength = strength
        self.timestamp = timestamp
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try container.decode(String.self, forKey: .symbol)
        signalType = try container.decode(String.self, forKey: .signalType)
        strength = try container.decode(Int.self, forKey: .strength)
        timestamp = (try? container.decodeIfPresent(Date.self, forKey: .timestamp)) ?? Date()
    }
    
    private enum CodingKeys: String, CodingKey {
        case symbol, signalType, strength, timestamp
    }
}

struct TradeSignalsEntry: TimelineEntry {
    let date: Date
    let items: [TradeSignalItem]
}

struct TradeSignalsProvider: TimelineProvider {
    
    func placeholder(in context: Context) -> TradeSignalsEntry {
        TradeSignalsEntry(date: Date(), items: [
            TradeSignalItem(symbol: "AAPL", signalType: "BUY", strength: 85, timestamp: Date()),
            TradeSignalItem(symbol: "TSLA", signalType: "SELL", strength: 72, timestamp: Date().addingTimeInterval(-300))
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (TradeSignalsEntry) -> ()) {
        let entry = TradeSignalsEntry(date: Date(), items: [
            TradeSignalItem(symbol: "AAPL", signalType: "BUY", strength: 85, timestamp: Date()),
            TradeSignalItem(symbol: "TSLA", signalType: "SELL", strength: 72, timestamp: Date().addingTimeInterval(-300)),
            TradeSignalItem(symbol: "NVDA", signalType: "HOLD", strength: 45, timestamp: Date().addingTimeInterval(-600))
        ])
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TradeSignalsEntry>) -> ()) {
        let userDefaults = UserDefaults(suiteName: "group.com.robinhood_options_mobile")
        var items: [TradeSignalItem] = []
        
        // Check for trade signals data
        if let jsonString = userDefaults?.string(forKey: "trade_signals_data") {
            print("TradeSignalsProvider: Found trade signals data: \(jsonString)")
            if let data = jsonString.data(using: .utf8) {
                do {
                    // First try to decode as array of dictionaries
                    if let jsonArray = try JSONSerialization.jsonObject(with: data, options: []) as? [[String: Any]] {
                        print("TradeSignalsProvider: Successfully parsed JSON array with \(jsonArray.count) items")
                        for dict in jsonArray {
                            if let symbol = dict["symbol"] as? String,
                               let signalType = dict["signalType"] as? String,
                               let strength = dict["strength"] as? Int {
                                let item = TradeSignalItem(symbol: symbol, signalType: signalType, strength: strength)
                                items.append(item)
                            }
                        }
                        print("TradeSignalsProvider: Successfully created \(items.count) TradeSignalItem objects")
                    } else {
                        // Fallback to direct decoding
                        items = try JSONDecoder().decode([TradeSignalItem].self, from: data)
                        print("TradeSignalsProvider: Successfully decoded \(items.count) items using JSONDecoder")
                    }
                } catch {
                    print("TradeSignalsProvider: Error decoding trade signals: \(error)")
                    print("TradeSignalsProvider: JSON string was: \(jsonString)")
                }
            } else {
                print("TradeSignalsProvider: Could not convert JSON string to data")
            }
        } else {
            print("TradeSignalsProvider: No trade signals data found in UserDefaults")
            // Provide some test data if no real data is available
            items = [
                TradeSignalItem(symbol: "AAPL", signalType: "BUY", strength: 85),
                TradeSignalItem(symbol: "TSLA", signalType: "SELL", strength: 72),
                TradeSignalItem(symbol: "NVDA", signalType: "HOLD", strength: 45)
            ]
            print("TradeSignalsProvider: Using test data with \(items.count) items")
        }
        
        let entry = TradeSignalsEntry(date: Date(), items: items)
        // Use a timeline that allows the app to trigger updates
        let timeline = Timeline(entries: [entry], policy: .atEnd)
        completion(timeline)
    }
}

struct TradeSignalsWidgetEntryView: View {
    var entry: TradeSignalsProvider.Entry
    
    @Environment(\.widgetFamily) var widgetFamily
    
    var body: some View {
        VStack(alignment: .leading, spacing: widgetFamily == .systemSmall ? 6 : 8) {
            // Header
            HStack(spacing: 4) {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: widgetFamily == .systemSmall ? 9 : 10))
                    .foregroundColor(.green)
                Text("Trade Signals")
                    .font(.system(size: widgetFamily == .systemSmall ? 12 : 13, weight: .semibold))
                    .foregroundColor(.primary)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            
            if entry.items.isEmpty {
                VStack(spacing: widgetFamily == .systemSmall ? 4 : 6) {
                    Image(systemName: "waveform")
                        .font(.system(size: widgetFamily == .systemSmall ? 18 : 20))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("No recent signals")
                        .font(.system(size: widgetFamily == .systemSmall ? 10 : 11))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: widgetFamily == .systemSmall ? 3 : 4) {
                    ForEach(Array(entry.items.prefix(widgetFamily == .systemSmall ? 3 : 4).enumerated()), id: \.element.symbol) { index, item in
                        HStack(spacing: widgetFamily == .systemSmall ? 4 : 6) {
                            // Symbol
                            Text(item.symbol)
                                .font(.system(size: widgetFamily == .systemSmall ? 12 : 13, weight: .semibold))
                                .foregroundColor(.primary)
                                .minimumScaleFactor(0.8)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(width: widgetFamily == .systemSmall ? 40 : 50, alignment: .leading)
                            
                            Spacer()
                            
                            // Signal type and strength
                            HStack(spacing: 2) {
                                Text(item.signalType)
                                    .font(.system(size: widgetFamily == .systemSmall ? 10 : 11, weight: .medium))
                                    .foregroundColor(signalColor(for: item.signalType))
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                                
                                Text("\(item.strength)%")
                                    .font(.system(size: widgetFamily == .systemSmall ? 9 : 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .minimumScaleFactor(0.8)
                                    .lineLimit(1)
                            }
                            .frame(minWidth: widgetFamily == .systemSmall ? 45 : 55, alignment: .trailing)
                        }
                        .padding(.vertical, widgetFamily == .systemSmall ? 3 : 4)
                        .padding(.horizontal, widgetFamily == .systemSmall ? 4 : 6)
                        .background(
                            RoundedRectangle(cornerRadius: widgetFamily == .systemSmall ? 4 : 6)
                                .fill(Color(UIColor.systemBackground).opacity(0.8))
                                .shadow(color: Color.black.opacity(0.03), radius: 1, x: 0, y: 0.5)
                        )
                    }
                }
            }
        }
        .padding(.horizontal, widgetFamily == .systemSmall ? 8 : 10)
        .padding(.vertical, widgetFamily == .systemSmall ? 10 : 12)
        .widgetURL(URL(string: "realizealpha://signals"))
    }
    
    private func signalColor(for signalType: String) -> Color {
        switch signalType.uppercased() {
        case "BUY":
            return .green
        case "SELL":
            return .red
        case "HOLD":
            return .orange
        default:
            return .secondary
        }
    }
}

struct TradeSignalsWidget: Widget {
    let kind: String = "TradeSignalsWidget"
    
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TradeSignalsProvider()) { entry in
            if #available(iOS 17.0, *) {
                TradeSignalsWidgetEntryView(entry: entry)
                    .containerBackground(for: .widget) {
                        Color(UIColor.secondarySystemBackground).opacity(0.3)
                    }
            } else {
                TradeSignalsWidgetEntryView(entry: entry)
                    .background(Color(UIColor.secondarySystemBackground).opacity(0.3))
            }
        }
        .configurationDisplayName("Trade Signals")
        .description("Monitor recent trading signals and their strength.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
