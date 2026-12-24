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

// MARK: - Read-Only Siri, Shortcuts & Spotlight App Intents (#3)

@available(iOS 17.0, *)
struct PortfolioDailyChangeIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Portfolio Daily Change"
    static var description = IntentDescription("Read-only check of your daily portfolio change. Respects balance masking.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let defaults = UserDefaults(suiteName: kAppGroupId)
        let balancesHidden = defaults?.bool(forKey: "portfolio_balances_hidden") ?? false
        let changePercent = (defaults?.double(forKey: "portfolio_change_percent") ?? 0.0) * 100.0
        let marketStatus = defaults?.string(forKey: "market_status_label") ?? "Closed"
        let direction = changePercent >= 0 ? "up" : "down"
        let absPct = String(format: "%.2f", abs(changePercent))

        if balancesHidden {
            return .result(dialog: "Your portfolio is \(direction) \(absPct) percent today. Market is \(marketStatus).")
        }
        let change = defaults?.double(forKey: "portfolio_change") ?? 0.0
        let absDollars = String(format: "%.2f", abs(change))
        return .result(dialog: "Your portfolio is \(direction) $\(absDollars) (\(absPct) percent) today. Market is \(marketStatus).")
    }
}

@available(iOS 17.0, *)
struct CheckPendingApprovalsIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Pending Auto-Trade Approvals"
    static var description = IntentDescription("Read-only check of pending Auto-Trade approval proposals.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let defaults = UserDefaults(suiteName: kAppGroupId)
        let count = max(0, defaults?.integer(forKey: "pending_approvals_count") ?? 0)
        if count == 0 {
            return .result(dialog: "You have no pending auto-trade approvals.")
        } else if count == 1 {
            return .result(dialog: "You have 1 pending auto-trade approval waiting for review.")
        }
        return .result(dialog: "You have \(count) pending auto-trade approvals waiting for review.")
    }
}

@available(iOS 17.0, *)
struct RealizeAlphaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PortfolioDailyChangeIntent(),
            phrases: [
                "Check my portfolio change in \(.applicationName)",
                "How is my portfolio doing in \(.applicationName)"
            ],
            shortTitle: "Portfolio Change",
            systemImageName: "chart.line.uptrend.xyaxis"
        )
        AppShortcut(
            intent: CheckPendingApprovalsIntent(),
            phrases: [
                "Check pending approvals in \(.applicationName)",
                "Do I have trade approvals in \(.applicationName)"
            ],
            shortTitle: "Pending Approvals",
            systemImageName: "checkmark.shield"
        )
    }
}
