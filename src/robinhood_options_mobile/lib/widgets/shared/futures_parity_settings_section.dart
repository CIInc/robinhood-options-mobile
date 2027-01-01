import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/futures_readiness_service.dart';

/// Discovery callout / active banner matching Stocks Auto-Trading's
/// **Simplified ↔ Quant Pro** progressive disclosure UI.
class FuturesUiModeBar extends StatelessWidget {
  final AgenticTradingUiMode mode;
  final ValueChanged<AgenticTradingUiMode> onChanged;

  const FuturesUiModeBar({
    super.key,
    required this.mode,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (mode == AgenticTradingUiMode.quantPro) {
      return Container(
        key: const ValueKey('futures-quant-pro-active-banner'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.primary.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.science_outlined, size: 18, color: colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quant Pro Mode Active',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    '19 indicators, Dynamic ATR stops & partial exits unlocked',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: const ValueKey('futures-switch-to-simplified-button'),
              onPressed: () => onChanged(AgenticTradingUiMode.simplified),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: const Text('Simplified'),
            ),
          ],
        ),
      );
    }

    return Card(
      key: const ValueKey('futures-switch-to-quant-pro-card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.primaryContainer.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.science_outlined,
                    size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Need full quantitative control?',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Unlock all 19 technical indicators, Dynamic ATR stops, and partial scale-out exits without losing your current settings.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                key: const ValueKey('futures-switch-to-quant-pro-button'),
                onPressed: () => onChanged(AgenticTradingUiMode.quantPro),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('Switch to Quant Pro'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 5-point Safe Start readiness card for Futures Auto-Trading.
class FuturesSafeStartCard extends StatelessWidget {
  final FuturesTradingConfig config;
  final BrokerageUserStore? brokerageUserStore;
  final AccountStore? accountStore;
  final PaperTradingStore? paperTradingStore;
  final double? estimatedInitialMargin;
  final ValueChanged<String>? onRemediate;

  const FuturesSafeStartCard({
    super.key,
    required this.config,
    this.brokerageUserStore,
    this.accountStore,
    this.paperTradingStore,
    this.estimatedInitialMargin,
    this.onRemediate,
  });

  @override
  Widget build(BuildContext context) {
    final checks = FuturesReadinessService.evaluate(
      config,
      brokerageUserStore: brokerageUserStore,
      accountStore: accountStore,
      paperTradingStore: paperTradingStore,
      estimatedInitialMargin: estimatedInitialMargin,
    );
    final passedCount = checks.where((c) => c.passed).length;
    final allPassed = passedCount == checks.length;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final statusColor = allPassed
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (isDark ? Colors.amber.shade300 : Colors.amber.shade800);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  allPassed
                      ? Icons.verified_user_outlined
                      : Icons.shield_outlined,
                  size: 18,
                  color: statusColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Safe Start Readiness',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  '$passedCount/${checks.length} ready',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final check in checks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Semantics(
                  excludeSemantics: true,
                  label:
                      '${check.title}: ${check.passed ? "passed" : "needs attention"}. ${check.detail}',
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        check.passed
                            ? Icons.check_circle_outline
                            : Icons.warning_amber_rounded,
                        size: 16,
                        color: check.passed
                            ? (isDark
                                ? Colors.green.shade300
                                : Colors.green.shade700)
                            : (isDark
                                ? Colors.amber.shade300
                                : Colors.amber.shade800),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${check.title} — ${check.detail}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (!check.passed &&
                          check.remediationLabel != null &&
                          onRemediate != null)
                        TextButton(
                          onPressed: () => onRemediate!(check.id),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            minimumSize: const Size(0, 28),
                          ),
                          child: Text(check.remediationLabel!),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Parity controls for Macro Risk-Off Policy, Macro Event Blackout,
/// Dynamic ATR Stops / Partial Exits, and Execution Safety (Paper Quote Source,
/// Live Account Pin, Drift Auto-Demotion).
class FuturesParitySettingsSection extends StatelessWidget {
  final FuturesTradingConfig config;
  final ValueChanged<FuturesTradingConfig> onChanged;
  final BrokerageUserStore? brokerageUserStore;
  final AccountStore? accountStore;
  final PaperTradingStore? paperTradingStore;
  final double? estimatedInitialMargin;

  const FuturesParitySettingsSection({
    super.key,
    required this.config,
    required this.onChanged,
    this.brokerageUserStore,
    this.accountStore,
    this.paperTradingStore,
    this.estimatedInitialMargin,
  });

  @override
  Widget build(BuildContext context) {
    final strategy = config.strategyConfig;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isQuantPro = config.uiMode == AgenticTradingUiMode.quantPro;

    void updateStrategy(FuturesStrategyConfig next) {
      onChanged(config.copyWith(strategyConfig: next));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FuturesUiModeBar(
          mode: config.uiMode,
          onChanged: (next) => onChanged(config.copyWith(uiMode: next)),
        ),
        const SizedBox(height: 8),
        FuturesSafeStartCard(
          config: config,
          brokerageUserStore: brokerageUserStore,
          accountStore: accountStore,
          paperTradingStore: paperTradingStore,
          estimatedInitialMargin: estimatedInitialMargin,
        ),
        // 1. Macro Risk-Off & Catalyst Blackout
        Card(
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 8),
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Macro & Event Protection',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final policy in MacroRiskOffPolicy.values)
                      ChoiceChip(
                        label: Text(policy.label),
                        selected: strategy.macroRiskOffPolicy == policy,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => updateStrategy(
                          strategy.copyWith(macroRiskOffPolicy: policy),
                        ),
                      ),
                  ],
                ),
                if (strategy.macroRiskOffPolicy ==
                    MacroRiskOffPolicy.reduceSize) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Risk-Off Size Reduction',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Text(
                        '${(strategy.riskOffSizeReduction * 100).round()}%',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: strategy.riskOffSizeReduction.clamp(0.1, 0.9),
                    min: 0.1,
                    max: 0.9,
                    divisions: 8,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(riskOffSizeReduction: v),
                    ),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'Macro Event Blackout',
                    style:
                        TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
                  ),
                  subtitle: Text(
                    'Pause entries -${strategy.macroPreEventMinutes}m / '
                    '+${strategy.macroPostEventMinutes}m around CPI, FOMC, NFP',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: strategy.macroEventBlackoutEnabled,
                  onChanged: (v) => updateStrategy(
                    strategy.copyWith(macroEventBlackoutEnabled: v),
                  ),
                ),
              ],
            ),
          ),
        ),
        // 2. Execution Safety (Paper Quote Source, Live Pin, Drift Demotion)
        Card(
          elevation: 0,
          margin: const EdgeInsets.symmetric(vertical: 8),
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Account Pinning & Drift Safety',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<PaperQuoteSource>(
                  initialValue: config.paperQuoteSource,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Paper Quote Source',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: PaperQuoteSource.selectedBrokerage,
                      child: Text('Active Account (Auto)'),
                    ),
                    DropdownMenuItem(
                      value: PaperQuoteSource.robinhood,
                      child: Text('Robinhood'),
                    ),
                    DropdownMenuItem(
                      value: PaperQuoteSource.schwab,
                      child: Text('Schwab'),
                    ),
                    DropdownMenuItem(
                      value: PaperQuoteSource.public,
                      child: Text('Public.com'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      onChanged(config.copyWith(paperQuoteSource: v));
                    }
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  title: const Text(
                    'Auto-Demote to Paper on Drift',
                    style:
                        TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
                  ),
                  subtitle: const Text(
                    'Revert live trading to Paper if drawdown breaches 2σ',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: config.autoDemoteToPaperOnDrift,
                  onChanged: (v) =>
                      onChanged(config.copyWith(autoDemoteToPaperOnDrift: v)),
                ),
              ],
            ),
          ),
        ),
        // 3. Quant Pro Dynamic ATR Stops & Partial Exits
        if (isQuantPro)
          Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 8),
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Dynamic ATR Stops & Partial Exits',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Dynamic ATR TP/SL',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      'SL ${strategy.atrStopMultiplier.toStringAsFixed(1)}× ATR · '
                      'TP ${strategy.atrProfitMultiplier.toStringAsFixed(1)}× ATR',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: strategy.dynamicAtrStopsEnabled,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(dynamicAtrStopsEnabled: v),
                    ),
                  ),
                  if (strategy.dynamicAtrStopsEnabled) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Stop: ${strategy.atrStopMultiplier.toStringAsFixed(1)}×',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Slider(
                            value: strategy.atrStopMultiplier.clamp(0.5, 5.0),
                            min: 0.5,
                            max: 5.0,
                            divisions: 9,
                            onChanged: (v) => updateStrategy(
                              strategy.copyWith(atrStopMultiplier: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Target: ${strategy.atrProfitMultiplier.toStringAsFixed(1)}×',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Slider(
                            value:
                                strategy.atrProfitMultiplier.clamp(0.5, 10.0),
                            min: 0.5,
                            max: 10.0,
                            divisions: 19,
                            onChanged: (v) => updateStrategy(
                              strategy.copyWith(atrProfitMultiplier: v),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Partial Exits (Scale-Out)',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      strategy.exitStages.isEmpty
                          ? 'Adds default 50% / 50% exit stages'
                          : '${strategy.exitStages.length} staged exit${strategy.exitStages.length == 1 ? '' : 's'} active',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: strategy.enablePartialExits,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(
                        enablePartialExits: v,
                        exitStages: v && strategy.exitStages.isEmpty
                            ? [
                                ExitStage(
                                  profitTargetPercent: 2.0,
                                  quantityPercent: 50,
                                ),
                                ExitStage(
                                  profitTargetPercent: 4.0,
                                  quantityPercent: 50,
                                ),
                              ]
                            : strategy.exitStages,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        // 4. Quant Pro 5-Tier Sequential Exit Stops & Daily Trade Limit
        if (isQuantPro)
          Card(
            elevation: 0,
            margin: const EdgeInsets.symmetric(vertical: 8),
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '5-Tier Exit Stops & Daily Cap',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Catastrophic Stop (Tier 5)',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      'Hard exit at -${strategy.catastrophicStopPercent.toStringAsFixed(0)}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: strategy.enableCatastrophicStop,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(enableCatastrophicStop: v),
                    ),
                  ),
                  if (strategy.enableCatastrophicStop)
                    Slider(
                      value: strategy.catastrophicStopPercent.clamp(5.0, 90.0),
                      min: 5.0,
                      max: 90.0,
                      divisions: 17,
                      label:
                          '-${strategy.catastrophicStopPercent.toStringAsFixed(0)}%',
                      onChanged: (v) => updateStrategy(
                        strategy.copyWith(catastrophicStopPercent: v),
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Macro Regime Stop (Tier 4)',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: const Text(
                      'Exit open positions on defensive / risk-off regimes',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: strategy.enableMacroRegimeStop,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(enableMacroRegimeStop: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    title: const Text(
                      'Stalled Session Stop (Tier 3)',
                      style: TextStyle(
                        fontWeight: FontWeight.normal,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      'Exit after ${strategy.stalledSessionsStopLimit} cycles without new high',
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: strategy.enableTimeThetaStop,
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(enableTimeThetaStop: v),
                    ),
                  ),
                  if (strategy.enableTimeThetaStop)
                    Slider(
                      value: strategy.stalledSessionsStopLimit
                          .toDouble()
                          .clamp(2.0, 30.0),
                      min: 2.0,
                      max: 30.0,
                      divisions: 28,
                      label: '${strategy.stalledSessionsStopLimit} cycles',
                      onChanged: (v) => updateStrategy(
                        strategy.copyWith(
                          stalledSessionsStopLimit: v.round(),
                        ),
                      ),
                    ),
                  const Divider(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Daily Trade Limit',
                          style: TextStyle(fontSize: 14),
                        ),
                      ),
                      Text(
                        '${strategy.dailyTradeLimit} / day',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: strategy.dailyTradeLimit.toDouble().clamp(1.0, 50.0),
                    min: 1.0,
                    max: 50.0,
                    divisions: 49,
                    label: '${strategy.dailyTradeLimit}',
                    onChanged: (v) => updateStrategy(
                      strategy.copyWith(dailyTradeLimit: v.round()),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
