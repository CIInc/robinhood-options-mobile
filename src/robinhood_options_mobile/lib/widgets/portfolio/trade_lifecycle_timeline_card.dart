import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/trade_lifecycle_event.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';

/// Interactive 5-stage decision audit timeline card rendered in trade detail
/// sheets, performance history, and pending proposal details.
class TradeLifecycleTimelineCard extends StatefulWidget {
  final Map<String, dynamic> trade;
  final Map<String, dynamic>? activeTrackedBuy;
  final TradeStrategyConfig? strategyConfig;
  final bool isPendingProposal;
  final bool? showBalancesOverride;
  final bool initiallyExpandedFirstStage;

  const TradeLifecycleTimelineCard({
    super.key,
    required this.trade,
    this.activeTrackedBuy,
    this.strategyConfig,
    this.isPendingProposal = false,
    this.showBalancesOverride,
    this.initiallyExpandedFirstStage = false,
  });

  @override
  State<TradeLifecycleTimelineCard> createState() =>
      _TradeLifecycleTimelineCardState();
}

class _TradeLifecycleTimelineCardState
    extends State<TradeLifecycleTimelineCard> {
  static final _currencyFormat = NumberFormat.simpleCurrency();
  static const String _maskedPrice = r'$••••';
  late final Set<int> _expandedStages;

  @override
  void initState() {
    super.initState();
    _expandedStages = widget.initiallyExpandedFirstStage ? {0} : <int>{};
  }

  bool _resolveShowBalances(BuildContext context) {
    if (widget.showBalancesOverride != null) {
      return widget.showBalancesOverride!;
    }
    try {
      return Provider.of<AccountStore?>(context)?.showBalances ?? true;
    } on ProviderNotFoundException {
      return true;
    }
  }

  String _formatPrice(double? value, bool showBalances) {
    if (value == null || !value.isFinite) return 'N/A';
    return showBalances ? _currencyFormat.format(value) : _maskedPrice;
  }

  ({Color color, IconData icon}) _statusVisual(
    TradeLifecycleStageStatus status,
    ColorScheme colorScheme,
  ) {
    switch (status) {
      case TradeLifecycleStageStatus.passed:
        return (color: Colors.green, icon: Icons.check_circle);
      case TradeLifecycleStageStatus.active:
        return (color: Colors.blue, icon: Icons.play_circle_fill);
      case TradeLifecycleStageStatus.warning:
        return (
          color: Colors.amber.shade700,
          icon: Icons.warning_amber_rounded
        );
      case TradeLifecycleStageStatus.blocked:
        return (color: colorScheme.error, icon: Icons.cancel);
      case TradeLifecycleStageStatus.completed:
        return (color: Colors.teal, icon: Icons.verified);
      case TradeLifecycleStageStatus.pending:
        return (color: colorScheme.onSurfaceVariant, icon: Icons.schedule);
    }
  }

  Color _slippageColor(double bps, ColorScheme colorScheme) {
    if (bps <= 0.05) return Colors.green;
    if (bps <= 15.0) return Colors.amber.shade800;
    return colorScheme.error;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showBalances = _resolveShowBalances(context);
    final audit = TradeLifecycleAudit.fromTradeMap(
      widget.trade,
      activeTrackedBuy: widget.activeTrackedBuy,
      strategyConfig: widget.strategyConfig,
      isPendingProposal: widget.isPendingProposal,
    );

    return Card(
      key: const ValueKey('trade-lifecycle-timeline-card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.timeline,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Trade Lifecycle Audit',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ),
                if (audit.slippageBps != null)
                  Container(
                    key: const ValueKey('lifecycle-slippage-pill'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _slippageColor(audit.slippageBps!, colorScheme)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      TradeLifecycleAudit.formatSlippageBps(audit.slippageBps!),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _slippageColor(audit.slippageBps!, colorScheme),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            for (int i = 0; i < audit.milestones.length; i++)
              _buildMilestoneRow(
                context: context,
                index: i,
                isLast: i == audit.milestones.length - 1,
                milestone: audit.milestones[i],
                audit: audit,
                showBalances: showBalances,
                colorScheme: colorScheme,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMilestoneRow({
    required BuildContext context,
    required int index,
    required bool isLast,
    required TradeLifecycleMilestone milestone,
    required TradeLifecycleAudit audit,
    required bool showBalances,
    required ColorScheme colorScheme,
  }) {
    final visual = _statusVisual(milestone.status, colorScheme);
    final isExpanded = _expandedStages.contains(index);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Icon(visual.icon, size: 18, color: visual.color),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
              child: Material(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: ValueKey('lifecycle-stage-$index'),
                  onTap: () {
                    setState(() {
                      if (isExpanded) {
                        _expandedStages.remove(index);
                      } else {
                        _expandedStages.add(index);
                      }
                    });
                  },
                  child: Semantics(
                    label:
                        '${milestone.title}: ${milestone.status.label}. ${milestone.summary}',
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  milestone.title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: visual.color.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  milestone.status.label,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: visual.color,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                isExpanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            milestone.summary,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                          if (isExpanded) ...[
                            const SizedBox(height: 10),
                            const Divider(height: 1),
                            const SizedBox(height: 10),
                            _buildStageDetail(
                              milestone.stage,
                              audit,
                              showBalances,
                              colorScheme,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageDetail(
    TradeLifecycleStage stage,
    TradeLifecycleAudit audit,
    bool showBalances,
    ColorScheme colorScheme,
  ) {
    switch (stage) {
      case TradeLifecycleStage.signalQualification:
        if (audit.clusters.isEmpty) {
          return Text(
            audit.signalStrength != null
                ? 'Composite Signal Strength: ${audit.signalStrength}%'
                : 'No per-indicator breakdown attached to this record.',
            style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
          );
        }
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: audit.clusters.map((cluster) {
            final dom = cluster.dominantSignal;
            final color = dom == 'BUY'
                ? Colors.green
                : (dom == 'SELL'
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant);
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: color.withValues(alpha: 0.3)),
              ),
              child: Text(
                '${cluster.clusterName}: ${cluster.bullishCount}B / '
                '${cluster.bearishCount}S / ${cluster.neutralCount}H',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            );
          }).toList(),
        );

      case TradeLifecycleStage.regimeAndGex:
        return Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _detailBadge(
              'Macro',
              audit.macroStatus ?? 'N/A',
              colorScheme,
            ),
            if (audit.gexPositioning != null)
              _detailBadge('Dealer GEX', audit.gexPositioning!, colorScheme),
            if (audit.gammaFlip != null)
              _detailBadge(
                'Gamma Flip',
                _formatPrice(audit.gammaFlip, showBalances),
                colorScheme,
              ),
            if (audit.pTrans != null)
              _detailBadge(
                'Call Wall',
                _formatPrice(audit.pTrans, showBalances),
                colorScheme,
              ),
            if (audit.nTrans != null)
              _detailBadge(
                'Put Wall',
                _formatPrice(audit.nTrans, showBalances),
                colorScheme,
              ),
          ],
        );

      case TradeLifecycleStage.reasoningAndRiskGuard:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (audit.reasoningText != null &&
                audit.reasoningText!.isNotEmpty) ...[
              Text(
                audit.reasoningText!,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurface,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _detailBadge(
                  'RiskGuard',
                  audit.riskGuardApproved == false
                      ? 'Blocked'
                      : (audit.riskGuardApproved == true
                          ? 'Approved'
                          : 'Cleared'),
                  colorScheme,
                ),
                if (audit.sizingSummary?['sizingMode'] != null)
                  _detailBadge(
                    'Sizing',
                    audit.sizingSummary!['sizingMode'].toString(),
                    colorScheme,
                  ),
                if (audit.sizingSummary?['cappedBy'] != null)
                  _detailBadge(
                    'Cap',
                    audit.sizingSummary!['cappedBy'].toString(),
                    colorScheme,
                  ),
              ],
            ),
          ],
        );

      case TradeLifecycleStage.executionAndSlippage:
        return Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _detailBadge(
              'Signal Price',
              _formatPrice(audit.signalPrice, showBalances),
              colorScheme,
            ),
            if (audit.liveQuotePrice != null)
              _detailBadge(
                'Live Quote',
                _formatPrice(audit.liveQuotePrice, showBalances),
                colorScheme,
              ),
            _detailBadge(
              audit.isPendingProposal ? 'Est. Entry' : 'Fill Price',
              _formatPrice(audit.fillPrice, showBalances),
              colorScheme,
            ),
            if (audit.slippageBps != null)
              _detailBadge(
                'Slippage',
                TradeLifecycleAudit.formatSlippageBps(audit.slippageBps!),
                colorScheme,
              ),
          ],
        );

      case TradeLifecycleStage.exitBracketState:
        return Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (audit.stopLossPrice != null)
              _detailBadge(
                'Stop-Loss',
                _formatPrice(audit.stopLossPrice, showBalances),
                colorScheme,
              ),
            if (audit.takeProfitPrice != null)
              _detailBadge(
                'Take-Profit',
                _formatPrice(audit.takeProfitPrice, showBalances),
                colorScheme,
              ),
            if (audit.highestPrice != null)
              _detailBadge(
                'Peak',
                _formatPrice(audit.highestPrice, showBalances),
                colorScheme,
              ),
            if (audit.totalStages > 0)
              _detailBadge(
                'Exit Tiers',
                '${audit.executedStages.length}/${audit.totalStages}',
                colorScheme,
              ),
            if (audit.realizedPnL != null)
              _detailBadge(
                'Realized P&L',
                showBalances
                    ? '${audit.realizedPnL! >= 0 ? '+' : ''}${_currencyFormat.format(audit.realizedPnL)}'
                    : _maskedPrice,
                colorScheme,
              ),
          ],
        );
    }
  }

  Widget _detailBadge(String label, String value, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }
}
