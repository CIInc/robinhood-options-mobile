//
//  PortfolioWidgetIntents.swift
//  PortfolioWidget
//
//  RealizeAlpha - iOS 17+ Interactive AppIntents & Per-Widget Configuration (#577)
//  Note: Zero credentials or account numbers are stored in intent parameters
//  or App Group defaults.
//

import AppIntents
import WidgetKit
import Foundation

private let kAppGroupId = "group.com.robinhood_options_mobile"

// MARK: - Interactive Widget Intents (iOS 17+)

@available(iOS 17.0, *)
struct ToggleBalanceMaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Balance Mask"
    static var description = IntentDescription("Show or hide portfolio dollar values on the widget.")

    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults(suiteName: kAppGroupId)
        let currentlyHidden = defaults?.bool(forKey: "portfolio_balances_hidden") ?? false
        let nextHidden = !currentlyHidden

        defaults?.set(nextHidden, forKey: "portfolio_balances_hidden")
        defaults?.set(nextHidden ? "percent_only" : "full", forKey: "portfolio_display_mode")
        if nextHidden {
            defaults?.set(0.0, forKey: "portfolio_equity")
            defaults?.set(0.0, forKey: "portfolio_change")
            defaults?.set("$••••••", forKey: "portfolio_equity_display")
            defaults?.set("$••••••", forKey: "portfolio_change_display")
        }

        WidgetCenter.shared.reloadTimelines(ofKind: "PortfolioWidget")
        return .result()
    }
}

@available(iOS 17.0, *)
struct SnoozeTrailingStopIntent: AppIntent {
    static var title: LocalizedStringResource = "Snooze Trailing Stop Alert"
    static var description = IntentDescription("Snooze trailing stop alerts for 15 minutes.")

    @Parameter(title: "Minutes", default: 15)
    var minutes: Int

    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults(suiteName: kAppGroupId)
        let clamped = max(1, min(minutes, 120))
        let untilMs = Date().addingTimeInterval(Double(clamped) * 60.0).timeIntervalSince1970 * 1000.0
        defaults?.set(untilMs, forKey: "trailing_stop_snooze_until_ms")
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

@available(iOS 17.0, *)
struct CycleWatchlistSymbolIntent: AppIntent {
    static var title: LocalizedStringResource = "Cycle Watchlist Symbols"
    static var description = IntentDescription("Rotate the visible symbols in the Watchlist widget.")

    func perform() async throws -> some IntentResult {
        let defaults = UserDefaults(suiteName: kAppGroupId)
        let currentOffset = defaults?.integer(forKey: "watchlist_display_offset") ?? 0
        defaults?.set(currentOffset + 1, forKey: "watchlist_display_offset")
        WidgetCenter.shared.reloadTimelines(ofKind: "WatchlistWidget")
        return .result()
    }
}

// MARK: - Per-Widget Configuration Enums & Intent (iOS 17+)

@available(iOS 17.0, *)
enum WidgetPrivacyModeEnum: String, AppEnum {
    case auto
    case full
    case percentOnly

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Privacy Mode"
    static var caseDisplayRepresentations: [WidgetPrivacyModeEnum: DisplayRepresentation] = [
        .auto: "Follow App Setting",
        .full: "Show Dollars",
        .percentOnly: "Percent Only (Masked)"
    ]
}

@available(iOS 17.0, *)
enum WidgetAccountScopeEnum: String, AppEnum {
    case active
    case paper

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Account"
    static var caseDisplayRepresentations: [WidgetAccountScopeEnum: DisplayRepresentation] = [
        .active: "Active Account",
        .paper: "Paper Trading"
    ]
}

@available(iOS 17.0, *)
struct PortfolioWidgetConfigurationIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Configure Portfolio Widget"
    static var description = IntentDescription("Choose privacy display mode and account scope for this widget.")

    @Parameter(title: "Privacy Mode", default: .auto)
    var privacyMode: WidgetPrivacyModeEnum

    @Parameter(title: "Account", default: .active)
    var accountScope: WidgetAccountScopeEnum

    @Parameter(title: "Watchlist ID")
    var watchlistId: String?
}
