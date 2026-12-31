import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/services/futures_entry_guard.dart';

/// Three-tier risk comfort presets for Futures Simplified Mode,
/// mirroring Stock Auto-Trading's [RiskComfortLevel].
enum FuturesRiskComfortLevel {
  microConservative,
  balanced,
  highVolatility;

  String get label {
    switch (this) {
      case FuturesRiskComfortLevel.microConservative:
        return 'Conservative';
      case FuturesRiskComfortLevel.balanced:
        return 'Balanced';
      case FuturesRiskComfortLevel.highVolatility:
        return 'Active';
    }
  }

  int get tradeQuantity {
    switch (this) {
      case FuturesRiskComfortLevel.microConservative:
        return 1;
      case FuturesRiskComfortLevel.balanced:
        return 2;
      case FuturesRiskComfortLevel.highVolatility:
        return 3;
    }
  }

  double get stopLossPct {
    switch (this) {
      case FuturesRiskComfortLevel.microConservative:
        return 1.5;
      case FuturesRiskComfortLevel.balanced:
        return 2.0;
      case FuturesRiskComfortLevel.highVolatility:
        return 3.0;
    }
  }

  double get takeProfitPct {
    switch (this) {
      case FuturesRiskComfortLevel.microConservative:
        return 3.0;
      case FuturesRiskComfortLevel.balanced:
        return 4.0;
      case FuturesRiskComfortLevel.highVolatility:
        return 6.0;
    }
  }

  String get summary =>
      '$tradeQuantity ct • ${stopLossPct.toStringAsFixed(1)}% SL / ${takeProfitPct.toStringAsFixed(1)}% TP';
}

/// 1-tap Risk Comfort Preset card shown in Futures Simplified Mode.
class FuturesRiskComfortCard extends StatelessWidget {
  final int currentQuantity;
  final double currentStopLossPct;
  final double? currentTakeProfitPct;
  final String title;
  final ValueChanged<FuturesRiskComfortLevel> onSelected;

  const FuturesRiskComfortCard({
    super.key,
    required this.currentQuantity,
    required this.currentStopLossPct,
    this.currentTakeProfitPct,
    this.title = '3. Risk Comfort Level',
    required this.onSelected,
  });

  bool _isSelected(FuturesRiskComfortLevel level) =>
      currentQuantity == level.tradeQuantity &&
      (currentStopLossPct - level.stopLossPct).abs() < 0.05 &&
      (currentTakeProfitPct == null ||
          (currentTakeProfitPct! - level.takeProfitPct).abs() < 0.05);

