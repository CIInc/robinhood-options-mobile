import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';

/// Structured, 320px-safe configuration panel for **Options Auto-Trading**.
///
/// Organizes all option automation controls into four clear groups:
/// A. Allowed Strategies (Directional, Covered Calls, CSPs, Pre-Earnings IV)
/// B. Entry & Liquidity Filters (Delta, DTE, IV Rank, Spread, Min Yield)
/// C. Risk Caps & Collateral (Max Premium Risk, non-overridable naked-short block)
/// D. Exit & Defense Rules (TP/SL/DTE/Pin presets, Defensive Roll Triggers)
class SingleLegOptionsSettingsCard extends StatelessWidget {
  final AgenticTradingConfig config;
  final bool showBalances;
  final ValueChanged<AgenticTradingConfig> onChanged;
  final VoidCallback? onCoveredCallHelp;
  final VoidCallback? onCashSecuredPutHelp;
  final VoidCallback? onPreEarningsHelp;
  final VoidCallback? onYieldRollHelp;

  const SingleLegOptionsSettingsCard({
    super.key,
    required this.config,
    this.showBalances = true,
    required this.onChanged,
    this.onCoveredCallHelp,
    this.onCashSecuredPutHelp,
    this.onPreEarningsHelp,
    this.onYieldRollHelp,
  });

