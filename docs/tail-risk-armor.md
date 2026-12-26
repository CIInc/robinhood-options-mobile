# Portfolio Delta-Neutral Hedging & Tail-Risk Armor

**Tail-Risk Armor** (`PortfolioTailRiskHedgerService` + `TailRiskArmorStatusCard`) provides deterministic, on-device portfolio hedging proposals inside **Portfolio → Risk** (gated behind `FeatureBundle.advancedTrading || FeatureBundle.advancedResearch`).

## Key Capabilities

- **Zero-network, $O(1)$ hedging engine** (`PortfolioTailRiskHedgerService`):
  - Sizes defined-risk **SPY put debit spreads** when Level 3 spread approval (`hasOptionsSpreadApproval: true`) is enabled.
  - Falls back cleanly to liquid **inverse ETF shares (`SH`)** when spread approval is unavailable.
  - Caps aggregate hedge spend strictly by `maxHedgingBudgetPercent` (`0.5%–5.0%`, default `1.5%`).
  - Triggers **Unwind Ready** when the market normalizes (`Bull Low-Vol` + non-negative dealer GEX).
  - Enforces a **hysteresis cooldown** (`hysteresisCooldownMinutes`, default `60m`) to avoid whipsaw drag near regime boundaries.
- **RiskGuard enforcement (`validateHedgeOrder`)**:
  - Strictly blocks **naked short options** (`isNakedShort: true`).
  - Blocks any hedge proposal exceeding `maxBudgetDollars` or with invalid/non-finite inputs.
- **Privacy & Accessibility** (`TailRiskArmorStatusCard`):
  - Fail-closed `AccountStore.showBalances` masking (`$••••` for budget caps and estimated costs while keeping `%` and $\Delta_{\text{SPY}}$ counts visible).
  - Responsive `Wrap` layout safe down to `320px` viewports and bright dark/light mode contrast.

## Screenshot (Demo Mode)

![Tail-Risk Armor status card in Portfolio Risk section](images/tail-risk-armor/tail-risk-armor-dark.png)

*Defined-risk advisory card below `PortfolioGreeksCard` displaying protection state, clamped budget cap (`1.5%`), target delta coverage (`50%`), and RiskGuard disclosure.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/portfolio_tail_risk_hedger_service.dart`
- Widget: `src/robinhood_options_mobile/lib/widgets/portfolio/tail_risk_armor_status_card.dart`
- Wiring: `src/robinhood_options_mobile/lib/widgets/portfolio/risk_section_page.dart`
- Tests: `src/robinhood_options_mobile/test/portfolio_tail_risk_hedger_test.dart`
