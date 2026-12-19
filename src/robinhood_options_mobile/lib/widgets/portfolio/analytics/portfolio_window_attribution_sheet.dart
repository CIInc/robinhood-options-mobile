import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/interest_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_window_attribution.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_window_attribution_service.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_instrument_widget.dart';

/// Displays an interactive breakdown of why the portfolio moved during a
/// selected chart window `[startTime, endTime]`.
class PortfolioWindowAttributionSheet extends StatefulWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService? service;
  final DateTime startTime;
  final DateTime endTime;
  final double startEquity;
  final double endEquity;
  final ChartDateSpan chartDateSpan;
  final Bounds bounds;

  /// Optional precomputed attribution (used in widget tests or cached views).
  final PortfolioWindowAttribution? initialAttribution;
  final FirebaseAnalytics? analytics;
  final FirebaseAnalyticsObserver? observer;
  final GenerativeService? generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;

  const PortfolioWindowAttributionSheet({
    super.key,
    required this.brokerageUser,
    this.service,
    required this.startTime,
    required this.endTime,
    required this.startEquity,
    required this.endEquity,
    required this.chartDateSpan,
    required this.bounds,
    this.initialAttribution,
    this.analytics,
    this.observer,
    this.generativeService,
    this.user,
    this.userDocRef,
  });

  static Future<void> show(
    BuildContext context, {
    required BrokerageUser brokerageUser,
    IBrokerageService? service,
    required DateTime startTime,
    required DateTime endTime,
    required double startEquity,
    required double endEquity,
    required ChartDateSpan chartDateSpan,
    required Bounds bounds,
    PortfolioWindowAttribution? initialAttribution,
    FirebaseAnalytics? analytics,
    FirebaseAnalyticsObserver? observer,
    GenerativeService? generativeService,
    User? user,
    DocumentReference<User>? userDocRef,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (context, scrollController) => PortfolioWindowAttributionSheet(
          brokerageUser: brokerageUser,
          service: service,
          startTime: startTime,
          endTime: endTime,
          startEquity: startEquity,
          endEquity: endEquity,
          chartDateSpan: chartDateSpan,
          bounds: bounds,
          initialAttribution: initialAttribution,
          analytics: analytics,
          observer: observer,
          generativeService: generativeService,
          user: user,
          userDocRef: userDocRef,
        ),
      ),
    );
  }

  @override
  State<PortfolioWindowAttributionSheet> createState() =>
      _PortfolioWindowAttributionSheetState();
}

