# Automated Options Gamma Scalping & Dynamic Delta Rebalancing

The **Gamma Scalp Ledger** (`GammaScalpingService` + `GammaScalpLedgerCard`) provides a deterministic, on-device delta-rebalancing monitor inside **Portfolio → Risk** (`RiskSectionPage`, gated behind `FeatureBundle.advancedTrading || FeatureBundle.advancedResearch`).

## Key Capabilities

- **Zero-network, single-pass engine** (`GammaScalpingService`):
  - Monitors combined net delta ($\Delta_{\text{net}}$) against `deltaRebalanceThreshold` (default `±25 Δ`).
  - Recommends offsetting equity **BUY** / **SELL** share quantities to reset $|\Delta_{\text{net}}|$ inside `targetNeutralBand` (default `±5 Δ`).
  - Tracks cumulative realized **Scalped P&L** vs. **Theta Decay** and net volatility carry (`scalpPnl - abs(thetaDecay)`).
- **Safety Guards**:
  - **Max round trips per day** cap (default `6`).
  - **PDT rolling guard** (`enforcePdtGuard: true` pauses live rebalance at `>= 3` day trades in 5 sessions).
  - **Paper vs. Live circuit-breaker isolation:** Live mode blocks when `isCircuitBreakerLocked` is `true`; Paper mode bypasses live account lockouts.
  - `.isFinite` guards prevent `NaN`/`Infinity` from bypassing clamps or throwing on `.ceil()`.
- **Privacy & Accessibility**:
  - Fail-closed `AccountStore.showBalances` masking (`$••••` for dollar figures while preserving $\Delta$ counts and round-trip ratios).
  - Consolidated `Semantics` (`excludeSemantics: true`), accessible dark/light mode contrast, and `Wrap`-based `320px`-safe layout.

## Screenshot (Demo Mode)

![Gamma Scalp Ledger card in Portfolio Risk section](images/gamma-scalping/gamma-scalp-ledger-dark.png)

*Live delta drift gauge, Scalped P&L vs. Theta Decay, Net Carry, and round-trip counter inside Portfolio → Risk.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/gamma_scalping_service.dart`
- Widget: `src/robinhood_options_mobile/lib/widgets/portfolio/gamma_scalp_ledger_card.dart`
- Wiring: `src/robinhood_options_mobile/lib/widgets/portfolio/risk_section_page.dart`
- Tests: `src/robinhood_options_mobile/test/gamma_scalping_service_test.dart`