  void _showRiskComfortDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Futures Risk Comfort Levels'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: FuturesRiskComfortLevel.values
              .map(
                (level) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '• ${level.label}: ${level.summary}',
                    style: Theme.of(dialogCtx).textTheme.bodyMedium,
                  ),
                ),
              )
              .toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final matchesPreset = FuturesRiskComfortLevel.values.any(_isSelected);
    final tpDisplay =
        (currentTakeProfitPct ?? (currentStopLossPct * 2)).toStringAsFixed(1);

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined,
                    size: 20, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Tooltip(
                            message: 'About Risk Comfort Levels',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => _showRiskComfortDialog(context),
                              child: Icon(
                                Icons.info_outline,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Auto-tunes stop-loss, profit target, and contract sizing',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (!matchesPreset) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Custom Quant Pro risk bounds active (${currentStopLossPct.toStringAsFixed(1)}% SL / $tpDisplay% TP / $currentQuantity ct). Tap a preset below to override.',
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<FuturesRiskComfortLevel>(
                key: const ValueKey('futures-risk-comfort-segmented-button'),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStateProperty.all(
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                emptySelectionAllowed: !matchesPreset,
                segments: FuturesRiskComfortLevel.values
                    .map(
                      (level) => ButtonSegment<FuturesRiskComfortLevel>(
                        value: level,
                        icon: Icon(
                          switch (level) {
                            FuturesRiskComfortLevel.microConservative =>
                              Icons.shield_outlined,
                            FuturesRiskComfortLevel.balanced => Icons.balance,
                            FuturesRiskComfortLevel.highVolatility =>
                              Icons.bolt,
                          },
                          size: 16,
                        ),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(level.label),
                        ),
                      ),
                    )
                    .toList(),
                selected: matchesPreset
                    ? {
                        FuturesRiskComfortLevel.values.firstWhere(_isSelected),
                      }
                    : const <FuturesRiskComfortLevel>{},
                onSelectionChanged: (selection) {
                  if (selection.isEmpty) return;
                  onSelected(selection.first);
                },
              ),
            ),
            const SizedBox(height: 12),
            Semantics(
              label:
                  'Current risk tuning: Stop Loss ${currentStopLossPct.toStringAsFixed(1)}%, '
                  'Take Profit $tpDisplay%, Trade Size $currentQuantity contracts',
              child: Wrap(
                key: const ValueKey('futures-risk-comfort-metrics-wrap'),
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildMetricPill(
                    context,
                    label: 'Stop Loss',
                    value: '${currentStopLossPct.toStringAsFixed(1)}%',
                    color: Colors.redAccent,
                  ),
                  _buildMetricPill(
                    context,
                    label: 'Take Profit',
                    value: '$tpDisplay%',
                    color: Colors.green,
                  ),
                  _buildMetricPill(
                    context,
                    label: 'Trade Size',
                    value: '$currentQuantity ct',
                    color: colorScheme.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricPill(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Futures-native equivalent of Stocks' `CapitalBudgetCard`.
///
/// Expresses risk capacity in terms of **margin buffer %** alongside hard
/// notional and contract caps, avoiding misleading 1x equity assumptions.
class FuturesMarginBudgetCard extends StatelessWidget {
  final double availableBuyingPower;
  final double maxNotional;
  final int maxContracts;
  final bool showBalances;
  final String title;
  final List<String> selectedContracts;
  final ValueChanged<double> onMaxNotionalChanged;
  final ValueChanged<double>? onMaxNotionalChangeEnd;
  final VoidCallback? onSwapToMicros;

  const FuturesMarginBudgetCard({
    super.key,
    required this.availableBuyingPower,
    required this.maxNotional,
    required this.maxContracts,
    this.showBalances = true,
    this.title = '2. Margin Budget',
    this.selectedContracts = const [],
    required this.onMaxNotionalChanged,
    this.onMaxNotionalChangeEnd,
    this.onSwapToMicros,
  });

  static final NumberFormat _currency = NumberFormat.simpleCurrency(
    decimalDigits: 0,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final clampedNotional = maxNotional.clamp(10000.0, 500000.0);
    final estMarginBuffer = availableBuyingPower > 0
        ? (availableBuyingPower * 0.25)
        : (clampedNotional * 0.10);
    String fmt(double value) => showBalances ? _currency.format(value) : '••••';
    final budgetEval = selectedContracts.isNotEmpty
        ? FuturesEntryGuard.evaluateContractsBudget(
            contracts: selectedContracts,
            maxNotional: clampedNotional,
            availableBuyingPower: availableBuyingPower,
          )
        : null;

    return Card(
      key: const ValueKey('futures-margin-budget-card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.account_balance_wallet_outlined,
                    size: 20, color: colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Hard notional exposure & margin buffer cap',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  fmt(clampedNotional),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Slider(
              key: const ValueKey('futures-margin-notional-slider'),
              value: clampedNotional,
              min: 10000,
              max: 500000,
              divisions: 49,
              label: fmt(clampedNotional),
              onChanged: onMaxNotionalChanged,
              onChangeEnd: onMaxNotionalChangeEnd,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _pill(
                  context,
                  label: 'Margin Buffer',
                  value: fmt(estMarginBuffer),
                  color: colorScheme.primary,
                ),
                _pill(
                  context,
                  label: 'Max Notional',
                  value: fmt(clampedNotional),
                  color: Colors.orange,
                ),
                _pill(
                  context,
                  label: 'Max Contracts',
                  value: '$maxContracts ct',
                  color: colorScheme.secondary,
                ),
                if (budgetEval != null && budgetEval.totalMargin > 0) ...[
                  _pill(
                    context,
                    label: 'Est. Margin (1× each)',
                    value: fmt(budgetEval.totalMargin),
                    color: (availableBuyingPower > 0 &&
                            budgetEval.maxSingleMargin > availableBuyingPower)
                        ? colorScheme.error
                        : Colors.teal,
                  ),
                  _pill(
                    context,
                    label: 'Largest Notional',
                    value: fmt(budgetEval.maxSingleNotional),
                    color: budgetEval.maxSingleNotional > clampedNotional
                        ? colorScheme.error
                        : colorScheme.primary,
                  ),
                ],
              ],
            ),
            if (budgetEval != null &&
                availableBuyingPower > 0 &&
                budgetEval.totalMargin > 0) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final util = (budgetEval.totalMargin / availableBuyingPower)
                      .clamp(0.0, 1.5);
                  final utilPct = (util * 100).round();
                  final barColor = util >= 0.75
                      ? colorScheme.error
                      : (util >= 0.5 ? Colors.orange : Colors.teal);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Estimated Margin Utilization (1× each)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 10,
                              ),
                            ),
                          ),
                          Text(
                            '$utilPct%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: barColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          key: const ValueKey(
                            'futures-margin-utilization-bar',
                          ),
                          value: util.clamp(0.0, 1.0),
                          minHeight: 6,
                          color: barColor,
                          backgroundColor: colorScheme.surfaceContainerHighest,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
            if (budgetEval != null &&
                budgetEval.overBudgetRoots.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                key: const ValueKey('futures-margin-budget-over-warning'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.amber.shade700.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: Colors.amber.shade800,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${budgetEval.overBudgetRoots.join(', ')} exceed your ${fmt(clampedNotional)} cap or buying power—entries may be skipped.'
                            '${budgetEval.microSuggestions.isNotEmpty ? ' Consider ${budgetEval.microSuggestions.join(', ')} for lower margin.' : ''}',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (onSwapToMicros != null &&
                        budgetEval.microSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ActionChip(
                          key: const ValueKey(
                            'futures-margin-swap-micros-button',
                          ),
                          avatar: const Icon(Icons.swap_horiz, size: 15),
                          label: Text(
                            'Swap to ${budgetEval.microSuggestions.join(', ')}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onPressed: onSwapToMicros,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ] else if (budgetEval != null &&
                budgetEval.maxSingleNotional > 0) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    size: 15,
                    color: Colors.teal.shade600,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'All ${selectedContracts.length} selected ${selectedContracts.length == 1 ? 'contract fits' : 'contracts fit'} within your estimated Margin Budget (1× each).',
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ] else if (clampedNotional < 30000) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.amber.shade700.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: Colors.amber.shade800,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${fmt(clampedNotional)} cap may block 1 MES, MNQ, or MHG micro contract (typical notional \$15k–\$30k+).',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _pill(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Strategy Style selector matching Stocks Auto-Trading's
/// `_buildStrategyStyleSelector` (`Systematic Rules` vs `Agentic Reasoning`).
class FuturesExecutionModeBanner extends StatelessWidget {
  final bool isPaperMode;
  final TradingMode tradingMode;
  final ValueChanged<TradingMode> onTradingModeChanged;

  const FuturesExecutionModeBanner({
    super.key,
    required this.isPaperMode,
    required this.tradingMode,
    required this.onTradingModeChanged,
  });

  void _showStrategyStyleDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Futures Strategy Styles'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '• Systematic Rules: Deterministic multi-indicator signals evaluated across your configured futures contracts and RiskGuard limits.',
            ),
            SizedBox(height: 10),
            Text(
              '• Agentic Reasoning: Reserves AI-assisted macro and term-structure context for future signal synthesis while respecting all hard risk caps.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isReasoning = tradingMode == TradingMode.reasoning;
    final accentColor = isReasoning ? Colors.purple : Colors.teal;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.12),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isReasoning ? Icons.psychology : Icons.functions,
                  size: 18,
                  color: accentColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Strategy Style',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: 'Learn about Strategy Styles',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showStrategyStyleDialog(context),
                          child: Icon(
                            Icons.info_outline,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    isReasoning ? 'Agentic AI Active' : 'Systematic Active',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TradingMode>(
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: const [
                  ButtonSegment<TradingMode>(
                    value: TradingMode.systematic,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Systematic Rules'),
                    ),
                    icon: Icon(Icons.functions),
                  ),
                  ButtonSegment<TradingMode>(
                    value: TradingMode.reasoning,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Agentic Reasoning'),
                    ),
                    icon: Icon(Icons.psychology),
                  ),
                ],
                selected: {tradingMode},
                onSelectionChanged: (next) => onTradingModeChanged(next.first),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isReasoning
                  ? 'Uses AI reasoning context with RiskGuard caps (falls back to systematic signals when unavailable).'
                  : 'Deterministic multi-indicator rules across your monitored futures contracts.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filter categories for Futures Recent Activity log.
enum FuturesActivityFilter {
  all('All'),
  executed('Executed'),
  blocked('Blocked'),
  errors('Errors');

  final String label;
  const FuturesActivityFilter(this.label);

  bool matches(String entry) {
    final lower = entry.toLowerCase();
    switch (this) {
      case FuturesActivityFilter.all:
        return true;
      case FuturesActivityFilter.executed:
        return lower.contains('executed') ||
            lower.contains('paper futures trade') ||
            lower.contains('approved');
      case FuturesActivityFilter.blocked:
        return lower.contains('blocked') ||
            lower.contains('rejected') ||
            lower.contains('below minimum') ||
            lower.contains('max notional') ||
            lower.contains('guard') ||
            lower.contains('skipped') ||
            lower.contains('cooldown') ||
            lower.contains('pin mismatch') ||
            lower.contains('circuit breaker');
      case FuturesActivityFilter.errors:
        return lower.contains('error') ||
            lower.contains('failed') ||
            lower.contains('❌');
    }
  }
}

/// Horizontal filter chips for Futures activity logs.
class FuturesActivityFilterChips extends StatelessWidget {
  final FuturesActivityFilter selected;
  final ValueChanged<FuturesActivityFilter> onChanged;

  const FuturesActivityFilterChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < FuturesActivityFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            ChoiceChip(
              key: ValueKey(
                  'futures-log-filter-${FuturesActivityFilter.values[i].name}'),
              label: Text(FuturesActivityFilter.values[i].label),
              selected: selected == FuturesActivityFilter.values[i],
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onChanged(FuturesActivityFilter.values[i]),
            ),
          ],
        ],
      ),
    );
  }
}
