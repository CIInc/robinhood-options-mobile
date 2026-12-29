import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/widgets/futures_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_proposal_detail_widget.dart';

/// Performance analytics, execution history, and activity log sub-view for
/// Futures Auto-Trading, mirroring `AgenticTradingPerformanceWidget`.
class FuturesTradingPerformanceWidget extends StatefulWidget {
  const FuturesTradingPerformanceWidget({super.key});

  @override
  State<FuturesTradingPerformanceWidget> createState() =>
      _FuturesTradingPerformanceWidgetState();
}

class _FuturesTradingPerformanceWidgetState
    extends State<FuturesTradingPerformanceWidget>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final NumberFormat _currency = NumberFormat.simpleCurrency();
  String _rangeFilter = 'ALL'; // 'ALL' | 'TODAY' | '7D' | '30D'
  String _historyFilter = 'ALL'; // 'ALL' | 'BUY' | 'SELL' | 'REJECTED'

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  double _parseDouble(dynamic raw) {
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  int _parseInt(dynamic raw) {
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '') ?? 0;
  }

  String _formatMoney(double value, bool showBalances, {bool signed = false}) {
    if (!showBalances) return '••••';
    final prefix = signed && value > 0 ? '+' : '';
    return '$prefix${_currency.format(value)}';
  }

  String _tradeAction(Map<String, dynamic> trade) =>
      (trade['action'] ?? trade['side'] ?? '').toString().toUpperCase();

  bool _isRejected(Map<String, dynamic> trade) =>
      trade['rejected'] == true || trade['status'] == 'rejected';

  String _tradeSymbol(Map<String, dynamic> trade) => (trade['contractLabel'] ??
          trade['symbol'] ??
          trade['contractId'] ??
          'Contract')
      .toString();

  List<Map<String, dynamic>> _filterByRange(
    List<Map<String, dynamic>> history,
  ) {
    final now = DateTime.now();
    return history.where((trade) {
      if (_rangeFilter == 'ALL') return true;
      final dt = _parseDate(trade['timestamp']);
      if (dt == null) return false;
      final local = dt.toLocal();
      if (_rangeFilter == 'TODAY') {
        return local.year == now.year &&
            local.month == now.month &&
            local.day == now.day;
      }
      if (_rangeFilter == '7D') {
        return now.difference(local).inDays < 7;
      }
      if (_rangeFilter == '30D') {
        return now.difference(local).inDays < 30;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final showBalances = Provider.of<AccountStore>(context).showBalances;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Futures Performance'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.analytics), text: 'Stats'),
            Tab(icon: Icon(Icons.history), text: 'History'),
          ],
        ),
      ),
      body: Consumer<FuturesAutoTradingProvider>(
        builder: (context, provider, child) {
          return TabBarView(
            controller: _tabController,
            children: [
              _buildStatsTab(context, provider, showBalances),
              _buildHistoryTab(context, provider, showBalances),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatsTab(
    BuildContext context,
    FuturesAutoTradingProvider provider,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final filtered = _filterByRange(provider.autoTradeHistory);

    var totalPnl = 0.0;
    var grossWin = 0.0;
    var grossLoss = 0.0;
    var wins = 0;
    var losses = 0;
    var buys = 0;
    var sells = 0;
    var rejected = 0;
    var paperCount = 0;
    var liveCount = 0;
    var totalContracts = 0;
    var totalNotional = 0.0;
    Map<String, dynamic>? bestTrade;
    double? bestPnl;
    Map<String, dynamic>? worstTrade;
    double? worstPnl;

    for (final trade in filtered) {
      final isRej = _isRejected(trade);
      if (isRej) {
        rejected++;
        continue;
      }
      final action = _tradeAction(trade);
      if (action == 'BUY') buys++;
      if (action == 'SELL') sells++;

      final isPaper = trade['isPaperMode'] == true ||
          trade['paperMode'] == true ||
          provider.config.paperTradingMode;
      if (isPaper) {
        paperCount++;
      } else {
        liveCount++;
      }

      final qty = _parseInt(trade['quantity']);
      final price = _parseDouble(trade['price']);
      final mult = _parseDouble(trade['multiplier']);
      final effectiveQty = qty > 0 ? qty : 1;
      totalContracts += effectiveQty;
      totalNotional += effectiveQty * price * (mult > 0 ? mult : 1.0);

      final pnl = _parseDouble(trade['pnl']);
      totalPnl += pnl;
      if (pnl > 0) {
        wins++;
        grossWin += pnl;
      } else if (pnl < 0) {
        losses++;
        grossLoss += pnl.abs();
      }
      if (bestPnl == null || pnl > bestPnl) {
        bestPnl = pnl;
        bestTrade = trade;
      }
      if (worstPnl == null || pnl < worstPnl) {
        worstPnl = pnl;
        worstTrade = trade;
      }
    }

    final executed = filtered.length - rejected;
    final closedWithPnl = wins + losses;
    final winRate = closedWithPnl > 0 ? (wins / closedWithPnl) * 100.0 : 0.0;
    final avgPnl = executed > 0 ? totalPnl / executed : 0.0;
    final profitFactor =
        grossLoss > 0 ? grossWin / grossLoss : (grossWin > 0 ? 99.9 : 0.0);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in const [
              ('ALL', 'All Time'),
              ('TODAY', 'Today'),
              ('7D', '7D'),
              ('30D', '30D'),
            ])
              ChoiceChip(
                label: Text(entry.$2),
                selected: _rangeFilter == entry.$1,
                onSelected: (_) => setState(() => _rangeFilter = entry.$1),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          _buildEmptyState(
            context,
            Icons.analytics_outlined,
            'No futures performance data',
            'Executed futures trades in this window will populate stats here.',
          )
        else ...[
          // Performance Summary Card
          _buildCard(
            context,
            title: 'Performance Summary',
            icon: Icons.summarize_outlined,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatMoney(totalPnl, showBalances, signed: true),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: totalPnl >= 0 ? Colors.green : Colors.red,
                  ),
                ),
                Text(
                  'Net Realized P&L',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const Divider(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Executed',
                        '$executed',
                        Icons.swap_horiz,
                      ),
                    ),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Win Rate',
                        closedWithPnl > 0
                            ? '${winRate.toStringAsFixed(1)}%'
                            : '—',
                        Icons.track_changes,
                        valueColor: winRate >= 50 ? Colors.green : Colors.red,
                      ),
                    ),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Profit Factor',
                        closedWithPnl > 0
                            ? (profitFactor >= 99.9
                                ? '∞'
                                : profitFactor.toStringAsFixed(2))
                            : '—',
                        Icons.balance,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Wins / Losses',
                        '$wins / $losses',
                        Icons.stacked_bar_chart,
                      ),
                    ),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Avg P&L',
                        _formatMoney(avgPnl, showBalances, signed: true),
                        Icons.show_chart,
                        valueColor: avgPnl >= 0 ? Colors.green : Colors.red,
                      ),
                    ),
                    Expanded(
                      child: _buildStatTile(
                        context,
                        'Pending',
                        '${provider.pendingOrders.length}',
                        Icons.pending_actions,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Charts (P&L Trend + Win/Loss Breakdown)
          if (closedWithPnl > 0) ...[
            _buildChartsSection(
              context,
              filtered: filtered,
              wins: wins,
              losses: losses,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
          ],

          // Trade Breakdown Card
          _buildCard(
            context,
            title: 'Trade Breakdown',
            icon: Icons.pie_chart_outline,
            child: Column(
              children: [
                _buildBreakdownRow(context, 'BUY Orders', '$buys',
                    color: Colors.green),
                _buildBreakdownRow(context, 'SELL Orders', '$sells',
                    color: Colors.red),
                _buildBreakdownRow(context, 'Rejected', '$rejected',
                    color: rejected > 0 ? colorScheme.error : null),
                _buildBreakdownRow(
                  context,
                  'Paper / Live',
                  '$paperCount / $liveCount',
                ),
                _buildBreakdownRow(
                  context,
                  'Total Contracts',
                  '$totalContracts',
                ),
                _buildBreakdownRow(
                  context,
                  'Est. Notional',
                  _formatMoney(totalNotional, showBalances),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Best / Worst Trade Highlights
          if (bestTrade != null || worstTrade != null)
            _buildCard(
              context,
              title: 'Best & Worst Trades',
              icon: Icons.emoji_events_outlined,
              child: Column(
                children: [
                  if (bestTrade != null)
                    _buildHighlightRow(
                      context,
                      label: 'Best Trade',
                      trade: bestTrade,
                      pnl: bestPnl ?? 0.0,
                      color: Colors.green,
                      showBalances: showBalances,
                      defaultPaperMode: provider.config.paperTradingMode,
                    ),
                  if (bestTrade != null && worstTrade != null)
                    const Divider(height: 16),
                  if (worstTrade != null)
                    _buildHighlightRow(
                      context,
                      label: 'Worst Trade',
                      trade: worstTrade,
                      pnl: worstPnl ?? 0.0,
                      color: Colors.red,
                      showBalances: showBalances,
                      defaultPaperMode: provider.config.paperTradingMode,
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildHistoryTab(
    BuildContext context,
    FuturesAutoTradingProvider provider,
    bool showBalances,
  ) {
    final sorted = List<Map<String, dynamic>>.from(provider.autoTradeHistory)
      ..sort((a, b) {
        final tA = _parseDate(a['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final tB = _parseDate(b['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return tB.compareTo(tA);
      });
    final filtered = sorted.where((trade) {
      if (_historyFilter == 'ALL') return true;
      if (_historyFilter == 'REJECTED') return _isRejected(trade);
      return !_isRejected(trade) && _tradeAction(trade) == _historyFilter;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildLatestCycleDiagnosticsCard(context, provider),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final entry in [
              ('ALL', 'All (${sorted.length})'),
              (
                'BUY',
                'Buy (${sorted.where((t) => !_isRejected(t) && _tradeAction(t) == 'BUY').length})'
              ),
              (
                'SELL',
                'Sell (${sorted.where((t) => !_isRejected(t) && _tradeAction(t) == 'SELL').length})'
              ),
              (
                'REJECTED',
                'Rejected (${sorted.where((t) => _isRejected(t)).length})'
              ),
            ])
              ChoiceChip(
                label: Text(entry.$2),
                selected: _historyFilter == entry.$1,
                onSelected: (_) => setState(() => _historyFilter = entry.$1),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          _buildEmptyState(
            context,
            Icons.history,
            'No matching futures trades',
            'Adjust filters or execute a futures proposal to see history.',
          )
        else
          ...filtered.map(
            (trade) => FuturesPendingOrderCard(
              order: trade,
              defaultPaperMode: provider.config.paperTradingMode,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FuturesProposalDetailWidget(
                    order: trade,
                    userDocRef: null,
                    service: null,
                    isPending: false,
                    defaultPaperMode: provider.config.paperTradingMode,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLatestCycleDiagnosticsCard(
    BuildContext context,
    FuturesAutoTradingProvider provider,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final signals = provider.latestSignals.values.toList()
      ..sort((a, b) {
        final tA = _parseDate(a['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final tB = _parseDate(b['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return tB.compareTo(tA);
      });

    var approvedCount = 0;
    var rejectedCount = 0;
    var holdCount = 0;
    for (final sig in signals) {
      final status = (sig['status'] ?? '').toString().toLowerCase();
      final action = (sig['action'] ?? '').toString().toUpperCase();
      if (status == 'approved' && (action == 'BUY' || action == 'SELL')) {
        approvedCount++;
      } else if (status == 'rejected' || status == 'error') {
        rejectedCount++;
      } else {
        holdCount++;
      }
    }

    final statusColor = signals.isEmpty
        ? colorScheme.primary
        : approvedCount > 0
            ? Colors.green
            : rejectedCount > 0
                ? Colors.orange
                : colorScheme.primary;
    final statusLabel = signals.isEmpty
        ? 'No Signals'
        : approvedCount > 0
            ? 'Actionable'
            : 'No Action';
    final summaryText = signals.isEmpty
        ? 'Run a futures cycle to inspect signal diagnostics.'
        : '${signals.length} contract${signals.length == 1 ? '' : 's'} evaluated'
            ' • $approvedCount approved, $rejectedCount rejected'
            '${holdCount > 0 ? ', $holdCount hold' : ''}';

    return Card(
      key: const ValueKey('futures-history-latest-cycle-diagnostics-card'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: statusColor.withValues(alpha: 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(
            signals.isEmpty
                ? Icons.radar
                : approvedCount > 0
                    ? Icons.check_circle_outline
                    : Icons.info_outline,
            color: statusColor,
          ),
          title: Row(
            children: [
              const Expanded(
                child: Text(
                  'Latest Cycle Diagnostics',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          subtitle: Text(
            summaryText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: signals.isEmpty
              ? [
                  Text(
                    'No contract diagnostics recorded in this session yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.outline,
                    ),
                  ),
                ]
              : signals.map((sig) {
                  final label = (sig['contractLabel'] ??
                          sig['symbol'] ??
                          sig['contractId'] ??
                          'Contract')
                      .toString();
                  final proxy = sig['symbol']?.toString();
                  final status =
                      (sig['status'] ?? 'unknown').toString().toUpperCase();
                  final action = (sig['action'] ?? '').toString().toUpperCase();
                  final strength = sig['signalStrength'] as num?;
                  final reason = (sig['reason'] ?? '').toString().trim();
                  final interval = (sig['interval'] ?? '').toString();
                  final badgeColor = status == 'APPROVED'
                      ? (action == 'SELL' ? Colors.red : Colors.green)
                      : status == 'REJECTED' || status == 'ERROR'
                          ? Colors.orange
                          : colorScheme.outline;

                  return Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (proxy != null &&
                                      proxy.isNotEmpty &&
                                      proxy.toUpperCase() !=
                                          label.toUpperCase())
                                    Text(
                                      '→ $proxy',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  if (interval.isNotEmpty)
                                    Text(
                                      interval.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: colorScheme.outline,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: badgeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                action.isNotEmpty && status == 'APPROVED'
                                    ? action
                                    : status,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: badgeColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (strength != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            'Signal strength: ${strength.round()}/100',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (reason.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            reason,
                            style: TextStyle(
                              fontSize: 11,
                              fontStyle: FontStyle.italic,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }).toList(),
        ),
      ),
    );
  }

  Widget _buildChartsSection(
    BuildContext context, {
    required List<Map<String, dynamic>> filtered,
    required int wins,
    required int losses,
    required bool showBalances,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final chronological = List<Map<String, dynamic>>.from(filtered)
      ..sort((a, b) {
        final tA = _parseDate(a['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final tB = _parseDate(b['timestamp']) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return tA.compareTo(tB);
      });

    var running = 0.0;
    final pnlPoints = <({DateTime time, double pnl})>[];
    for (final trade in chronological) {
      if (_isRejected(trade)) continue;
      final dt = _parseDate(trade['timestamp']);
      if (dt == null) continue;
      running += _parseDouble(trade['pnl']);
      pnlPoints.add((time: dt.toLocal(), pnl: running));
    }

    final isPositive = running >= 0;
    final lineColor = isPositive ? Colors.green : Colors.red;

    return Column(
      children: [
        if (pnlPoints.length >= 2) ...[
          _buildCard(
            context,
            title: 'Cumulative P&L Trend',
            icon: Icons.show_chart,
            child: SizedBox(
              height: 170,
              child: showBalances
                  ? charts.TimeSeriesChart(
                      [
                        charts.Series<({DateTime time, double pnl}), DateTime>(
                          id: 'FuturesPnL',
                          colorFn: (_, __) =>
                              charts.ColorUtil.fromDartColor(lineColor),
                          domainFn: (pt, _) => pt.time,
                          measureFn: (pt, _) => pt.pnl,
                          data: pnlPoints,
                        ),
                      ],
                      animate: false,
                      dateTimeFactory: const charts.LocalDateTimeFactory(),
                    )
                  : Center(
                      child: Text(
                        'Hidden while balances are masked',
                        style: TextStyle(color: colorScheme.outline),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _buildCard(
          context,
          title: 'Win / Loss Distribution',
          icon: Icons.donut_large_outlined,
          child: SizedBox(
            height: 160,
            child: Row(
              children: [
                Expanded(
                  child: charts.PieChart<String>(
                    [
                      charts.Series<({String label, int count, Color color}),
                          String>(
                        id: 'WinLoss',
                        domainFn: (d, _) => d.label,
                        measureFn: (d, _) => d.count,
                        colorFn: (d, _) =>
                            charts.ColorUtil.fromDartColor(d.color),
                        data: [
                          if (wins > 0)
                            (label: 'Wins', count: wins, color: Colors.green),
                          if (losses > 0)
                            (label: 'Losses', count: losses, color: Colors.red),
                        ],
                      ),
                    ],
                    animate: false,
                    defaultRenderer: charts.ArcRendererConfig<String>(
                      arcWidth: 34,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('Wins: $wins',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text('Losses: $losses',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: colorScheme.primary),
              const SizedBox(width: 6),
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildStatTile(
    BuildContext context,
    String label,
    String value,
    IconData icon, {
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBreakdownRow(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightRow(
    BuildContext context, {
    required String label,
    required Map<String, dynamic> trade,
    required double pnl,
    required Color color,
    required bool showBalances,
    required bool defaultPaperMode,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FuturesProposalDetailWidget(
            order: trade,
            userDocRef: null,
            service: null,
            isPending: false,
            defaultPaperMode: defaultPaperMode,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${_tradeAction(trade)} ${_tradeSymbol(trade)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              _formatMoney(pnl, showBalances, signed: true),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right,
              size: 16,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: colorScheme.outline),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: colorScheme.outline),
          ),
        ],
      ),
    );
  }
}
