# Widget, Accessibility & Golden Testing

RealizeAlpha maintains a large automated Flutter test suite (`290+` test files under `src/robinhood_options_mobile/test/`) executed on every pull request and continuous delivery run.

## Test Layers

| Layer | Representative Suites | CI Coverage |
| :--- | :--- | :--- |
| **Screen & Widget Interaction** | `test/mobile_ux_adaptive_test.dart`, `test/github_feedback_test.dart`, `test/catalyst_calendar_test.dart`, `test/thesis_outcome_tracker_test.dart`, `test/instrument_positions_widget_test.dart` | Every PR (`software-factory-verify.yml`) & 2-shard CD (`cd.yml`) |
| **Accessibility (`meetsGuideline`)** | `test/accessibility_guidelines_test.dart`, `test/metric_presentation_semantics_test.dart`, `test/retirement_projection_test.dart`, `test/slide_to_confirm_widget_test.dart` | Every PR & CD |
| **Golden Visual Baselines** | `test/golden_conviction_test.dart`, `test/golden_liquid_glass_test.dart` (`test/goldens/`) | Local macOS baseline checks (skipped on Linux CI to avoid font-rasterizer flakes) |
| **Live Simulator Integration** | `integration_test/smoke_test.dart` | `.github/workflows/integration_test.yml` |

## Commands

```bash
# Run targeted widget & accessibility tests
cd src/robinhood_options_mobile
flutter test test/accessibility_guidelines_test.dart

# Update macOS golden baselines after intentional UI changes
flutter test --update-goldens test/golden_liquid_glass_test.dart
```
