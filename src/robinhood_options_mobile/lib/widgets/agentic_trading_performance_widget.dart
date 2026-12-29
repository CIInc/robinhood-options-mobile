import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_defense_models.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/strategy_archetype.dart';
import 'package:robinhood_options_mobile/model/trade_lifecycle_event.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/options_yield_harvesting_service.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';
import 'package:robinhood_options_mobile/utils/analytics_utils.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/trade_execution_detail_sheet.dart';
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;

enum PerformanceViewMode { all, real, paper }

enum PerformanceTimeframe { allTime, today, sevenDays, thirtyDays }

/// Performance monitoring widget for agentic trading system
///
/// Displays:
/// - Trade history with timestamps and results
/// - Win/loss statistics with ratios
/// - P&L trends over time
/// - Success rate percentage
/// - Average profit per trade
/// - Best and worst trades
class AgenticTradingPerformanceWidget extends StatefulWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final IBrokerageService? service;
  final int initialTabIndex;

  const AgenticTradingPerformanceWidget({
    super.key,
    this.user,
    this.userDocRef,
    this.service,
    this.initialTabIndex = 0,
  });

  @override
  State<AgenticTradingPerformanceWidget> createState() =>
      _AgenticTradingPerformanceWidgetState();
}

class _AgenticTradingPerformanceWidgetState
    extends State<AgenticTradingPerformanceWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final DateFormat _dateFormat = DateFormat('MMM dd, yyyy HH:mm');
  final NumberFormat _currencyFormat = NumberFormat.currency(symbol: '\$');
  final NumberFormat _percentFormat =
      NumberFormat.decimalPercentPattern(decimalDigits: 1);
  PerformanceViewMode _viewMode = PerformanceViewMode.all;
  PerformanceTimeframe _timeframe = PerformanceTimeframe.allTime;

  bool _isShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context, listen: false).showBalances;
    } catch (_) {
      return true;
    }
  }

  String _formatSignedCurrency(double amount, bool showBalances) {
    if (!showBalances) return '••••';
    final formattedAbs = _currencyFormat.format(amount.abs());
    if (amount > 0) return '+$formattedAbs';
    if (amount < 0) return '-$formattedAbs';
    return formattedAbs;
  }

  Widget _buildCardHeader(
    IconData icon,
    String title,
    ColorScheme colorScheme, {
    Color? iconColor,
    VoidCallback? onInfo,
    Key? infoButtonKey,
  }) {
    final tint = iconColor ?? colorScheme.primary;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tint.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 18, color: tint),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        if (onInfo != null)
          IconButton(
            key: infoButtonKey,
            tooltip: 'About $title',
            onPressed: onInfo,
            icon: Icon(
              Icons.info_outline,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            visualDensity: VisualDensity.compact,
          ),
      ],
    );
  }

  void _showMetricHelpDialog(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<({String term, String meaning})> items,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(icon, size: 22, color: colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: items
                .map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.term,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.meaning,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int? _parseTimestamp(dynamic timestamp) {
    if (timestamp == null) return null;
    if (timestamp is int) return timestamp;
    if (timestamp is String) {
      final dt = DateTime.tryParse(timestamp);
      return dt?.millisecondsSinceEpoch;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Auto-Trade Performance'),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          labelColor: colorScheme.primary,
          unselectedLabelColor: colorScheme.onSurface.withValues(alpha: 0.6),
          indicatorColor: colorScheme.primary,
          tabs: const [
            Tab(icon: Icon(Icons.analytics), text: 'Stats'),
            Tab(icon: Icon(Icons.history), text: 'History'),
          ],
        ),
      ),
      body: Selector<
          AgenticTradingProvider,
          ({
            int autoTradeCount,
            Object? firstAutoTradeTs,
            int signalHistoryCount,
            Map<String, dynamic>? lastResult,
          })>(
        selector: (_, provider) => (
          autoTradeCount: provider.autoTradeHistory.length,
          firstAutoTradeTs: provider.autoTradeHistory.isNotEmpty
              ? provider.autoTradeHistory.first['timestamp']
              : null,
          signalHistoryCount: provider.signalProcessingHistory.length,
          lastResult: provider.lastAutoTradeResult,
        ),
        builder: (context, _, child) {
          final provider =
              Provider.of<AgenticTradingProvider>(context, listen: false);
          return TabBarView(
            controller: _tabController,
            children: [
              _buildStatsTab(context, provider, colorScheme),
              _buildHistoryTab(context, provider, colorScheme),
            ],
          );
        },
      ),
    );
  }

  List<Map<String, dynamic>> _normalizedAutoTradeHistory(
      AgenticTradingProvider provider) {
    final allHistory = provider.autoTradeHistory
        .map((t) => AgenticTradingProvider.withDerivedProfitLoss(
            Map<String, dynamic>.from(t)))
        .toList();
    allHistory.sort((a, b) {
      final timeA = _parseTimestamp(a['timestamp']) ?? 0;
      final timeB = _parseTimestamp(b['timestamp']) ?? 0;
      return timeB.compareTo(timeA);
    });
    return allHistory;
  }

  Widget _buildStatsTab(
    BuildContext context,
    AgenticTradingProvider provider,
    ColorScheme colorScheme,
  ) {
    final allHistory = _normalizedAutoTradeHistory(provider);

    final history = _filterHistory(allHistory);
    final stats = allHistory.isNotEmpty ? _calculateStatistics(history) : null;
    final showBalances = _isShowBalances(context);

    return RefreshIndicator(
      onRefresh: () async {
        setState(() {});
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (allHistory.isEmpty) ...[
            _buildYieldHarvestingStatusCard(
              context,
              provider,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
            Padding(
                padding: const EdgeInsets.only(top: 32),
                child: _buildEmptyState(
                  'No trade history yet',
                  'Auto-trades will appear here once executed',
                  Icons.show_chart,
                  colorScheme,
                )),
          ] else ...[
            _buildFilterChips(allHistory, colorScheme),
            const SizedBox(height: 12),
            _buildPerformanceSummaryCard(
              stats!,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
            _buildExecutionDriftCard(provider, colorScheme),
            const SizedBox(height: 12),
            _buildYieldHarvestingStatusCard(
              context,
              provider,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
            _buildPnLTrendChart(history, colorScheme),
            const SizedBox(height: 12),
            _buildWinLossPieChart(stats, colorScheme),
            const SizedBox(height: 12),
            _buildSectionTitle('Execution & Risk', colorScheme),
            _buildTradeBreakdownCard(stats, colorScheme),
            const SizedBox(height: 12),
            _buildDailyVolumeChart(history, colorScheme),
            const SizedBox(height: 12),
            _buildBestWorstCard(stats, colorScheme, showBalances: showBalances),
            const SizedBox(height: 12),
            _buildAdvancedAnalyticsCard(
              stats,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
            _buildRiskMetricsCard(
              stats,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
            _buildSectionTitle('Signal & Symbol Attribution', colorScheme),
            _buildTimeOfDayCard(stats, colorScheme),
            const SizedBox(height: 12),
            _buildIndicatorComboCard(stats, colorScheme),
            const SizedBox(height: 12),
            _buildSignalStrengthCard(stats, colorScheme),
            const SizedBox(height: 12),
            _buildSignalPerformanceCard(stats, colorScheme),
            const SizedBox(height: 12),
            _buildSymbolPerformanceCard(stats, colorScheme),
          ]
        ],
      ),
    );
  }

  Widget _buildHistoryTab(
    BuildContext context,
    AgenticTradingProvider provider,
    ColorScheme colorScheme,
  ) {
    final allHistory = _normalizedAutoTradeHistory(provider);
    final history = _filterHistory(allHistory);
    final hasCycleDiagnostics = provider.lastAutoTradeResult != null ||
        provider.signalProcessingHistory.isNotEmpty;
    final showFilterRow = allHistory.isNotEmpty;
    final headerCount = (showFilterRow ? 1 : 0) + (hasCycleDiagnostics ? 1 : 0);

    if (history.isEmpty && !hasCycleDiagnostics && !showFilterRow) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.history,
                size: 80,
                color: colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                'No trade history',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Executed trades will be listed here',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: history.length + headerCount,
      itemBuilder: (context, index) {
        if (showFilterRow && index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _buildFilterChips(allHistory, colorScheme),
          );
        }
        final diagIndex = showFilterRow ? 1 : 0;
        if (hasCycleDiagnostics && index == diagIndex) {
          return Column(
            children: [
              _buildLatestCycleDiagnosticsCard(
                context,
                provider,
                colorScheme,
              ),
              if (history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(
                        Icons.history,
                        size: 56,
                        color: colorScheme.onSurface.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        allHistory.isEmpty
                            ? 'No executed trades yet'
                            : 'No executed trades for the selected filter',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        }
        final tradeIndex = index - headerCount;
        final trade = history[tradeIndex];
        return _buildTradeCard(trade, colorScheme);
      },
    );
  }

  Widget _buildLatestCycleDiagnosticsCard(
    BuildContext context,
    AgenticTradingProvider provider,
    ColorScheme colorScheme,
  ) {
    final result = provider.lastAutoTradeResult;
    final isSuccess = result?['success'] == true;
    final message =
        result?['message']?.toString() ?? 'Recent signal evaluation history';
    final lowerMsg = message.toLowerCase();
    final isMarketClosed = lowerMsg.contains('market is closed');
    final isPausedOrSkipped = !isSuccess &&
        !isMarketClosed &&
        (lowerMsg.contains('no trades executed') ||
            lowerMsg.contains('no buy signals') ||
            lowerMsg.contains('no signals') ||
            lowerMsg.contains('cooldown') ||
            lowerMsg.contains('disabled') ||
            lowerMsg.contains('daily trade limit'));

    DateTime? executionTime;
    final ts = result?['timestamp'];
    if (ts is String) {
      executionTime = DateTime.tryParse(ts);
    } else if (ts is int) {
      executionTime = DateTime.fromMillisecondsSinceEpoch(ts);
    }

    final rawSignals = result?['processedSignals'] is List &&
            (result!['processedSignals'] as List).isNotEmpty
        ? (result['processedSignals'] as List)
        : provider.signalProcessingHistory.take(20).toList();

    final statusColor = result == null
        ? colorScheme.primary
        : isSuccess
            ? Colors.green
            : isMarketClosed
                ? colorScheme.primary
                : (isPausedOrSkipped ? Colors.orange : colorScheme.error);
    final statusLabel = result == null
        ? 'Signal Log'
        : isSuccess
            ? 'Success'
            : isMarketClosed
                ? 'Market Closed'
                : (isPausedOrSkipped ? 'No Action' : 'Failed');

    return Card(
      key: const ValueKey('history-latest-cycle-diagnostics-card'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: statusColor.withValues(alpha: 0.3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(
          result == null
              ? Icons.radar
              : isSuccess
                  ? Icons.check_circle_outline
                  : isMarketClosed
                      ? Icons.schedule
                      : (isPausedOrSkipped
                          ? Icons.info_outline
                          : Icons.error_outline),
          color: statusColor,
        ),
        title: Row(
          children: [
            const Expanded(
              child: Text(
                'Latest Cycle Diagnostics',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          executionTime != null
              ? '${_dateFormat.format(executionTime)} • $message'
              : message,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        children: [
          if (rawSignals.isEmpty)
            Text(
              'No evaluated signals recorded in this cycle.',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...rawSignals.map((s) {
              final signalMap =
                  s is Map ? Map<String, dynamic>.from(s) : <String, dynamic>{};
              final symbol = signalMap['symbol']?.toString() ?? 'Unknown';
              final status = signalMap['processedStatus']?.toString();
              final isAccepted = status == 'Accepted';
              final isRetrying = status == 'Retry';
              final rejectionReason = signalMap['rejectionReason']?.toString();
              final price = (signalMap['currentPrice'] as num?)?.toDouble();
              final badgeColor = isAccepted
                  ? Colors.green
                  : isRetrying
                      ? Colors.orange
                      : colorScheme.error;

              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isAccepted
                          ? Icons.check_circle
                          : isRetrying
                              ? Icons.schedule
                              : Icons.cancel,
                      size: 16,
                      color: badgeColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            price != null
                                ? '$symbol • ${_currencyFormat.format(price)}'
                                : symbol,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (rejectionReason != null &&
                              rejectionReason.isNotEmpty)
                            Text(
                              rejectionReason,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _filterHistory(
      List<Map<String, dynamic>> history) {
    Iterable<Map<String, dynamic>> filtered = history;
    if (_viewMode == PerformanceViewMode.paper) {
      filtered = filtered.where((t) => t['paperMode'] == true);
    } else if (_viewMode == PerformanceViewMode.real) {
      filtered = filtered.where((t) => t['paperMode'] != true);
    }

    if (_timeframe != PerformanceTimeframe.allTime) {
      final now = DateTime.now();
      final cutoff = switch (_timeframe) {
        PerformanceTimeframe.today => DateTime(now.year, now.month, now.day),
        PerformanceTimeframe.sevenDays => now.subtract(const Duration(days: 7)),
        PerformanceTimeframe.thirtyDays =>
          now.subtract(const Duration(days: 30)),
        PerformanceTimeframe.allTime => DateTime.fromMillisecondsSinceEpoch(0),
      };
      final cutoffMs = cutoff.millisecondsSinceEpoch;
      filtered = filtered.where((t) {
        final ts = _parseTimestamp(t['timestamp']);
        return ts != null && ts >= cutoffMs;
      });
    }
    return filtered.toList();
  }

  Widget _buildFilterChips(
    List<Map<String, dynamic>> allHistory,
    ColorScheme colorScheme,
  ) {
    final paperCount = allHistory.where((t) => t['paperMode'] == true).length;
    final realCount = allHistory.where((t) => t['paperMode'] != true).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: Text('All Trades (${allHistory.length})'),
                selected: _viewMode == PerformanceViewMode.all,
                onSelected: (selected) {
                  if (selected) {
                    setState(() => _viewMode = PerformanceViewMode.all);
                  }
                },
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.description,
                        size: 16,
                        color: _viewMode == PerformanceViewMode.paper
                            ? colorScheme.onPrimary
                            : Colors.blue),
                    const SizedBox(width: 4),
                    Text('Paper ($paperCount)'),
                  ],
                ),
                selected: _viewMode == PerformanceViewMode.paper,
                onSelected: (selected) {
                  setState(() => _viewMode = PerformanceViewMode.paper);
                },
                checkmarkColor: colorScheme.onPrimary,
                selectedColor: Colors.blue,
                labelStyle: TextStyle(
                  color: _viewMode == PerformanceViewMode.paper
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.attach_money,
                        size: 16,
                        color: _viewMode == PerformanceViewMode.real
                            ? colorScheme.onPrimary
                            : Colors.green),
                    const SizedBox(width: 4),
                    Text('Real ($realCount)'),
                  ],
                ),
                selected: _viewMode == PerformanceViewMode.real,
                onSelected: (selected) {
                  setState(() => _viewMode = PerformanceViewMode.real);
                },
                checkmarkColor: colorScheme.onPrimary,
                selectedColor: Colors.green,
                labelStyle: TextStyle(
                  color: _viewMode == PerformanceViewMode.real
                      ? colorScheme.onPrimary
                      : colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const [
                (PerformanceTimeframe.allTime, 'All Time'),
                (PerformanceTimeframe.today, 'Today'),
                (PerformanceTimeframe.sevenDays, '7D'),
                (PerformanceTimeframe.thirtyDays, '30D'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: ValueKey('perf-timeframe-${entry.$1.name}'),
                    label: Text(entry.$2),
                    visualDensity: VisualDensity.compact,
                    selected: _timeframe == entry.$1,
                    onSelected: (_) => setState(() => _timeframe = entry.$1),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    String title,
    String subtitle,
    IconData icon,
    ColorScheme colorScheme,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 80,
            color: colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: colorScheme.onSurface.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildYieldHarvestingStatusCard(
    BuildContext context,
    AgenticTradingProvider provider,
    ColorScheme colorScheme, {
    required bool showBalances,
  }) {
    final isPaper = provider.config.paperTradingMode;
    List<InstrumentPosition> equityPositions = const [];
    List<OptionAggregatePosition> optionPositions = const [];
    double availableCash = 0.0;

    if (isPaper) {
      try {
        final paperStore =
            Provider.of<PaperTradingStore>(context, listen: false);
        equityPositions = paperStore.positions;
        optionPositions = paperStore.optionPositions;
        availableCash = paperStore.cashBalance;
      } catch (_) {
        try {
          equityPositions =
              Provider.of<InstrumentPositionStore>(context, listen: false)
                  .items;
        } catch (_) {}
        try {
          optionPositions =
              Provider.of<OptionPositionStore>(context, listen: false).items;
        } catch (_) {}
      }
    } else {
      try {
        equityPositions =
            Provider.of<InstrumentPositionStore>(context, listen: false).items;
      } catch (_) {}
      try {
        final accounts =
            Provider.of<AccountStore>(context, listen: false).items;
        if (accounts.isNotEmpty) {
          availableCash = accounts.first.buyingPower ?? 0.0;
        }
      } catch (_) {}
      try {
        optionPositions =
            Provider.of<OptionPositionStore>(context, listen: false).items;
      } catch (_) {}
    }

    final coveredEligible = equityPositions
        .where((p) => (p.quantity ?? 0) >= 100)
        .map((p) => p.instrumentObj?.symbol ?? '')
        .where((s) => s.isNotEmpty)
        .toSet();
    final triggers =
        OptionsYieldHarvestingService.evaluateDefensiveRollTriggers(
      optionPositions: optionPositions,
    );
    final rollCount = triggers.where((t) => t.requiresRoll).length;
    final config = provider.config;

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildCardHeader(
                  Icons.auto_graph_rounded,
                  'Options Yield Harvesting',
                  colorScheme,
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await provider.evaluateYieldHarvestingOpportunities(
                    equityPositions: equityPositions,
                    optionPositions: optionPositions,
                    availableCash: availableCash,
                  );
                  if (!context.mounted) return;
                  _showYieldCandidatesSheet(
                    context,
                    provider,
                    coveredEligible: coveredEligible,
                    availableCash: availableCash,
                    showBalances: showBalances,
                  );
                },
                icon: const Icon(Icons.radar_rounded, size: 16),
                label: const Text('Scan Yield'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (isPaper)
                const Chip(
                  label: Text('Paper Mode', style: TextStyle(fontSize: 11)),
                  visualDensity: VisualDensity.compact,
                ),
              Chip(
                label: Text(
                  config.coveredCallHarvestingEnabled
                      ? 'Covered Calls: ON'
                      : 'Covered Calls: OFF',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(
                  config.cashSecuredPutHarvestingEnabled
                      ? 'CSPs: ON'
                      : 'CSPs: OFF',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(
                  'Min ${config.yieldMinAnnualizedPercent.toStringAsFixed(0)}% Ann.',
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '100+ Share Lots: ${coveredEligible.isEmpty ? "None" : coveredEligible.join(", ")} · '
            'Active Short Legs: ${triggers.length}'
            '${rollCount > 0 ? " ($rollCount roll alert${rollCount == 1 ? "" : "s"})" : ""}',
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          if (triggers.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...triggers.take(3).map(
                  (t) => InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: t.requiresRoll
                        ? () => _showYieldDefensePlaybookSheet(
                              context,
                              t,
                              optionPositions,
                              availableCash: availableCash,
                              showBalances: showBalances,
                            )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            t.requiresRoll
                                ? Icons.warning_amber_rounded
                                : Icons.check_circle_outline,
                            size: 16,
                            color:
                                t.requiresRoll ? Colors.orange : Colors.green,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              showBalances
                                  ? '${t.symbol} · ${t.reason}'
                                  : '${t.symbol} · ••••',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (t.requiresRoll)
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  void _showYieldCandidatesSheet(
    BuildContext context,
    AgenticTradingProvider provider, {
    required Set<String> coveredEligible,
    required double availableCash,
    required bool showBalances,
  }) {
    final candidates = provider.yieldCandidates;
    final triggers = provider.yieldDefenseTriggers;
    final currency = NumberFormat.simpleCurrency();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Yield Harvesting Scan',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '100+ Share Lots: ${coveredEligible.isEmpty ? "None" : coveredEligible.join(", ")} · '
                  'CSP Cash: ${showBalances ? currency.format(availableCash) : "••••"}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (candidates.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'No cached option chains matched your active delta '
                      '(${provider.config.yieldTargetDeltaMin.toStringAsFixed(2)}–'
                      '${provider.config.yieldTargetDeltaMax.toStringAsFixed(2)}), '
                      'DTE (${provider.config.yieldMinDte}–'
                      '${provider.config.yieldMaxDte}d), and '
                      '${provider.config.yieldMinAnnualizedPercent.toStringAsFixed(0)}% '
                      'annualized yield filters. Run an Auto-Trading cycle or '
                      'open a symbol option chain to populate quotes.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final c = candidates[idx];
                        final stratLabel =
                            c.strategy == YieldStrategyType.coveredCall
                                ? 'Covered Call'
                                : 'Cash-Secured Put';
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${c.symbol} · $stratLabel @ '
                            '${showBalances ? currency.format(c.strike) : "••••"}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${c.dte}d DTE · Δ ${c.delta.toStringAsFixed(2)} · '
                            'Credit ${showBalances ? currency.format(c.totalPremium) : "••••"}',
                          ),
                          trailing: Text(
                            '${c.annualizedYieldPercent.toStringAsFixed(1)}% ann.',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (triggers.any((t) => t.requiresRoll)) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Active Roll Alerts (${triggers.where((t) => t.requiresRoll).length})',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  ...triggers.where((t) => t.requiresRoll).take(3).map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '• ${t.symbol}: ${showBalances ? t.reason : "••••"}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showYieldDefensePlaybookSheet(
    BuildContext context,
    YieldDefenseTrigger trigger,
    List<OptionAggregatePosition> optionPositions, {
    required double availableCash,
    required bool showBalances,
  }) {
    OptionAggregatePosition? matchedPos;
    for (final pos in optionPositions) {
      if ((pos.symbol).toUpperCase() == trigger.symbol.toUpperCase()) {
        matchedPos = pos;
        break;
      }
    }
    final OptionDefensePlaybook? playbook =
        (matchedPos != null && matchedPos.optionInstrument != null)
            ? OptionDefensePlaybook.analyze(
                position: matchedPos,
                optionInstrument: matchedPos.optionInstrument!,
                availableBuyingPower: availableCash,
              )
            : null;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${trigger.symbol} Defensive Roll Playbook',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  showBalances
                      ? trigger.reason
                      : 'Roll alert active (balances masked)',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.orange.shade700,
                  ),
                ),
                const SizedBox(height: 12),
                if (playbook != null) ...[
                  Text(
                    playbook.threat.statusTitle,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    playbook.threat.statusDescription,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  ...playbook.actions.take(3).map(
                        (action) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.shield_outlined, size: 18),
                          title: Text(action.title),
                          subtitle: Text(
                            action.rationale,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                ] else
                  Text(
                    'Recommended Action: Roll Up & Out for net credit to '
                    '21–45 DTE (0.20–0.30 |Δ|) or buy to close to avoid '
                    'early assignment.',
                    style: theme.textTheme.bodyMedium,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExecutionDriftCard(
    AgenticTradingProvider provider,
    ColorScheme colorScheme,
  ) {
    final templateId = provider.config.tradeStrategyTemplateId;
    final archetype = StrategyArchetypes.curated.firstWhere(
      (a) => a.id == templateId,
      orElse: () => StrategyArchetypes.conservativeCore,
    );
    final baseline = DriftBaselineMetrics.fromArchetype(archetype);
    final isPaper = provider.config.paperTradingMode;
    final realized = StrategyDriftMonitorService.computeRealizedMetrics(
      provider.autoTradeHistory,
      paperMode: isPaper,
    );
    final drift = StrategyDriftMonitorService.evaluateDrift(realized, baseline);
    final readiness = StrategyDriftMonitorService.evaluatePromotionReadiness(
      provider.autoTradeHistory,
    );
    final statusColor = drift.isDrifting
        ? Colors.red
        : drift.statusLabel == 'Watch'
            ? Colors.orange
            : Colors.green;

    return AnalyticsStyleCard(
      padding: const EdgeInsets.all(16),
      child: Semantics(
        label:
            'Execution Drift and Promotion Readiness: ${drift.statusLabel}. Paper readiness ${readiness.passedCount} of 4 gates.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  'Backtest vs. Execution Drift',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    drift.statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Baseline: ${baseline.label} • ${isPaper ? 'Paper' : 'Live'} (${realized.completedTrades} ${realized.completedTrades == 1 ? 'trade' : 'trades'})',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildDriftMetricTile(
                    'Win Rate',
                    '${realized.winRatePercent.toStringAsFixed(1)}%',
                    'vs ${baseline.winRatePercent.toStringAsFixed(0)}%',
                    colorScheme,
                  ),
                ),
                Expanded(
                  child: _buildDriftMetricTile(
                    'Profit Factor',
                    realized.profitFactor.toStringAsFixed(2),
                    'vs ${baseline.profitFactor.toStringAsFixed(2)}',
                    colorScheme,
                  ),
                ),
                Expanded(
                  child: _buildDriftMetricTile(
                    'Drawdown',
                    '${realized.maxDrawdownPercent.toStringAsFixed(1)}%',
                    'vs ${baseline.maxDrawdownPercent.toStringAsFixed(1)}%',
                    colorScheme,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Live Promotion Readiness: ${readiness.passedCount}/4 gates passed',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: readiness.isReady
                    ? Colors.green
                    : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriftMetricTile(
    String label,
    String value,
    String baselineText,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
        Text(
          baselineText,
          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildPerformanceSummaryCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme, {
    bool showBalances = true,
  }) {
    final theme = Theme.of(context);
    final totalPnL = stats['totalPnL'] as double;
    final avgPnL = stats['avgPnL'] as double;
    final totalTrades = stats['totalTrades'] as int? ?? 0;
    final wins = stats['wins'] as int? ?? 0;
    final losses = stats['losses'] as int? ?? 0;
    final closedCount = wins + losses;
    final winRate = (stats['successRate'] as num?)?.toDouble() ?? 0.0;
    final profitFactor = (stats['profitFactor'] as num?)?.toDouble() ?? 0.0;
    final pnlColor = totalPnL >= 0 ? Colors.green : Colors.red;
    final avgColor = avgPnL >= 0 ? Colors.green : Colors.red;
    final pendingCount = Provider.of<AgenticTradingProvider>(
      context,
      listen: false,
    ).pendingOrders.length;

    return Container(
      key: const ValueKey('performance-summary-hero-card'),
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
              Icon(
                Icons.summarize_outlined,
                size: 17,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Performance Summary',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('perf-summary-info-btn'),
                icon: Icon(
                  Icons.info_outline,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => _showMetricHelpDialog(
                  context,
                  title: 'Performance Summary',
                  icon: Icons.insights,
                  items: const [
                    (
                      term: 'Net Realized P&L & Avg',
                      meaning:
                          'Total profit or loss from closed auto-trades in the selected filter, plus the average P&L per closed trade.',
                    ),
                    (
                      term: 'Trades vs. Wins / Losses',
                      meaning:
                          'Trades includes both BUY entries and SELL exits. Only closed exits with realized P&L are counted in Wins and Losses.',
                    ),
                    (
                      term: 'Win Rate',
                      meaning:
                          'Percentage of closed trades that ended in profit: Wins / (Wins + Losses). Open positions are not counted as losses.',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _formatSignedCurrency(totalPnL, showBalances),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: pnlColor,
              ),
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
                child: _buildCompactStatTile(
                  context,
                  'Trades',
                  '$totalTrades',
                  Icons.swap_horiz,
                ),
              ),
              Expanded(
                child: _buildCompactStatTile(
                  context,
                  'Win Rate',
                  closedCount > 0 ? _percentFormat.format(winRate) : '—',
                  Icons.track_changes,
                  valueColor: winRate >= 0.5 ? Colors.green : Colors.red,
                ),
              ),
              Expanded(
                child: _buildCompactStatTile(
                  context,
                  'Profit Factor',
                  closedCount > 0
                      ? (profitFactor >= 99.9 || profitFactor.isInfinite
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
                child: _buildCompactStatTile(
                  context,
                  'Wins / Losses',
                  '$wins / $losses',
                  Icons.stacked_bar_chart,
                ),
              ),
              Expanded(
                child: _buildCompactStatTile(
                  context,
                  'Avg P&L',
                  _formatSignedCurrency(avgPnL, showBalances),
                  Icons.show_chart,
                  valueColor: avgColor,
                ),
              ),
              Expanded(
                child: _buildCompactStatTile(
                  context,
                  'Pending',
                  '$pendingCount',
                  Icons.pending_actions,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactStatTile(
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

  Widget _buildTradeBreakdownCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    return AnalyticsStyleCard(
      child: Column(
        children: [
          _buildCardHeader(
            Icons.category,
            'Trade Breakdown',
            colorScheme,
          ),
          const SizedBox(height: 16),
          _buildBreakdownRow(
            'Entry Trades',
            stats['entryTrades'],
            Icons.login,
            Colors.blue,
          ),
          const SizedBox(height: 12),
          _buildBreakdownRow(
            'TP Exits',
            stats['takeProfitExits'],
            Icons.check_circle,
            Colors.green,
          ),
          const SizedBox(height: 12),
          _buildBreakdownRow(
            'SL Exits',
            stats['stopLossExits'],
            Icons.cancel,
            Colors.red,
          ),
        ],
      ),
    );
  }

  Widget _buildBestWorstCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme, {
    bool showBalances = true,
  }) {
    final bestTrade = stats['bestTrade'] as Map<String, dynamic>?;
    final worstTrade = stats['worstTrade'] as Map<String, dynamic>?;

    return AnalyticsStyleCard(
      child: Column(
        children: [
          _buildCardHeader(
            Icons.star,
            'Best & Worst Trades',
            colorScheme,
          ),
          const SizedBox(height: 16),
          if (bestTrade != null) ...[
            _buildTradeHighlight(
              'Best Trade',
              bestTrade,
              Icons.emoji_events,
              Colors.green,
              colorScheme,
              showBalances: showBalances,
            ),
            const SizedBox(height: 12),
          ],
          if (worstTrade != null) ...[
            _buildTradeHighlight(
              'Worst Trade',
              worstTrade,
              Icons.warning,
              Colors.red,
              colorScheme,
              showBalances: showBalances,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreakdownRow(
    String label,
    int count,
    IconData icon,
    Color color,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 12),
            Text(
              label,
              style: const TextStyle(fontSize: 15),
            ),
          ],
        ),
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildTradeHighlight(
    String title,
    Map<String, dynamic> trade,
    IconData icon,
    Color color,
    ColorScheme colorScheme, {
    bool showBalances = true,
  }) {
    final symbol = trade['symbol'] as String? ?? 'N/A';
    final pnl = (trade['profitLoss'] as num?)?.toDouble() ?? 0.0;
    final timestamp = _parseTimestamp(trade['timestamp']);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  symbol,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (timestamp != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    _dateFormat
                        .format(DateTime.fromMillisecondsSinceEpoch(timestamp)),
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Text(
            _formatSignedCurrency(pnl, showBalances),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTradeCard(Map<String, dynamic> trade, ColorScheme colorScheme) {
    final symbol = trade['symbol'] as String? ?? 'N/A';
    final action = trade['action'] as String? ?? 'N/A';
    final quantity = trade['quantity'] as num? ?? 0;
    final price =
        ((trade['price'] ?? trade['exitPrice'] ?? trade['entryPrice']) as num?)
                ?.toDouble() ??
            0.0;
    final timestamp = _parseTimestamp(trade['timestamp']);
    final success = trade['success'] as bool? ?? false;
    final reason = trade['reason'] as String?;
    final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
    final isPaper = trade['paperMode'] as bool? ?? false;
    final isManual = trade['isManual'] as bool? ?? false;
    final slippageBps = (trade['slippageBps'] as num?)?.toDouble() ??
        TradeLifecycleAudit.calculateSlippageBps(
          action: action,
          signalPrice: (trade['signalPrice'] as num?)?.toDouble(),
          fillPrice: price,
        );

    final isExit = action == 'SELL' &&
        reason != null &&
        (reason.contains('Take Profit') || reason.contains('Stop Loss'));
    final isTakeProfit = reason?.contains('Take Profit') ?? false;

    Color actionColor;
    IconData actionIcon;
    if (isExit) {
      actionColor = isTakeProfit ? Colors.green : Colors.red;
      actionIcon = isTakeProfit ? Icons.trending_up : Icons.trending_down;
    } else {
      actionColor = action == 'BUY' ? Colors.blue : Colors.orange;
      actionIcon = action == 'BUY' ? Icons.shopping_cart : Icons.sell;
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _showTradeDetails(trade, colorScheme),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: actionColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(actionIcon, color: actionColor, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              symbol,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (isManual)
                              Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                      color:
                                          Colors.amber.withValues(alpha: 0.5)),
                                ),
                                child: const Text(
                                  'MANUAL',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber,
                                  ),
                                ),
                              ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: actionColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                action,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: actionColor,
                                ),
                              ),
                            ),
                            if (isPaper) ...[
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blue,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Text(
                                  'PAPER',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isShowBalances(context)
                              ? '$quantity ${quantity == 1 ? 'share' : 'shares'} @ ${_currencyFormat.format(price)}'
                              : '$quantity ${quantity == 1 ? 'share' : 'shares'} @ ••••',
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (profitLoss != null)
                    Builder(
                      builder: (context) {
                        final isNeutral = profitLoss.abs() < 0.005;
                        final pnlColor = isNeutral
                            ? Theme.of(context).colorScheme.outline
                            : (profitLoss > 0 ? Colors.green : Colors.red);
                        final pnlLabel = isNeutral
                            ? 'Break-even'
                            : (profitLoss > 0 ? 'Profit' : 'Loss');
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              _formatSignedCurrency(
                                  profitLoss, _isShowBalances(context)),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: pnlColor,
                              ),
                            ),
                            Text(
                              pnlLabel,
                              style: TextStyle(
                                fontSize: 11,
                                color: pnlColor.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        );
                      },
                    )
                  else
                    Icon(
                      success ? Icons.check_circle : Icons.error,
                      color: success ? Colors.green : Colors.red,
                    ),
                ],
              ),
              if (reason != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          reason,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurface.withValues(alpha: 0.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (timestamp != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _dateFormat.format(
                          DateTime.fromMillisecondsSinceEpoch(timestamp),
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                    if (slippageBps != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (slippageBps <= 0.05
                                  ? Colors.green
                                  : slippageBps <= 15.0
                                      ? Colors.amber.shade800
                                      : colorScheme.error)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          TradeLifecycleAudit.formatSlippageBps(slippageBps),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: slippageBps <= 0.05
                                ? Colors.green
                                : slippageBps <= 15.0
                                    ? Colors.amber.shade800
                                    : colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Icon(
                      Icons.timeline,
                      size: 14,
                      color: colorScheme.primary.withValues(alpha: 0.7),
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Audit',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.primary.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPnLTrendChart(
    List<Map<String, dynamic>> history,
    ColorScheme colorScheme,
  ) {
    final data = <PnLData>[];
    double cumulativePnL = 0.0;

    for (final trade in history.reversed) {
      final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
      if (profitLoss != null) {
        cumulativePnL += profitLoss;
        final timestamp = _parseTimestamp(trade['timestamp']);
        if (timestamp != null) {
          data.add(PnLData(
            DateTime.fromMillisecondsSinceEpoch(timestamp),
            cumulativePnL,
          ));
        }
      }
    }

    if (data.isEmpty) {
      return const SizedBox.shrink();
    }

    final series = [
      charts.Series<PnLData, DateTime>(
        id: 'PnL',
        data: data,
        domainFn: (PnLData pnl, _) => pnl.timestamp,
        measureFn: (PnLData pnl, _) => pnl.amount,
        colorFn: (_, __) => charts.ColorUtil.fromDartColor(
          cumulativePnL.abs() < 0.005
              ? Theme.of(context).colorScheme.outline
              : (cumulativePnL > 0 ? Colors.green : Colors.red),
        ),
      ),
    ];

    final showBalances = _isShowBalances(context);
    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.show_chart,
            'Cumulative P&L Trend',
            colorScheme,
          ),
          const SizedBox(height: 16),
          if (!showBalances)
            Container(
              height: 120,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Chart hidden while balances are masked',
                style: TextStyle(
                  fontSize: 13,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            SizedBox(
              height: 200,
              child: charts.TimeSeriesChart(
                series,
                animate: true,
                dateTimeFactory: const charts.LocalDateTimeFactory(),
                primaryMeasureAxis: charts.NumericAxisSpec(
                  tickFormatterSpec:
                      charts.BasicNumericTickFormatterSpec.fromNumberFormat(
                    NumberFormat.compactSimpleCurrency(),
                  ),
                  tickProviderSpec: const charts.BasicNumericTickProviderSpec(
                    desiredTickCount: 5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWinLossPieChart(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final wins = stats['wins'] as int;
    final losses = stats['losses'] as int;

    if (wins == 0 && losses == 0) {
      return const SizedBox.shrink();
    }

    final data = [
      PieData('Wins', wins, Colors.green),
      PieData('Losses', losses, Colors.red),
    ];

    final series = [
      charts.Series<PieData, String>(
        id: 'WinLoss',
        data: data,
        domainFn: (PieData pie, _) => pie.label,
        measureFn: (PieData pie, _) => pie.value,
        colorFn: (PieData pie, _) => charts.ColorUtil.fromDartColor(pie.color),
        labelAccessorFn: (PieData pie, _) => '${pie.label}: ${pie.value}',
      ),
    ];

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.pie_chart,
            'Win/Loss Distribution',
            colorScheme,
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: charts.PieChart<String>(
              series,
              animate: true,
              defaultRenderer: charts.ArcRendererConfig(
                arcWidth: 60,
                arcRendererDecorators: [
                  charts.ArcLabelDecorator(
                    labelPosition: charts.ArcLabelPosition.auto,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyVolumeChart(
    List<Map<String, dynamic>> history,
    ColorScheme colorScheme,
  ) {
    final dailyCounts = <DateTime, int>{};

    for (final trade in history) {
      final timestamp = _parseTimestamp(trade['timestamp']);
      if (timestamp != null) {
        final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
        final day = DateTime(date.year, date.month, date.day);
        dailyCounts[day] = (dailyCounts[day] ?? 0) + 1;
      }
    }

    if (dailyCounts.isEmpty) {
      return const SizedBox.shrink();
    }

    final data = dailyCounts.entries
        .map((e) => VolumeData(e.key, e.value))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    final series = [
      charts.Series<VolumeData, DateTime>(
        id: 'Volume',
        data: data,
        domainFn: (VolumeData vol, _) => vol.date,
        measureFn: (VolumeData vol, _) => vol.count,
        colorFn: (_, __) => charts.ColorUtil.fromDartColor(colorScheme.primary),
      ),
    ];

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.bar_chart,
            'Daily Trade Volume',
            colorScheme,
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: charts.TimeSeriesChart(
              series,
              animate: true,
              dateTimeFactory: const charts.LocalDateTimeFactory(),
              defaultRenderer: charts.BarRendererConfig<DateTime>(),
              primaryMeasureAxis: const charts.NumericAxisSpec(
                tickProviderSpec: charts.BasicNumericTickProviderSpec(
                  desiredTickCount: 5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showTradeDetails(
    Map<String, dynamic> trade,
    ColorScheme colorScheme,
  ) {
    TradeExecutionDetailSheet.show(
      context,
      trade: trade,
    );
  }

  Map<String, dynamic> _calculateStatistics(
    List<Map<String, dynamic>> history,
  ) {
    int totalTrades = history.length;
    int closedWithPnL = 0;
    int wins = 0;
    int losses = 0;
    int entryTrades = 0;
    int takeProfitExits = 0;
    int stopLossExits = 0;
    double totalPnL = 0.0;
    double totalWinAmount = 0.0;
    double totalLossAmount = 0.0;
    Map<String, dynamic>? bestTrade;
    Map<String, dynamic>? worstTrade;
    double bestPnL = double.negativeInfinity;
    double worstPnL = double.infinity;
    int currentStreak = 0;
    int longestWinStreak = 0;
    int longestLossStreak = 0;
    bool lastWasWin = false;
    double runningPnL = 0.0;
    double maxPnL = 0.0;
    double maxDrawdown = 0.0;
    double slippageSum = 0.0;
    int slippageSampleCount = 0;

    for (final trade in history) {
      final action = trade['action'] as String? ?? '';
      final reason = trade['reason'] as String? ?? '';
      final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
      final slippage = (trade['slippageBps'] as num?)?.toDouble();
      if (slippage != null && slippage.isFinite) {
        slippageSum += slippage;
        slippageSampleCount++;
      }

      if (action == 'BUY') {
        entryTrades++;
      }

      if (profitLoss != null) {
        closedWithPnL++;
        totalPnL += profitLoss;
        runningPnL += profitLoss;

        // Track max P&L and drawdown
        if (runningPnL > maxPnL) {
          maxPnL = runningPnL;
        }
        final drawdown = maxPnL - runningPnL;
        if (drawdown > maxDrawdown) {
          maxDrawdown = drawdown;
        }

        if (profitLoss > 0) {
          wins++;
          totalWinAmount += profitLoss;

          // Track win streaks
          if (lastWasWin) {
            currentStreak++;
          } else {
            currentStreak = 1;
            lastWasWin = true;
          }
          if (currentStreak > longestWinStreak) {
            longestWinStreak = currentStreak;
          }
        } else if (profitLoss < 0) {
          losses++;
          totalLossAmount += profitLoss.abs();

          // Track loss streaks
          if (!lastWasWin) {
            currentStreak++;
          } else {
            currentStreak = 1;
            lastWasWin = false;
          }
          if (currentStreak > longestLossStreak) {
            longestLossStreak = currentStreak;
          }
        }

        if (profitLoss > bestPnL) {
          bestPnL = profitLoss;
          bestTrade = trade;
        }

        if (profitLoss < worstPnL) {
          worstPnL = profitLoss;
          worstTrade = trade;
        }
      }

      if (reason.contains('Take Profit')) {
        takeProfitExits++;
      } else if (reason.contains('Stop Loss')) {
        stopLossExits++;
      }
    }

    final closedCount = wins + losses;
    final successRate = closedCount > 0 ? wins / closedCount : 0.0;
    final avgPnL = closedWithPnL > 0 ? totalPnL / closedWithPnL : 0.0;

    // Profit Factor = Gross Profit / Gross Loss
    final profitFactor =
        AnalyticsUtils.calculateProfitFactor(totalWinAmount, totalLossAmount);

    // Expectancy = (Avg Win * Win Rate) - (Avg Loss * Loss Rate)
    final avgWin = wins > 0 ? totalWinAmount / wins : 0.0;
    final avgLoss = losses > 0 ? totalLossAmount / losses : 0.0;
    final expectancy = AnalyticsUtils.calculateExpectancy(
        avgWin, successRate, avgLoss, 1 - successRate);

    // Calculate Risk-Adjusted Return Metrics
    double sharpeRatio = 0.0;
    double sortinoRatio = 0.0;
    double omegaRatio = 0.0;

    if (totalTrades > 1) {
      final pnLs = history
          .map((t) => (t['profitLoss'] as num?)?.toDouble())
          .whereType<double>()
          .toList();

      if (pnLs.length > 1) {
        // Use 0.0 risk free rate for P&L based calculations
        sharpeRatio =
            AnalyticsUtils.calculateSharpeRatio(pnLs, riskFreeRate: 0.0);
        sortinoRatio = AnalyticsUtils.calculateSortinoRatio(pnLs,
            riskFreeRate: 0.0, targetReturn: 0.0);
        omegaRatio = AnalyticsUtils.calculateOmegaRatio(pnLs, threshold: 0.0);
      }
    }

    // Calculate win rate by symbol
    final Map<String, Map<String, int>> symbolStats = {};
    final Map<String, DateTime> buyTimes = {};
    final List<int> holdTimes = [];
    final Map<String, Map<String, int>> timeOfDayStats = {
      'Morning (9-12)': {'wins': 0, 'losses': 0},
      'Afternoon (12-3)': {'wins': 0, 'losses': 0},
      'Late Day (3-4)': {'wins': 0, 'losses': 0},
    };

    for (final trade in history) {
      final symbol = trade['symbol'] as String?;
      final action = trade['action'] as String?;
      final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
      final timestampMillis = _parseTimestamp(trade['timestamp']);

      if (symbol != null && profitLoss != null) {
        symbolStats[symbol] ??= {'wins': 0, 'losses': 0, 'total': 0};
        symbolStats[symbol]!['total'] = symbolStats[symbol]!['total']! + 1;
        if (profitLoss > 0) {
          symbolStats[symbol]!['wins'] = symbolStats[symbol]!['wins']! + 1;
        } else if (profitLoss < 0) {
          symbolStats[symbol]!['losses'] = symbolStats[symbol]!['losses']! + 1;
        }
      }

      // Track buy/sell times for hold duration
      if (symbol != null && timestampMillis != null) {
        final timestamp = DateTime.fromMillisecondsSinceEpoch(timestampMillis);
        {
          if (action == 'BUY') {
            buyTimes[symbol] = timestamp;
          } else if (action == 'SELL' && buyTimes.containsKey(symbol)) {
            final buyTime = buyTimes[symbol]!;
            final holdDuration = timestamp.difference(buyTime).inMinutes;
            if (holdDuration > 0) {
              holdTimes.add(holdDuration);
            }
            buyTimes.remove(symbol);
          }

          // Time of day win rate (for SELL orders only)
          if (action == 'SELL' && profitLoss != null) {
            final hour = timestamp.hour;
            String timeSlot;
            if (hour >= 9 && hour < 12) {
              timeSlot = 'Morning (9-12)';
            } else if (hour >= 12 && hour < 15) {
              timeSlot = 'Afternoon (12-3)';
            } else if (hour >= 15 && hour < 16) {
              timeSlot = 'Late Day (3-4)';
            } else {
              continue; // Skip extended hours for this analysis
            }

            if (profitLoss > 0) {
              timeOfDayStats[timeSlot]!['wins'] =
                  timeOfDayStats[timeSlot]!['wins']! + 1;
            } else if (profitLoss < 0) {
              timeOfDayStats[timeSlot]!['losses'] =
                  timeOfDayStats[timeSlot]!['losses']! + 1;
            }
          }
        }
      }
    }

    final avgHoldTimeMinutes = holdTimes.isNotEmpty
        ? holdTimes.reduce((a, b) => a + b) / holdTimes.length
        : 0.0;

    // Calculate win rate by indicator combination
    final Map<String, Map<String, int>> indicatorComboStats = {};
    for (final trade in history) {
      final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
      final indicators = trade['enabledIndicators'];
      if (profitLoss != null && indicators is List && indicators.isNotEmpty) {
        final comboKey = indicators.cast<String>().toList()..sort();
        final comboString = comboKey.join('+');
        indicatorComboStats[comboString] ??= {
          'wins': 0,
          'losses': 0,
          'total': 0
        };
        indicatorComboStats[comboString]!['total'] =
            indicatorComboStats[comboString]!['total']! + 1;
        if (profitLoss > 0) {
          indicatorComboStats[comboString]!['wins'] =
              indicatorComboStats[comboString]!['wins']! + 1;
        } else if (profitLoss < 0) {
          indicatorComboStats[comboString]!['losses'] =
              indicatorComboStats[comboString]!['losses']! + 1;
        }
      }
    }

    // Calculate signal strength and individual indicator stats
    final Map<String, Map<String, int>> signalStrengthStats = {};
    final Map<String, Map<String, int>> individualIndicatorStats = {};

    for (final trade in history) {
      final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
      if (profitLoss == null) continue;

      final proposal = trade['proposal'] as Map<String, dynamic>?;
      if (proposal != null) {
        final multiIndicatorResult =
            proposal['multiIndicatorResult'] as Map<String, dynamic>?;
        if (multiIndicatorResult != null) {
          // Signal Strength
          final strength = multiIndicatorResult['signalStrength'] as num?;
          if (strength != null) {
            final bucket = (strength / 10).floor() * 10;
            final key = '$bucket-${bucket + 10}';
            signalStrengthStats[key] ??= {'wins': 0, 'losses': 0, 'total': 0};
            signalStrengthStats[key]!['total'] =
                signalStrengthStats[key]!['total']! + 1;
            if (profitLoss > 0) {
              signalStrengthStats[key]!['wins'] =
                  signalStrengthStats[key]!['wins']! + 1;
            } else if (profitLoss < 0) {
              signalStrengthStats[key]!['losses'] =
                  signalStrengthStats[key]!['losses']! + 1;
            }
          }

          // Individual Indicators
          final indicators =
              multiIndicatorResult['indicators'] as Map<String, dynamic>?;
          if (indicators != null) {
            indicators.forEach((key, value) {
              if (value is Map<String, dynamic>) {
                final signal = value['signal'] as String?;
                if (signal == 'BUY' || signal == 'SELL') {
                  individualIndicatorStats[key] ??= {
                    'wins': 0,
                    'losses': 0,
                    'total': 0
                  };
                  individualIndicatorStats[key]!['total'] =
                      individualIndicatorStats[key]!['total']! + 1;
                  if (profitLoss > 0) {
                    individualIndicatorStats[key]!['wins'] =
                        individualIndicatorStats[key]!['wins']! + 1;
                  } else if (profitLoss < 0) {
                    individualIndicatorStats[key]!['losses'] =
                        individualIndicatorStats[key]!['losses']! + 1;
                  }
                }
              }
            });
          }
        }
      }
    }

    return {
      'totalTrades': totalTrades,
      'wins': wins,
      'losses': losses,
      'successRate': successRate,
      'totalPnL': totalPnL,
      'avgPnL': avgPnL,
      'entryTrades': entryTrades,
      'takeProfitExits': takeProfitExits,
      'stopLossExits': stopLossExits,
      'bestTrade': bestTrade,
      'worstTrade': worstTrade,
      'sharpeRatio': sharpeRatio,
      'sortinoRatio': sortinoRatio,
      'omegaRatio': omegaRatio,
      'symbolStats': symbolStats,
      'avgHoldTimeMinutes': avgHoldTimeMinutes,
      'timeOfDayStats': timeOfDayStats,
      'indicatorComboStats': indicatorComboStats,
      'signalStrengthStats': signalStrengthStats,
      'individualIndicatorStats': individualIndicatorStats,
      'profitFactor': profitFactor,
      'expectancy': expectancy,
      'longestWinStreak': longestWinStreak,
      'longestLossStreak': longestLossStreak,
      'maxDrawdown': maxDrawdown,
      'avgSlippageBps':
          slippageSampleCount > 0 ? slippageSum / slippageSampleCount : null,
      'slippageSampleCount': slippageSampleCount,
    };
  }

  Widget _buildAdvancedAnalyticsCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme, {
    bool showBalances = true,
  }) {
    final sharpeRatio = stats['sharpeRatio'] as double? ?? 0.0;
    final sortinoRatio = stats['sortinoRatio'] as double? ?? 0.0;
    final omegaRatio = stats['omegaRatio'] as double? ?? 0.0;
    final avgHoldTimeMinutes = stats['avgHoldTimeMinutes'] as double? ?? 0.0;
    final profitFactor = stats['profitFactor'] as double? ?? 0.0;
    final expectancy = stats['expectancy'] as double? ?? 0.0;
    final avgSlippageBps = stats['avgSlippageBps'] as double?;
    final slippageSampleCount = stats['slippageSampleCount'] as int? ?? 0;

    final hours = (avgHoldTimeMinutes / 60).floor();
    final minutes = (avgHoldTimeMinutes % 60).round();
    final holdTimeDisplay = hours > 0 ? '${hours}h ${minutes}m' : '${minutes}m';

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.insights,
            'Advanced Analytics',
            colorScheme,
            infoButtonKey: const ValueKey('perf-advanced-info-btn'),
            onInfo: () => _showMetricHelpDialog(
              context,
              title: 'Advanced Analytics',
              icon: Icons.insights,
              items: const [
                (
                  term: 'Avg Hold Time',
                  meaning:
                      'Average duration between automated BUY entry and SELL exit.',
                ),
                (
                  term: 'Profit Factor',
                  meaning:
                      'Gross winning dollars divided by gross losing dollars. Above 1.5 is solid; above 2.0 is strong.',
                ),
                (
                  term: 'Expectancy',
                  meaning:
                      'Expected dollar gain (or loss) per trade based on your win rate and average win/loss size.',
                ),
                (
                  term: 'Sharpe & Sortino Ratios',
                  meaning:
                      'Return relative to volatility. Sharpe penalizes all swings; Sortino only penalizes downside losses (above 1.0 is favorable).',
                ),
                (
                  term: 'Omega Ratio',
                  meaning:
                      'Probability-weighted ratio of gains versus losses. Above 1.0 means gains outweigh losses.',
                ),
                (
                  term: 'Avg Fill Slippage (bps)',
                  meaning:
                      'Average execution price difference vs. signal price in basis points (100 bps = 1%). Negative values indicate favorable price improvement.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.speed,
                        size: 32,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sharpe Ratio',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      Text(
                        sharpeRatio.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: sharpeRatio > 1
                              ? Colors.green
                              : sharpeRatio > 0
                                  ? Colors.orange
                                  : Colors.red,
                        ),
                      ),
                      Text(
                        sharpeRatio > 1
                            ? 'Good'
                            : sharpeRatio > 0
                                ? 'Fair'
                                : 'Poor',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color:
                        colorScheme.secondaryContainer.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.access_time,
                        size: 32,
                        color: colorScheme.secondary,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Avg Hold Time',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      Text(
                        holdTimeDisplay,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.secondary,
                        ),
                      ),
                      Text(
                        avgHoldTimeMinutes > 0 ? 'Per trade' : 'N/A',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: (profitFactor > 2
                            ? Colors.green
                            : profitFactor > 1
                                ? Colors.orange
                                : Colors.red)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (profitFactor > 2
                              ? Colors.green
                              : profitFactor > 1
                                  ? Colors.orange
                                  : Colors.red)
                          .withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.trending_up,
                        size: 24,
                        color: profitFactor > 2
                            ? Colors.green
                            : profitFactor > 1
                                ? Colors.orange
                                : Colors.red,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Profit Factor',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        profitFactor.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: profitFactor > 2
                              ? Colors.green
                              : profitFactor > 1
                                  ? Colors.orange
                                  : Colors.red,
                        ),
                      ),
                      Text(
                        profitFactor > 1 ? 'Profitable' : 'Losing',
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final expectancyColor = expectancy.abs() < 0.005
                        ? colorScheme.outline
                        : (expectancy > 0 ? Colors.green : Colors.red);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: expectancyColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: expectancyColor.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.calculate,
                            size: 24,
                            color: expectancyColor,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Expectancy',
                            style: TextStyle(
                              fontSize: 10,
                              color:
                                  colorScheme.onSurface.withValues(alpha: 0.7),
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _formatSignedCurrency(expectancy, showBalances),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: expectancyColor,
                            ),
                          ),
                          Text(
                            'Per trade',
                            style: TextStyle(
                              fontSize: 9,
                              color:
                                  colorScheme.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.tertiaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.tertiary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.analytics,
                        size: 24,
                        color: colorScheme.tertiary,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sortino Ratio',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sortinoRatio.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.tertiary,
                        ),
                      ),
                      Text(
                        sortinoRatio > 1 ? 'Good' : 'Poor',
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.tertiaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.tertiary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.balance,
                        size: 24,
                        color: colorScheme.tertiary,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Omega Ratio',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        omegaRatio.toStringAsFixed(2),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.tertiary,
                        ),
                      ),
                      Text(
                        omegaRatio > 1 ? 'Positive' : 'Negative',
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.compare_arrows,
                  size: 18,
                  color: avgSlippageBps == null
                      ? colorScheme.onSurfaceVariant
                      : (avgSlippageBps <= 0.05
                          ? Colors.green
                          : avgSlippageBps <= 15.0
                              ? Colors.amber.shade800
                              : colorScheme.error),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Avg Fill Slippage',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface.withValues(alpha: 0.8),
                    ),
                  ),
                ),
                Text(
                  avgSlippageBps != null
                      ? '${TradeLifecycleAudit.formatSlippageBps(avgSlippageBps)} ($slippageSampleCount)'
                      : 'N/A',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: avgSlippageBps == null
                        ? colorScheme.onSurfaceVariant
                        : (avgSlippageBps <= 0.05
                            ? Colors.green
                            : avgSlippageBps <= 15.0
                                ? Colors.amber.shade800
                                : colorScheme.error),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRiskMetricsCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme, {
    bool showBalances = true,
  }) {
    final longestWinStreak = stats['longestWinStreak'] as int? ?? 0;
    final longestLossStreak = stats['longestLossStreak'] as int? ?? 0;
    final maxDrawdown = stats['maxDrawdown'] as double? ?? 0.0;

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.shield,
            'Risk Metrics',
            colorScheme,
            infoButtonKey: const ValueKey('perf-risk-info-btn'),
            onInfo: () => _showMetricHelpDialog(
              context,
              title: 'Risk Metrics',
              icon: Icons.shield,
              items: const [
                (
                  term: 'Longest Win / Loss Streak',
                  meaning:
                      'Maximum consecutive winning or losing closed trades. Helps gauge strategy consistency and risk comfort.',
                ),
                (
                  term: 'Max Drawdown',
                  meaning:
                      'Largest peak-to-trough drop in cumulative realized P&L. Lower drawdown means smoother capital growth.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: Colors.green.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.local_fire_department,
                          size: 24, color: Colors.green),
                      const SizedBox(height: 6),
                      Text(
                        'Win Streak',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        longestWinStreak.toString(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      Text(
                        'Best run',
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: Colors.red.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.trending_down,
                          size: 24, color: Colors.red),
                      const SizedBox(height: 6),
                      Text(
                        'Loss Streak',
                        style: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        longestLossStreak.toString(),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                      Text(
                        'Worst run',
                        style: TextStyle(
                          fontSize: 9,
                          color: colorScheme.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (maxDrawdown > 0 ? Colors.orange : colorScheme.surface)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (maxDrawdown > 0 ? Colors.orange : colorScheme.outline)
                    .withValues(alpha: 0.3),
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.show_chart,
                  size: 24,
                  color: maxDrawdown > 0 ? Colors.orange : colorScheme.primary,
                ),
                const SizedBox(height: 6),
                Text(
                  'Max Drawdown',
                  style: TextStyle(
                    fontSize: 10,
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  showBalances ? _currencyFormat.format(maxDrawdown) : '••••',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color:
                        maxDrawdown > 0 ? Colors.orange : colorScheme.primary,
                  ),
                ),
                Text(
                  maxDrawdown > 0 ? 'Peak to trough' : 'No drawdown yet',
                  style: TextStyle(
                    fontSize: 9,
                    color: colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeOfDayCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final timeOfDayStats =
        stats['timeOfDayStats'] as Map<String, Map<String, int>>? ?? {};

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.schedule,
            'Performance by Time of Day',
            colorScheme,
          ),
          const SizedBox(height: 16),
          ...timeOfDayStats.entries.map((entry) {
            final timeSlot = entry.key;
            final wins = entry.value['wins'] ?? 0;
            final losses = entry.value['losses'] ?? 0;
            final total = wins + losses;
            final winRate = total > 0 ? wins / total : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        timeSlot,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        total > 0 ? '${wins}W / ${losses}L' : 'No trades',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: total > 0 ? winRate : 0.0,
                            minHeight: 8,
                            backgroundColor: Colors.red.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              winRate >= 0.6
                                  ? Colors.green
                                  : winRate >= 0.4
                                      ? Colors.orange
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56),
                        child: Text(
                          total > 0 ? _percentFormat.format(winRate) : '-',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: total > 0
                                ? (winRate >= 0.6
                                    ? Colors.green
                                    : winRate >= 0.4
                                        ? Colors.orange
                                        : Colors.red)
                                : colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildIndicatorComboCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final indicatorComboStats =
        stats['indicatorComboStats'] as Map<String, Map<String, int>>? ?? {};

    if (indicatorComboStats.isEmpty) {
      return const SizedBox.shrink();
    }

    // Sort combos by win rate, then by total trades
    final sortedCombos = indicatorComboStats.entries.toList()
      ..sort((a, b) {
        final aTotal = a.value['total']!;
        final bTotal = b.value['total']!;
        final aWins = a.value['wins']!;
        final bWins = b.value['wins']!;
        final aRate = aTotal > 0 ? aWins / aTotal : 0.0;
        final bRate = bTotal > 0 ? bWins / bTotal : 0.0;
        if (aRate != bRate) {
          return bRate.compareTo(aRate); // Higher win rate first
        }
        return bTotal.compareTo(aTotal); // Then by volume
      });

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.category,
            'Performance by Indicator Combo',
            colorScheme,
            infoButtonKey: const ValueKey('perf-attribution-info-btn'),
            onInfo: () => _showMetricHelpDialog(
              context,
              title: 'Signal & Symbol Attribution',
              icon: Icons.category,
              items: const [
                (
                  term: 'Time of Day & Indicator Combo',
                  meaning:
                      'Shows which market hours and indicator combinations produced the highest win rates across your closed trades.',
                ),
                (
                  term: 'Signal Strength & Symbol',
                  meaning:
                      'Compares outcomes by signal confidence bucket and ticker so you can raise Min Signal Strength or refine Symbol Filters.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ...sortedCombos.take(8).map((entry) {
            final comboString = entry.key;
            final wins = entry.value['wins']!;
            final losses = entry.value['losses']!;
            final total = entry.value['total']!;
            final winRate = total > 0 ? wins / total : 0.0;

            // Format combo display
            final indicators = comboString.split('+');
            final displayNames = indicators
                .map(TradeExecutionDetailSheet.formatIndicatorName)
                .toList();
            final displayCombo = displayNames.join(' + ');

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          displayCombo,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${wins}W / ${losses}L',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: winRate,
                            minHeight: 8,
                            backgroundColor: Colors.red.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              winRate >= 0.7
                                  ? Colors.green
                                  : winRate >= 0.5
                                      ? Colors.orange
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56),
                        child: Text(
                          _percentFormat.format(winRate),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: winRate >= 0.7
                                ? Colors.green
                                : winRate >= 0.5
                                    ? Colors.orange
                                    : Colors.red,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSignalStrengthCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final signalStrengthStats =
        stats['signalStrengthStats'] as Map<String, Map<String, int>>? ?? {};

    if (signalStrengthStats.isEmpty) {
      return const SizedBox.shrink();
    }

    // Sort by strength bucket
    final sortedBuckets = signalStrengthStats.entries.toList()
      ..sort((a, b) {
        final aStart = int.tryParse(a.key.split('-')[0]) ?? 0;
        final bStart = int.tryParse(b.key.split('-')[0]) ?? 0;
        return bStart.compareTo(aStart); // Higher strength first
      });

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.signal_cellular_alt,
            'Performance by Signal Strength',
            colorScheme,
          ),
          const SizedBox(height: 16),
          ...sortedBuckets.map((entry) {
            final bucket = entry.key;
            final wins = entry.value['wins']!;
            final losses = entry.value['losses']!;
            final total = entry.value['total']!;
            final winRate = total > 0 ? wins / total : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Strength $bucket',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${wins}W / ${losses}L ($total)',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: winRate,
                            minHeight: 8,
                            backgroundColor: Colors.red.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              winRate >= 0.7
                                  ? Colors.green
                                  : winRate >= 0.5
                                      ? Colors.orange
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56),
                        child: Text(
                          _percentFormat.format(winRate),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: winRate >= 0.7
                                ? Colors.green
                                : winRate >= 0.5
                                    ? Colors.orange
                                    : Colors.red,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSignalPerformanceCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final individualIndicatorStats =
        stats['individualIndicatorStats'] as Map<String, Map<String, int>>? ??
            {};

    if (individualIndicatorStats.isEmpty) {
      return const SizedBox.shrink();
    }

    // Sort by win rate
    final sortedIndicators = individualIndicatorStats.entries.toList()
      ..sort((a, b) {
        final aTotal = a.value['total']!;
        final bTotal = b.value['total']!;
        final aWins = a.value['wins']!;
        final bWins = b.value['wins']!;
        final aRate = aTotal > 0 ? aWins / aTotal : 0.0;
        final bRate = bTotal > 0 ? bWins / bTotal : 0.0;
        if (aRate != bRate) {
          return bRate.compareTo(aRate);
        }
        return bTotal.compareTo(aTotal);
      });

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.check_circle_outline,
            'Individual Indicator Performance',
            colorScheme,
          ),
          const SizedBox(height: 16),
          ...sortedIndicators.map((entry) {
            final indicator = entry.key;
            final wins = entry.value['wins']!;
            final losses = entry.value['losses']!;
            final total = entry.value['total']!;
            final winRate = total > 0 ? wins / total : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        TradeExecutionDetailSheet.formatIndicatorName(
                            indicator),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${wins}W / ${losses}L',
                        style: TextStyle(
                          fontSize: 13,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: winRate,
                            minHeight: 8,
                            backgroundColor: Colors.red.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              winRate >= 0.7
                                  ? Colors.green
                                  : winRate >= 0.5
                                      ? Colors.orange
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56),
                        child: Text(
                          _percentFormat.format(winRate),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: winRate >= 0.7
                                ? Colors.green
                                : winRate >= 0.5
                                    ? Colors.orange
                                    : Colors.red,
                          ),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSymbolPerformanceCard(
    Map<String, dynamic> stats,
    ColorScheme colorScheme,
  ) {
    final symbolStats =
        stats['symbolStats'] as Map<String, Map<String, int>>? ?? {};

    if (symbolStats.isEmpty) {
      return const SizedBox.shrink();
    }

    // Sort symbols by total trades
    final sortedSymbols = symbolStats.entries.toList()
      ..sort((a, b) => b.value['total']!.compareTo(a.value['total']!));

    return AnalyticsStyleCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCardHeader(
            Icons.bar_chart,
            'Performance by Symbol',
            colorScheme,
          ),
          const SizedBox(height: 16),
          ...sortedSymbols.take(10).map((entry) {
            final symbol = entry.key;
            final wins = entry.value['wins']!;
            final losses = entry.value['losses']!;
            final total = entry.value['total']!;
            final winRate = total > 0 ? wins / total : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        symbol,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${wins}W / ${losses}L',
                        style: TextStyle(
                          fontSize: 14,
                          color: colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: winRate,
                            minHeight: 8,
                            backgroundColor: Colors.red.withValues(alpha: 0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              winRate >= 0.6
                                  ? Colors.green
                                  : winRate >= 0.4
                                      ? Colors.orange
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        _percentFormat.format(winRate),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: winRate >= 0.6
                              ? Colors.green
                              : winRate >= 0.4
                                  ? Colors.orange
                                  : Colors.red,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class PnLData {
  final DateTime timestamp;
  final double amount;

  PnLData(this.timestamp, this.amount);
}

class PieData {
  final String label;
  final int value;
  final Color color;

  PieData(this.label, this.value, this.color);
}

class VolumeData {
  final DateTime date;
  final int count;

  VolumeData(this.date, this.count);
}
