# Mobile UX & Platform-Specific Improvements

RealizeAlpha adapts its navigation, tactile feedback, and OS-level shortcuts for phones, tablets, landscape viewports, and iOS Quick Actions / Siri Shortcuts (`#117`).

## Adaptive Tablet & Landscape Navigation

`AdaptiveNavigationShell` ([`adaptive_navigation_scaffold.dart`](../src/robinhood_options_mobile/lib/widgets/shared/adaptive_navigation_scaffold.dart)) switches automatically based on viewport width (`AdaptiveLayoutPolicy`):

| Viewport Width | Layout | Details |
| :--- | :--- | :--- |
| `< 720 px` | Floating `NavigationBar` | Concentric `62 px` Liquid Glass capsule bar on iOS/macOS; opaque Material 3 fallback on Android and `MediaQuery.highContrast`. |
| `720–1023 px` | Compact `NavigationRail` | Side rail inside a `LiquidGlassSurface` container with labels beneath each icon. Preserves vertical space on landscape phones and iPad Split View. |
| `>= 1024 px` | Extended `NavigationRail` | Side rail with inline horizontal labels for iPad full-screen and desktop windows. |

A `GlobalKey` on the body `KeyedSubtree` reparents the active `PageView` across portrait ↔ landscape rotations so the selected tab and scroll position are preserved.

### Demo Mode Screenshot (Portrait)

![Portfolio tab with floating Liquid Glass navigation bar in Demo Mode](images/mobile-ux/portrait-glass-bar.png)

## Centralized Haptics (`AppHaptics`)

`AppHaptics` ([`app_haptics.dart`](../src/robinhood_options_mobile/lib/services/app_haptics.dart)) provides a platform-safe wrapper around `HapticFeedback`:
- `AppHaptics.selection()` — triggered on tab and rail switches when the active destination changes.
- `AppHaptics.lightImpact()` — triggered on floating action button (`Ask Market Assistant`) activation.
- `AppHaptics.mediumImpact()` — available for high-signal confirmations.
- Automatically no-ops on web and when `AppHaptics.enabled` is `false`.

## iOS Home Screen Quick Actions (Long-Press Shortcuts)

`UIApplicationShortcutItems` in [`Info.plist`](../src/robinhood_options_mobile/ios/Runner/Info.plist) expose 4 instant shortcuts when long-pressing the app icon:

| Shortcut | Deep Link | Target |
| :--- | :--- | :--- |
| **Portfolio** | `realizealpha://portfolio` | Portfolio tab (index `0`) |
| **Trade Signals** | `realizealpha://signals` | Trade Signals page |
| **Search** | `realizealpha://search` | Search tab (index `2`) |
| **Pending Approvals** | `realizealpha://approvals` | `AutomatedTradingApprovalsWidget` |

`AppDelegate.application(_:performActionFor:completionHandler:)` routes each shortcut item to its `realizealpha://` URL handled by `NavigationStatefulWidget._handleDeepLink`.

## Siri & App Shortcuts (`AppShortcutsProvider`)

Read-only Siri and Spotlight shortcuts are already registered in [`PortfolioWidgetIntents.swift`](../src/robinhood_options_mobile/ios/PortfolioWidget/PortfolioWidgetIntents.swift):
- **Portfolio Change** (`PortfolioDailyChangeIntent`) — *"Check my portfolio change in RealizeAlpha"* (respects `AccountStore.showBalances` masking).
- **Pending Approvals** (`CheckPendingApprovalsIntent`) — *"Check pending approvals in RealizeAlpha"*.

## Testing

- Unit and widget tests: [`test/mobile_ux_adaptive_test.dart`](../src/robinhood_options_mobile/test/mobile_ux_adaptive_test.dart)
  - Breakpoint policy checks (`719`, `720`, `844`, `1024`).
  - Compact `NavigationBar`, landscape `NavigationRail`, and extended `NavigationRail` rendering + tab switching.
  - Out-of-range `selectedIndex` clamping.
  - `AppHaptics.enabled` suppression check.
