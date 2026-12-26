import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/services/macro_shock_replay_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';

/// Portfolio-wide historical macro shock replay card aggregating Equities,
/// Options, and Futures P&L plus estimated Reg-T/futures margin impact.
class MacroShockReplayCard extends StatefulWidget {
  final List<InstrumentPosition> positions;
  final List<OptionAggregatePosition> optionPositions;
  final List<dynamic> futuresPositions;

  const MacroShockReplayCard({
    super.key,
    required this.positions,
    this.optionPositions = const [],
    this.futuresPositions = const [],
  });

  @override
  State<MacroShockReplayCard> createState() => _MacroShockReplayCardState();
}

class _MacroShockReplayCardState extends State<MacroShockReplayCard> {
  static const String _maskedValue = r'$••••';
  int _selectedScenarioIndex = 0;

  bool _getShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      // Fail closed so balances are never leaked outside an AccountStore scope.
      return false;
    }
  }

  String _formatSignedCurrency(double value, bool showBalances) {
    if (!showBalances) return _maskedValue;
    final prefix = value > 0 ? '+' : (value < 0 ? '-' : '');
    return '$prefix${formatCurrency.format(value.abs())}';
  }

  String _formatSignedPercent(double fraction) {
    final pct = fraction * 100;
    final prefix = pct > 0 ? '+' : '';
    return '$prefix${pct.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showBalances = _getShowBalances(context);
    final scenario =
        MacroShockReplayService.builtInScenarios[_selectedScenarioIndex];
    final underlyingSpotBySymbol = <String, double>{};
    for (final p in widget.positions) {
      final sym = p.instrumentObj?.symbol.toUpperCase();
      final spot = p.instrumentObj?.quoteObj?.lastTradePrice;
      if (sym != null &&
          sym.isNotEmpty &&
          spot != null &&
          spot.isFinite &&
          spot > 0) {
        underlyingSpotBySymbol[sym] = spot;
      }
    }
    final result = MacroShockReplayService.replay(
      scenario: scenario,
      equityPositions: widget.positions,
      optionPositions: widget.optionPositions,
      futuresPositions: widget.futuresPositions,
      underlyingSpotBySymbol: underlyingSpotBySymbol,
    );

    final pnlColor = result.totalShockPnl >= 0
        ? (theme.brightness == Brightness.dark
            ? Colors.green.shade300
            : Colors.green.shade700)
        : (theme.brightness == Brightness.dark
            ? Colors.red.shade300
            : theme.colorScheme.error);

    final marginColor = result.marginImpact > 0
        ? (theme.brightness == Brightness.dark
            ? Colors.orange.shade300
            : Colors.orange.shade800)
        : theme.colorScheme.onSurfaceVariant;

    final worstHit = result.worstHit(limit: 4);

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history_toggle_off_outlined,
                  color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Macro Shock Replay',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Historical regimes across equities, options & futures',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.info_outline, size: 20),
                tooltip: 'Macro Shock Replay Guide',
                onPressed: () => MetricPresentation.showDefinitionDialog(
                  context,
                  'Macro Shock Replay',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0;
                    i < MacroShockReplayService.builtInScenarios.length;
                    i++) ...[
                  ChoiceChip(
                    label: Text(
                      MacroShockReplayService.builtInScenarios[i].label,
                    ),
                    selected: i == _selectedScenarioIndex,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _selectedScenarioIndex = i),
                  ),
                  if (i < MacroShockReplayService.builtInScenarios.length - 1)
                    const SizedBox(width: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${scenario.fullName} · ${scenario.period}',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            scenario.description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (!result.hasPositions)
            Text(
              'Historical replay requires priced equity, option, or futures positions.',
              style: theme.textTheme.bodyMedium,
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: _kpiTile(
                    context,
                    label: 'Projected P&L',
                    value: _formatSignedCurrency(
                        result.totalShockPnl, showBalances),
                    subValue: _formatSignedPercent(result.totalShockPercent),
                    accentColor: pnlColor,
                    semanticLabel: showBalances
                        ? 'Projected P&L: ${_formatSignedCurrency(result.totalShockPnl, true)}, ${_formatSignedPercent(result.totalShockPercent)}'
                        : 'Projected P&L hidden, ${_formatSignedPercent(result.totalShockPercent)}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _kpiTile(
                    context,
                    label: 'Est. Margin Impact',
                    value: _formatSignedCurrency(
                        result.marginImpact, showBalances),
                    subValue: result.marginImpact > 0
                        ? 'Higher req.'
                        : 'Unchanged/lower',
                    accentColor: marginColor,
                    semanticLabel: showBalances
                        ? 'Estimated margin impact: ${_formatSignedCurrency(result.marginImpact, true)}'
                        : 'Estimated margin impact hidden',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (result.equityCount > 0)
                  _assetPill(
                    context,
                    'Equities (${result.equityCount})',
                    result.equityPnl,
                    showBalances,
                  ),
                if (result.optionCount > 0)
                  _assetPill(
                    context,
                    'Options (${result.optionCount})',
                    result.optionPnl,
                    showBalances,
                  ),
                if (result.futuresCount > 0)
                  _assetPill(
                    context,
                    'Futures (${result.futuresCount})',
                    result.futuresPnl,
                    showBalances,
                  ),
              ],
            ),
            if (worstHit.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Worst-Hit Positions',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              for (final item in worstHit)
                _worstHitRow(context, item, showBalances),
            ],
          ],
          const SizedBox(height: 10),
          Text(
            'Illustrative historical regime replay — not a forecast or investment advice.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiTile(
    BuildContext context, {
    required String label,
    required String value,
    required String subValue,
    required Color accentColor,
    required String semanticLabel,
  }) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: semanticLabel,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accentColor.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _assetPill(
    BuildContext context,
    String label,
    double pnl,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final color = pnl >= 0
        ? (theme.brightness == Brightness.dark
            ? Colors.green.shade300
            : Colors.green.shade700)
        : (theme.brightness == Brightness.dark
            ? Colors.red.shade300
            : theme.colorScheme.error);
    final formatted = _formatSignedCurrency(pnl, showBalances);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: showBalances ? '$label: $formatted' : '$label impact hidden',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$label · $formatted',
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _worstHitRow(
    BuildContext context,
    MacroShockPositionImpact item,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final color = item.shockPnl >= 0
        ? (theme.brightness == Brightness.dark
            ? Colors.green.shade300
            : Colors.green.shade700)
        : (theme.brightness == Brightness.dark
            ? Colors.red.shade300
            : theme.colorScheme.error);
    final pnlText = _formatSignedCurrency(item.shockPnl, showBalances);
    final pctText = _formatSignedPercent(item.shockPercent);

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: showBalances
          ? '${item.symbol} ${item.assetClass.label}: $pnlText ($pctText), ${item.methodNote}'
          : '${item.symbol} ${item.assetClass.label}: $pctText, balance hidden',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.symbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          item.assetClass.label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    item.methodNote,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  pnlText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(
                  pctText,
                  style: theme.textTheme.labelSmall?.copyWith(color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
