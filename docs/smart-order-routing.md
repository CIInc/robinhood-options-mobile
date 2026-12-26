# Smart Order Routing (SOR) & Cross-Broker Margin Optimizer

**Smart Order Router** (`SmartOrderRouterService` + `SmartOrderRouterCard`) compares connected brokerages deterministically on-device across **margin APR**, **short borrow fees**, **sweep cash yield**, and **buying power**.

## Key Capabilities

- **Zero-network, $O(B \log B)$ scoring** (`SmartOrderRouterService`):
  - Ranks eligible venues by lowest holding-period net cost (financing cost − uninvested sweep cash yield + commission).
  - Supports `buy`, `sell`, and `shortSell` order evaluation.
  - Disqualifies unauthenticated venues, venues without shorting support, and venues with insufficient buying power.
  - **Authoritative `liveAccountPin` precedence:** When `pinnedBrokerId` is set to an eligible broker, it strictly overrides pure cost optimization and displays the override badge.
  - `.isFinite` guards prevent `NaN`/`Infinity` rates or balances from breaking rankings.
- **Privacy & Accessibility** (`SmartOrderRouterCard`):
  - Fail-closed `AccountStore.showBalances` masking (`$••••` for dollar savings and costs).
  - Flush-right `info_outline` (`i`) guide button backed by `MetricPresentation.definitions`.
  - Consolidated `Semantics` and `320px`-safe `Wrap` layout.

## Screenshot (Demo Mode)

![Smart Order Router comparing Robinhood and Schwab margin/yield costs](images/smart-order-routing/smart-order-router-dark.png)

*Cross-broker routing comparison inside Portfolio → Risk showing net holding-period cost, estimated annual savings, flush-right `info_outline` guide button, and `liveAccountPin` disclosure.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/smart_order_router_service.dart`
- Widget: `src/robinhood_options_mobile/lib/widgets/portfolio/smart_order_router_card.dart`
- Tests: `src/robinhood_options_mobile/test/smart_order_router_test.dart`
