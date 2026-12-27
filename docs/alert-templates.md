# 1-Tap Multi-Condition Alert Preset Templates

Curated, editable multi-condition monitoring rule templates that pre-populate `CustomAlertService` forms in a single tap instead of starting from a blank form.

**Tracking issue:** [#688](https://github.com/CIInc/robinhood-options-mobile/issues/688)

---

## Included Templates

| Template | Category | Logic & Rules | Data Source |
| :--- | :--- | :--- | :--- |
| **Oversold Support Bounce** | Technical | `ALL`: RSI(14) `< 30` AND Price below `2.0×` ATR lower band | `OHLCV + RSI` |
| **Pre-Earnings IV Surge** | Volatility | `ALL`: Days until earnings `≤ 7` AND IV `> 50%` | `Earnings + Options IV` |
| **Short-Option Tested / Pin Proximity** | Options | `ANY`: Gamma squeeze prob `> 65%` OR spot above dealer call wall | `GEX + Options Flow` |
| **Ex-Dividend Assignment Check** | Catalysts | `ALL`: Days until ex-dividend `≤ 2` AND unusual options volume `≥ 2.0×` | `Dividends + Options Flow` |
| **Unusual Put/Call Skew** | Options | `ALL`: IV surface skew `> 10%` AND unusual options volume `≥ 2.5×` | `IV Surface + Volume` |

All templates are strictly descriptive monitoring rules (never buy/sell recommendations), respect existing quiet-hours, deduplication, and notification rate limits, and keep sensitive holdings and dollar balances out of lock-screen notification payloads.

---

## Visual Preview (Demo Mode)

![Alert Preset Templates Picker Sheet](images/alert-templates/alert-template-picker.png)

*Category-filtered `AlertTemplatePickerSheet` opened from `Add Alert`, displaying plain-English trigger explanations, rule-count/logic pills, and data-source badges.*

![Hydrated Add Alert Editor Form](images/alert-templates/alert-editor-hydrated.png)

*Selecting **Oversold Support Bounce** hydrates `Add Alert` with `ALL` trigger logic and two fully editable rule cards (`RSI(14) BELOW 30` and `DYNAMIC_THRESHOLD`).*

---

## Implementation

- **Model & Catalog:** `src/robinhood_options_mobile/lib/model/alert_template.dart` (`AlertTemplate`, `AlertTemplateCategory`, `AlertTemplateCatalog`)
- **Picker Bottom Sheet:** `src/robinhood_options_mobile/lib/widgets/shared/alert_template_picker_sheet.dart` (`AlertTemplatePickerSheet`, `showAlertTemplatePickerSheet`)
- **Integration:** `src/robinhood_options_mobile/lib/widgets/custom_alerts_widget.dart` (AppBar `Alert Preset Templates` button, empty-state `Browse Preset Templates` button, and `AlertEditorPage` `Use Preset Template` action)
- **Tests:** `src/robinhood_options_mobile/test/alert_template_test.dart`, `test/custom_alert_model_test.dart`, `test/instrument_alerts_widget_test.dart`
