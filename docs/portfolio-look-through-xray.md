# Cross-Account ETF Look-Through & Underlying Concentration X-Ray

**Issue:** [#678](https://github.com/CIInc/robinhood-options-mobile/issues/678)

The **ETF Look-Through X-Ray** decomposes your equity, ETF, and delta-adjusted option positions **strictly on-device** to reveal hidden single-name concentration, sector weight, and overlapping ETF holdings across linked accounts.

> **Disclaimer:** Look-through metrics are descriptive estimates based on bundled top-constituent ETF snapshots (`Bundled v2026.11`, as of `Nov 15, 2026`). They do not represent real-time fund holdings or investment advice.

## Screenshots (Demo Mode)

| X-Ray Summary Card (`Risk` section) | Underlyings Breakdown Sheet | Sectors Breakdown Sheet | ETF Overlap & Provenance |
| :---: | :---: | :---: | :---: |
| ![ETF Look-Through X-Ray card](images/portfolio-look-through-xray/01-xray-card.png) | ![Underlyings breakdown sheet](images/portfolio-look-through-xray/02-sheet-underlyings.png) | ![Sectors breakdown sheet](images/portfolio-look-through-xray/04-sheet-sectors.png) | ![ETF overlap and snapshot provenance](images/portfolio-look-through-xray/03-sheet-overlap.png) |

## Key Capabilities

1. **Three-Layer Exposure Aggregation (`PortfolioLookThroughService`)**
   - **Direct Equities:** Uses signed `marketValue` so short stock positions retain negative exposure.
   - **ETF Look-Through Decomposition:** Expands held ETFs against `PortfolioLookThroughService.etfSnapshotManifest` (25 ETFs including `SPY`, `VOO`, `IVV`, `VTI`, `QQQ`, `QQQM`, `JEPQ`, `JEPI`, `VYM`, `XLK`, `SMH`, `SOXX`, `ARKK`, `XLF`, `XLE`, `XLV`, `VUG`, `VTV`, `SCHD`, `DIA`, `IWM`, `BND`, `TLT`, `GLD`, `VXUS`), plus safe remote JSON override parsing (`parseManifestJson`, `mergeManifestOverrides`). Uncovered residual weight flows into an explicit `Other / Unmapped` bucket and distributes across approximate GICS `sectorWeights` for broad index funds; unknown ETFs fall back cleanly to direct exposure with an `Unmapped ETF` label.
   - **Delta-Adjusted Options:** Incorporates option exposure via `delta × quantity × directionSign × multiplier × spot`, backfilling missing underlying spot prices from equity holdings, lazily fetching unheld option spot quotes when opening the sheet (`onFetchMissingSpots`), and reporting skip counts (`missing delta` vs. `missing spot`). Interactive `Options Δ On` / `Ex-Options` and `Look through ETF Δ` chips stay synced between card and detail sheet.
   - **Concentration Highlights & Drill-Down:** Flags non-residual underlyings `>= 15%` with a `High` badge and makes **Underlyings** rows tappable to jump straight into `InstrumentWidget`.

2. **Gross-Basis Short-Safe Percentages**
   - Effective weight percentages divide signed dollar exposure by total **gross (absolute)** portfolio exposure so short positions never flip percentages positive.

3. **Pairwise ETF Overlap & Freshness Badges**
   - Computes shared constituent overlap (`∑ min(wA, wB)`) for every pair of held mapped ETFs and lists top shared holdings.
   - Stamps every snapshot with an explicit release date (`asOfDate`), source tag, coverage ratio, and staleness tier:
     - **Fresh:** ≤ 90 days
     - **Aging:** 91–180 days
     - **Stale:** > 180 days

4. **Privacy, Accessibility & Responsive Design**
   - **100% On-Device:** Zero Firestore uploads or network requests.
   - **Fail-Closed Balance Masking:** Respects `AccountStore.showBalances` across dollar figures and `Semantics` labels (defaulting to masked outside an `AccountStore` scope).
   - **320px-Safe Layout & Consolidated Semantics:** Verified overflow-free at `320px` width with screen-reader-friendly summaries.

## Architecture & Files

- **Models:** [`lib/model/portfolio_look_through_models.dart`](../src/robinhood_options_mobile/lib/model/portfolio_look_through_models.dart)
- **Service:** [`lib/services/portfolio_look_through_service.dart`](../src/robinhood_options_mobile/lib/services/portfolio_look_through_service.dart)
- **UI Card & Sheet:** [`lib/widgets/portfolio/portfolio_look_through_card.dart`](../src/robinhood_options_mobile/lib/widgets/portfolio/portfolio_look_through_card.dart)
- **Integration:** Tier 3 of [`RiskSectionPage`](../src/robinhood_options_mobile/lib/widgets/portfolio/risk_section_page.dart)
- **Tests:** [`test/portfolio_look_through_test.dart`](../src/robinhood_options_mobile/test/portfolio_look_through_test.dart)
