# Portfolio-Wide Historical Macro Shock Replay

The **Historical Macro Shock Replay** feature provides a deterministic, on-device stress replay engine and card inside **Portfolio → Risk** (gated by `FeatureBundle.advancedResearch`). It aggregates **equities**, **options**, and **futures** P&L alongside estimated Reg-T and futures maintenance margin impact across historical macro regimes.

## Key Capabilities

- **Zero-network, $O(N)$ on-device replay** (`MacroShockReplayService`): Single-pass aggregation with no network calls, credential access, or trading mutations.
- **Built-in historical regimes**:
  - **2022 Rate-Hike Shock** (`Jan–Oct 2022`): Broad equity `-20%` (growth/tech beta-tilted `1.35x`), IV `+12` pts, index futures `-22%`, rates `-15%`, energy `+14%`.
  - **Aug 2024 VIX Carry Unwind** (`Aug 1–5, 2024`): Equities `-8.5%`, IV `+25` pts, index futures `-9%`.
  - **2020 Liquidity Shock** (`Feb–Mar 2020`): Equities `-30%`, IV `+40` pts, energy `-35%`, metals `-10%`, futures margin `1.60x`.
  - **2023 Regional Bank Stress** (`Mar 2023`): Equities `-7%`, IV `+8` pts, flight-to-safety gold `+6%` & Treasuries `+5%`.
  - **Stagflation / Oil Spike** (`Illustrative Regime`): Equities `-14%`, IV `+15` pts, energy `+20%`, metals `+8%`.
- **Asset-class replay safeguards**:
  - **Equities:** Preserves signed `marketValue` for short positions and computes return % against absolute gross basis.
  - **Options:** Uses a bounded 2nd-order Greek Taylor expansion (`Δ·ΔS + clamp(½·Γ·ΔS²) + ν·ΔIV`, using strike as spot proxy) with `qty.abs()` to prevent double-negation, clamps multi-leg defined-risk spreads by wing width, clamps long option losses at `100%` of premium paid, and assigns `0.0` maintenance margin to paid-in-full long options. Falls back conservatively to a directional/IV heuristic when Greeks are unavailable.
  - **Futures:** Normalizes CME contract codes (e.g., `/1OZJ27:XCEC` → `1OZ`), handles `notionalValue` and `side` without double-negation, and applies regime-specific maintenance margin stress multipliers.
- **Privacy & Accessibility**:
  - **Fail-closed balance masking:** Honors `AccountStore.showBalances` across KPI tiles, asset pills, worst-hit rows, and consolidated `Semantics` labels (defaults to masked if mounted outside an `AccountStore` scope).
  - **Responsive layout:** Scrollable scenario selector chips and overflow-free layout down to `320px` viewports.
  - **Non-advisory provenance:** Clearly labeled as an illustrative historical regime replay, not a forecast or investment advice.

## Screenshots (Demo Mode)

### 2022 Rate-Hike Shock (Dark Mode)
![Macro Shock Replay showing 2022 Rate-Hike Shock on Demo Mode portfolio](images/macro-shock-replay/2022-rates-dark.png)

*Projected P&L, estimated Reg-T margin impact, per-asset-class breakdown pills, and worst-hit positions across Demo Mode's equity and options holdings.*

### Aug 2024 VIX Carry Unwind (Dark Mode)
![Macro Shock Replay showing Aug 2024 VIX Carry Unwind on Demo Mode portfolio](images/macro-shock-replay/aug-2024-vix-dark.png)

*Interactive scenario switching immediately recomputes projected P&L, margin impact, and bounded spread losses.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/macro_shock_replay_service.dart`
- Widget: `src/robinhood_options_mobile/lib/widgets/portfolio/macro_shock_replay_card.dart`
- Wiring: `src/robinhood_options_mobile/lib/widgets/portfolio/risk_section_page.dart`
- Tests: `src/robinhood_options_mobile/test/macro_shock_replay_test.dart`