  static final NumberFormat _currency = NumberFormat.simpleCurrency(
    decimalDigits: 0,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final capLabel =
        showBalances ? _currency.format(config.optionsMaxPremiumRisk) : '••••';
    final hasYieldEnabled = config.coveredCallHarvestingEnabled ||
        config.cashSecuredPutHarvestingEnabled;

    final isEnabled = config.singleLegOptionsAutoEnabled;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: isEnabled
          ? scheme.primaryContainer.withValues(alpha: 0.16)
          : scheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isEnabled
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.outline.withValues(alpha: 0.15),
          width: isEnabled ? 1.2 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Single-Leg Options Auto-Execution',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Semantics(
                  label: config.singleLegOptionsAutoEnabled
                      ? 'Disable options auto-trading'
                      : 'Enable options auto-trading',
                  child: Switch(
                    value: config.singleLegOptionsAutoEnabled,
                    onChanged: (value) => onChanged(
                      config.copyWith(singleLegOptionsAutoEnabled: value),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                const _GuardChip(
                  icon: Icons.block,
                  label: 'No naked shorts',
                ),
                _GuardChip(
                  icon: Icons.tune,
                  label: 'Δ ${config.optionsTargetDeltaMin.toStringAsFixed(2)}'
                      '–${config.optionsTargetDeltaMax.toStringAsFixed(2)} · '
                      '${config.optionsMinDte}–${config.optionsMaxDte}d',
                ),
              ],
            ),
            if (config.singleLegOptionsAutoEnabled) ...[
              const SizedBox(height: 14),
              const _GroupHeader(title: 'A. Allowed Strategies'),
              _StrategySwitchTile(
                title: 'Directional Long Calls & Puts',
                subtitle: 'BUY_TO_OPEN aligned with signal direction',
                value: config.directionalOptionsEnabled,
                onChanged: (v) => onChanged(
                  config.copyWith(directionalOptionsEnabled: v),
                ),
              ),
              _StrategySwitchTile(
                title: 'Covered Calls (CC)',
                subtitle: 'SELL_TO_OPEN requiring ≥100 shares per contract',
                value: config.coveredCallHarvestingEnabled,
                onHelp: onCoveredCallHelp,
                onChanged: (v) => onChanged(
                  config.copyWith(coveredCallHarvestingEnabled: v),
                ),
              ),
              _StrategySwitchTile(
                title: 'Cash-Secured Puts (CSP)',
                subtitle: 'SELL_TO_OPEN requiring 100% cash collateral',
                value: config.cashSecuredPutHarvestingEnabled,
                onHelp: onCashSecuredPutHelp,
                onChanged: (v) => onChanged(
                  config.copyWith(cashSecuredPutHarvestingEnabled: v),
                ),
              ),
              _StrategySwitchTile(
                title: 'Pre-Earnings IV Harvester',
                subtitle:
                    'Enter ${config.preEarningsIvEntryMinDays}–${config.preEarningsIvEntryMaxDays}d pre-earnings, exit ${config.preEarningsIvExitHoursBefore}h prior',
                value: config.preEarningsIvHarvesterEnabled,
                onHelp: onPreEarningsHelp,
                onChanged: (v) => onChanged(
                  config.copyWith(preEarningsIvHarvesterEnabled: v),
                ),
              ),
              const SizedBox(height: 12),
              const _GroupHeader(title: 'B. Entry & Liquidity Filters'),
              const SizedBox(height: 4),
              Text(
                'Target Delta (${config.optionsTargetDeltaMin.toStringAsFixed(2)}–${config.optionsTargetDeltaMax.toStringAsFixed(2)})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in const [
                    (min: 0.20, max: 0.35, label: '0.20–0.35 OTM'),
                    (min: 0.35, max: 0.65, label: '0.35–0.65 ATM'),
                    (min: 0.65, max: 0.80, label: '0.65–0.80 ITM'),
                  ])
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: (config.optionsTargetDeltaMin - preset.min)
                                  .abs() <
                              0.01 &&
                          (config.optionsTargetDeltaMax - preset.max).abs() <
                              0.01,
                      onSelected: (_) => onChanged(
                        config.copyWith(
                          optionsTargetDeltaMin: preset.min,
                          optionsTargetDeltaMax: preset.max,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Target Expiration (${config.optionsMinDte}–${config.optionsMaxDte} DTE)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final preset in const [
                    (min: 7, max: 21, label: '7–21d'),
                    (min: 14, max: 45, label: '14–45d'),
                    (min: 30, max: 60, label: '30–60d'),
                  ])
                    ChoiceChip(
                      label: Text(preset.label),
                      selected: config.optionsMinDte == preset.min &&
                          config.optionsMaxDte == preset.max,
                      onSelected: (_) => onChanged(
                        config.copyWith(
                          optionsMinDte: preset.min,
                          optionsMaxDte: preset.max,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Max Bid/Ask Spread (${config.optionsMaxSpreadPercent.toStringAsFixed(0)}%) '
                '· IV Rank ≤ ${config.optionsMaxIvRank.toStringAsFixed(0)}%',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final spread in [5.0, 10.0, 15.0])
                    ChoiceChip(
                      label: Text('≤${spread.toStringAsFixed(0)}% spread'),
                      selected:
                          (config.optionsMaxSpreadPercent - spread).abs() < 0.5,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsMaxSpreadPercent: spread),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Max IV Rank (≤${config.optionsMaxIvRank.toStringAsFixed(0)}%)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ivCap in [50.0, 70.0, 85.0])
                    ChoiceChip(
                      label: Text('≤${ivCap.toStringAsFixed(0)}% IVR'),
                      selected: (config.optionsMaxIvRank - ivCap).abs() < 0.5,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsMaxIvRank: ivCap),
                      ),
                    ),
                ],
              ),
              if (hasYieldEnabled) ...[
                const SizedBox(height: 8),
                Text(
                  'Yield Delta (${config.yieldTargetDeltaMin.toStringAsFixed(2)}–${config.yieldTargetDeltaMax.toStringAsFixed(2)}) · DTE (${config.yieldMinDte}–${config.yieldMaxDte}d)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      (min: 0.15, max: 0.25, label: '0.15–0.25'),
                      (min: 0.20, max: 0.30, label: '0.20–0.30'),
                      (min: 0.25, max: 0.35, label: '0.25–0.35'),
                    ])
                      ChoiceChip(
                        label: Text(preset.label),
                        selected: (config.yieldTargetDeltaMin - preset.min)
                                    .abs() <
                                0.01 &&
                            (config.yieldTargetDeltaMax - preset.max).abs() <
                                0.01,
                        onSelected: (_) => onChanged(
                          config.copyWith(
                            yieldTargetDeltaMin: preset.min,
                            yieldTargetDeltaMax: preset.max,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      (min: 14, max: 30, label: '14–30d'),
                      (min: 21, max: 45, label: '21–45d'),
                      (min: 30, max: 60, label: '30–60d'),
                    ])
                      ChoiceChip(
                        label: Text(preset.label),
                        selected: config.yieldMinDte == preset.min &&
                            config.yieldMaxDte == preset.max,
                        onSelected: (_) => onChanged(
                          config.copyWith(
                            yieldMinDte: preset.min,
                            yieldMaxDte: preset.max,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Min Annualized Yield (${config.yieldMinAnnualizedPercent.toStringAsFixed(0)}%)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final targetYield in [8.0, 12.0, 18.0, 24.0])
                      ChoiceChip(
                        label:
                            Text('Min ${targetYield.toStringAsFixed(0)}% Ann.'),
                        selected:
                            (config.yieldMinAnnualizedPercent - targetYield)
                                    .abs() <
                                0.5,
                        onSelected: (_) => onChanged(
                          config.copyWith(
                            yieldMinAnnualizedPercent: targetYield,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const _GroupHeader(title: 'C. Risk Caps & Collateral'),
              const SizedBox(height: 4),
              Text(
                'Max Premium Risk ($capLabel)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final cap in [500.0, 1000.0, 2500.0, 5000.0])
                    Semantics(
                      label: showBalances
                          ? 'Set max premium risk to ${_currency.format(cap)}'
                          : 'Set max premium risk preset',
                      child: ChoiceChip(
                        label: Text(
                          showBalances ? _currency.format(cap) : '••••',
                        ),
                        selected:
                            (config.optionsMaxPremiumRisk - cap).abs() < 1.0,
                        onSelected: (_) => onChanged(
                          config.copyWith(optionsMaxPremiumRisk: cap),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const _GroupHeader(title: 'D. Exit & Defense Rules'),
              const SizedBox(height: 4),
              Text(
                'TP +${config.optionsTakeProfitPercent.toStringAsFixed(0)}% · '
                'SL -${config.optionsStopLossPercent.toStringAsFixed(0)}% · '
                'Min DTE ${config.optionsMinExitDte}d · '
                'Pin ±${config.optionsPinProximityPercent.toStringAsFixed(1)}%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final tp in [25.0, 50.0, 75.0, 100.0])
                    ChoiceChip(
                      label: Text('TP +${tp.toStringAsFixed(0)}%'),
                      selected:
                          (config.optionsTakeProfitPercent - tp).abs() < 0.5,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsTakeProfitPercent: tp),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final sl in [25.0, 35.0, 50.0])
                    ChoiceChip(
                      label: Text('SL -${sl.toStringAsFixed(0)}%'),
                      selected:
                          (config.optionsStopLossPercent - sl).abs() < 0.5,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsStopLossPercent: sl),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final dte in [1, 3, 7])
                    ChoiceChip(
                      label: Text('Exit ≤${dte}d DTE'),
                      selected: config.optionsMinExitDte == dte,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsMinExitDte: dte),
                      ),
                    ),
                  for (final pin in [1.0, 2.0])
                    ChoiceChip(
                      label: Text('Pin ±${pin.toStringAsFixed(0)}%'),
                      selected:
                          (config.optionsPinProximityPercent - pin).abs() < 0.1,
                      onSelected: (_) => onChanged(
                        config.copyWith(optionsPinProximityPercent: pin),
                      ),
                    ),
                ],
              ),
              if (hasYieldEnabled)
                _StrategySwitchTile(
                  title: 'Defensive Short-Leg Roll Triggers',
                  subtitle: 'Alert/roll when |Δ| ≥ 0.50 or DTE ≤ 7',
                  value: config.yieldAutoRollEnabled,
                  onHelp: onYieldRollHelp,
                  onChanged: (v) => onChanged(
                    config.copyWith(yieldAutoRollEnabled: v),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String title;
  const _GroupHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
            letterSpacing: 0.4,
          ),
    );
  }
}

class _StrategySwitchTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onHelp;

  const _StrategySwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.onHelp,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onHelp != null) ...[
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onHelp,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.info_outline,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      value: value,
      onChanged: onChanged,
    );
  }
}

class _GuardChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _GuardChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: scheme.primary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
