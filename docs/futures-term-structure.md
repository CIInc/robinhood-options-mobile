# Futures Contract Roll Assistant & Term Structure

The **Futures Roll Assistant** (`FuturesTermStructureService` + `FuturesTermStructureCard`) analyzes front-to-back futures contract curves for contango vs. backwardation, annualized roll yield, expiration / First Notice countdown urgency, and guided calendar roll instructions.

## Key Capabilities

- **Zero-network, $O(N \log N)$ curve analysis** (`FuturesTermStructureService`):
  - Identifies **Contango** (back > front, negative long roll yield), **Backwardation** (back < front, positive long roll yield), and **Flat** regimes.
  - Computes **expiration** and **First Notice Date (FND)** countdown urgency (`Roll Urgent` `<= 7d`, `Roll Soon` `<= 21d`, `On Track`).
  - Generates direction-aware **guided calendar roll plans** (`Sell front / Buy back` for long, `Buy front / Sell back` for short).
  - Handles `< 2` contracts and non-finite (`NaN`/`Infinity`) prices safely.
- **Privacy & Accessibility** (`FuturesTermStructureCard`):
  - Compact front-to-back term-structure bar strip.
  - Flush-right `info_outline` (`i`) guide button backed by `MetricPresentation.definitions['Futures Roll Assistant']`.
  - Fail-closed `AccountStore.showBalances` masking, consolidated `Semantics`, and `320px`-safe `Wrap` layout.

## Screenshot (Demo Mode)

![Futures Roll Assistant showing 1OZ contango term structure](images/futures-term-structure/futures-term-structure-dark.png)

*Front-to-back term-structure curve, contango roll yield (`-8.6%`), First Notice countdown (`33d`), guided roll action, and flush-right `info_outline` guide button.*

## Implementation & Tests

- Service: `src/robinhood_options_mobile/lib/services/futures_term_structure_service.dart`
- Widget: `src/robinhood_options_mobile/lib/widgets/portfolio/futures_term_structure_card.dart`
- Tests: `src/robinhood_options_mobile/test/futures_term_structure_test.dart`