class _PortfolioWindowAttributionSheetState
    extends State<PortfolioWindowAttributionSheet> {
  PortfolioWindowAttribution? _attribution;
  bool _loading = false;
  String? _error;
  String? _aiSummary;
  bool _aiLoading = false;
  String? _aiError;

  @override
  void initState() {
    super.initState();
    if (widget.initialAttribution != null) {
      _attribution = widget.initialAttribution;
    } else {
      _loadAttribution();
    }
  }

  Future<void> _loadAttribution() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final service = widget.service;
      if (service == null) {
        if (!mounted) return;
        setState(() {
          _error = 'Brokerage service unavailable for this chart.';
          _loading = false;
        });
        return;
      }
      final instHistStore =
          Provider.of<InstrumentHistoricalsStore>(context, listen: false);
      final optHistStore =
          Provider.of<OptionHistoricalsStore>(context, listen: false);
      final eqStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optStore = Provider.of<OptionPositionStore>(context, listen: false);
      List<dynamic> futuresPositions = const [];
      try {
        futuresPositions =
            Provider.of<FuturesPositionStore>(context, listen: false)
                .items
                .toList();
      } catch (_) {
        // Optional in isolated widget tests without FuturesPositionStore.
      }
      List<ForexHolding> forexHoldings = const [];
      try {
        forexHoldings = Provider.of<ForexHoldingStore>(context, listen: false)
            .items
            .toList();
      } catch (_) {
        // Optional in isolated widget tests without ForexHoldingStore.
      }
      List<dynamic> interests = const [];
      try {
        interests =
            Provider.of<InterestStore>(context, listen: false).items.toList();
      } catch (_) {
        // Optional in isolated widget tests without InterestStore.
      }
      final divStore = Provider.of<DividendStore>(context, listen: false);
      final instOrderStore =
          Provider.of<InstrumentOrderStore>(context, listen: false);
      final optOrderStore =
          Provider.of<OptionOrderStore>(context, listen: false);

      final result = await PortfolioWindowAttributionService.fetchAndCompute(
        service: service,
        user: widget.brokerageUser,
        instrumentHistoricalsStore: instHistStore,
        optionHistoricalsStore: optHistStore,
        startTime: widget.startTime,
        endTime: widget.endTime,
        startEquity: widget.startEquity,
        endEquity: widget.endEquity,
        chartDateSpan: widget.chartDateSpan,
        bounds: widget.bounds,
        equityPositions: eqStore.items.toList(),
        optionPositions: optStore.items.toList(),
        futuresPositions: futuresPositions,
        forexHoldings: forexHoldings,
        dividends: divStore.items.toList(),
        interests: interests,
        instrumentOrders: instOrderStore.items.toList(),
        optionOrders: optOrderStore.items.toList(),
      );

      if (!mounted) return;
      setState(() {
        _attribution = result;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('PortfolioWindowAttributionSheet load error: $e\n$st');
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load attribution data for this window.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final showBalances = Provider.of<AccountStore>(context).showBalances;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(context, showBalances),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Expanded(
            child: _loading
                ? _buildLoadingState(colors)
                : _error != null
                    ? _buildErrorState(colors)
                    : _attribution == null
                        ? const SizedBox.shrink()
                        : _buildContent(context, _attribution!, showBalances),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool showBalances) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final startLocal = widget.startTime.toLocal();
    final endLocal = widget.endTime.toLocal();
    final delta = widget.endEquity - widget.startEquity;
    final pct =
        widget.startEquity.abs() > 0 ? delta / widget.startEquity.abs() : 0.0;
    final isPositive = delta >= 0;
    final deltaColor = delta > 0
        ? Colors.green
        : (delta < 0 ? Colors.red : colors.onSurfaceVariant);

    final fmt = DateFormat('MMM d, h:mm a');
    final deltaText = showBalances
        ? '${isPositive ? '+' : ''}${formatCurrency.format(delta)}'
        : '••••••';
    final pctText = '${pct >= 0 ? '+' : ''}${formatPercentage.format(pct)}';

    return Semantics(
      label:
          'Why your portfolio moved from ${fmt.format(startLocal)} to ${fmt.format(endLocal)}. Change $deltaText, $pctText.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Why it moved',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: deltaColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  showBalances ? '$deltaText ($pctText)' : '•••••• ($pctText)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: deltaColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${fmt.format(startLocal)}  →  ${fmt.format(endLocal)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(strokeWidth: 3),
          const SizedBox(height: 16),
          Text(
            'Analyzing holdings & benchmark...',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(ColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline_rounded, size: 40, color: colors.error),
          const SizedBox(height: 12),
          Text(
            _error ?? 'Unknown error',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _loadAttribution,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    PortfolioWindowAttribution data,
    bool showBalances,
  ) {
    final maxAbs = data.contributors.isEmpty
        ? 1.0
        : data.contributors
            .map((c) => c.contributionDollar.abs())
            .reduce(math.max);

    return ListView(
      children: [
        if (data.benchmarkPercentChange != null) ...[
          _buildBenchmarkCard(context, data),
          const SizedBox(height: 16),
        ],
        if (widget.generativeService != null) ...[
          _buildAiSummaryCard(context, data),
          const SizedBox(height: 16),
        ],
        if (data.gainers.isNotEmpty) ...[
          _buildSectionHeader(context, 'Top Gainers', Colors.green),
          const SizedBox(height: 8),
          for (final item in data.gainers.take(5))
            _buildContributorRow(context, item, maxAbs, showBalances),
          const SizedBox(height: 16),
        ],
        if (data.detractors.isNotEmpty) ...[
          _buildSectionHeader(context, 'Top Detractors', Colors.red),
          const SizedBox(height: 8),
          for (final item in data.detractors.take(5))
            _buildContributorRow(context, item, maxAbs, showBalances),
          const SizedBox(height: 16),
        ],
        if (data.gainers.isEmpty && data.detractors.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'No per-position historical bars were available for this window.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
        _buildReconciliationCard(context, data, showBalances),
        const SizedBox(height: 14),
        _buildProvenanceCard(context, data),
      ],
    );
  }

  Widget _buildBenchmarkCard(
    BuildContext context,
    PortfolioWindowAttribution data,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final benchPct = data.benchmarkPercentChange ?? 0.0;
    final excessPct = data.excessReturnPercent ?? 0.0;
    final beatBenchmark = excessPct >= 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'VS. ${data.benchmarkSymbol} BENCHMARK',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${data.benchmarkSymbol} ${benchPct >= 0 ? '+' : ''}${formatPercentage.format(benchPct)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: (beatBenchmark ? Colors.green : Colors.red)
                  .withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${beatBenchmark ? '+' : ''}${formatPercentage.format(excessPct)} relative',
              style: theme.textTheme.labelMedium?.copyWith(
                color: beatBenchmark ? Colors.green : Colors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, Color color) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
      ],
    );
  }

  Widget _buildContributorRow(
    BuildContext context,
    PortfolioWindowContributor item,
    double maxAbs,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final color = item.isGain ? Colors.green : Colors.red;
    final ratio = PortfolioWindowAttributionService.normalizedImpactRatio(
      item.contributionDollar,
      maxAbs,
    );
    final dollarText = showBalances
        ? '${item.isGain ? '+' : ''}${formatCurrency.format(item.contributionDollar)}'
        : '••••••';
    final movePct =
        '${item.priceChangePercent >= 0 ? '+' : ''}${formatPercentage.format(item.priceChangePercent)}';
    final assetBadge = switch (item.assetType) {
      WindowContributorAssetType.option => 'OPT',
      WindowContributorAssetType.future => 'FUT',
      WindowContributorAssetType.crypto => 'CRYPTO',
      WindowContributorAssetType.stock => 'STK',
    };

    final canOpenDetail = widget.service != null &&
        widget.analytics != null &&
        widget.observer != null &&
        widget.generativeService != null &&
        ((item.instrumentPosition?.instrumentObj != null) ||
            (item.optionPosition?.optionInstrument != null));

    return Semantics(
      label:
          '${item.symbol} ${item.assetType.name}: $dollarText contribution, price moved $movePct.${canOpenDetail ? ' Tap to open details.' : ''}',
      button: canOpenDetail,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: canOpenDetail ? () => _openContributor(context, item) : null,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.symbol,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item.isShort ? '$assetBadge S' : assetBadge,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (canOpenDetail) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        dollarText,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        movePct,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 6,
                  backgroundColor: colors.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    color.withValues(alpha: 0.78),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openContributor(
    BuildContext context,
    PortfolioWindowContributor item,
  ) {
    final service = widget.service;
    if (service == null) return;
    if (item.assetType == WindowContributorAssetType.option &&
        item.optionPosition?.optionInstrument != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OptionInstrumentWidget(
            widget.brokerageUser,
            service,
            item.optionPosition!.optionInstrument!,
            optionPosition: item.optionPosition,
            analytics: widget.analytics!,
            observer: widget.observer!,
            generativeService: widget.generativeService!,
            user: widget.user,
            userDocRef: widget.userDocRef,
          ),
        ),
      );
      return;
    }

    final instrument = item.instrumentPosition?.instrumentObj;
    if (instrument != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => InstrumentWidget(
            widget.brokerageUser,
            service,
            instrument,
            analytics: widget.analytics!,
            observer: widget.observer!,
            generativeService: widget.generativeService!,
            user: widget.user,
            userDocRef: widget.userDocRef,
          ),
        ),
      );
    }
  }

  Future<void> _generateAiSummary(PortfolioWindowAttribution data) async {
    final gen = widget.generativeService;
    if (gen == null || _aiLoading) return;
    setState(() {
      _aiLoading = true;
      _aiError = null;
    });
    try {
      final fmt = DateFormat('MMM d, h:mm a');
      final topGainers = data.gainers
          .take(3)
          .map((c) =>
              '${c.symbol} (${(c.priceChangePercent * 100).toStringAsFixed(1)}% move)')
          .join(', ');
      final topDetractors = data.detractors
          .take(3)
          .map((c) =>
              '${c.symbol} (${(c.priceChangePercent * 100).toStringAsFixed(1)}% move)')
          .join(', ');
      final benchLine = data.benchmarkPercentChange != null
          ? '${data.benchmarkSymbol} moved ${(data.benchmarkPercentChange! * 100).toStringAsFixed(2)}% in the same window.'
          : '';
      final prompt = Prompt(
        key: 'portfolio-window-why',
        title: 'Explain portfolio window move',
        prompt:
            'In 2-3 concise, neutral, non-advisory sentences, summarize why this portfolio moved '
            '${(data.portfolioPercentChange * 100).toStringAsFixed(2)}% between '
            '${fmt.format(data.startTime.toLocal())} and ${fmt.format(data.endTime.toLocal())}. '
            '$benchLine '
            '${topGainers.isNotEmpty ? 'Top positive drivers: $topGainers. ' : ''}'
            '${topDetractors.isNotEmpty ? 'Top detractors: $topDetractors. ' : ''}'
            'Do not invent prices or dollar amounts, and do not give trading advice.',
        appendPortfolioToPrompt: false,
        appendInvestmentProfile: false,
      );
      final text = await gen.generateContentFromServer(
        prompt,
        null,
        null,
        null,
        user: widget.user,
      );
      if (!mounted) return;
      setState(() {
        _aiSummary = text.trim();
        _aiLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _aiError = 'Could not generate AI summary right now.';
        _aiLoading = false;
      });
    }
  }

  Widget _buildAiSummaryCard(
    BuildContext context,
    PortfolioWindowAttribution data,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Summary',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_aiSummary == null && !_aiLoading)
                TextButton(
                  onPressed: () => _generateAiSummary(data),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Summarize'),
                ),
            ],
          ),
          if (_aiLoading) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ] else if (_aiError != null) ...[
            const SizedBox(height: 6),
            Text(
              _aiError!,
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ] else if (_aiSummary != null) ...[
            const SizedBox(height: 6),
            Text(
              _aiSummary!,
              style: theme.textTheme.bodySmall,
            ),
          ] else ...[
            const SizedBox(height: 2),
            Text(
              'Generates a concise explanation from percentage moves and benchmark context (no dollar balances sent).',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReconciliationCard(
    BuildContext context,
    PortfolioWindowAttribution data,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    String fmtDollar(double v) => showBalances
        ? '${v >= 0 ? '+' : ''}${formatCurrency.format(v)}'
        : '••••••';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reconciliation',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _reconcileRow(
            context,
            'Attributed Holdings',
            fmtDollar(data.totalAttributedPriceDollar),
          ),
          if (data.stocksTotal.abs() > 0.004)
            _reconcileRow(
              context,
              '  • Stocks & ETFs',
              fmtDollar(data.stocksTotal),
            ),
          if (data.optionsTotal.abs() > 0.004)
            _reconcileRow(
              context,
              '  • Options',
              fmtDollar(data.optionsTotal),
            ),
          if (data.futuresTotal.abs() > 0.004)
            _reconcileRow(
              context,
              '  • Futures',
              fmtDollar(data.futuresTotal),
            ),
          if (data.cryptoTotal.abs() > 0.004)
            _reconcileRow(
              context,
              '  • Crypto',
              fmtDollar(data.cryptoTotal),
            ),
          _reconcileRow(
            context,
            'Dividends Received',
            fmtDollar(data.dividendsTotal),
          ),
          if (data.interestTotal.abs() > 0.004)
            _reconcileRow(
              context,
              'Interest Received',
              fmtDollar(data.interestTotal),
            ),
          _reconcileRow(
            context,
            'Orders in Window',
            '${data.tradesCount}',
          ),
          const Divider(height: 16),
          _reconcileRow(
            context,
            'Unexplained / Residual',
            fmtDollar(data.residualDollar),
            isBold: true,
          ),
        ],
      ),
    );
  }

  Widget _reconcileRow(
    BuildContext context,
    String label,
    String value, {
    bool isBold = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProvenanceCard(
    BuildContext context,
    PortfolioWindowAttribution data,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final calcFmt = DateFormat('MMM d, h:mm a');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Methodology & Provenance',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Source: ${data.dataSource} • Updated ${calcFmt.format(data.calculatedAt.toLocal())}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          for (final note in data.notes) ...[
            const SizedBox(height: 4),
            Text(
              '• $note',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
