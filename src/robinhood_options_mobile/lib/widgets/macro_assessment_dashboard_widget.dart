import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/congress_trade.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/options_flow_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/model/whale_watch.dart';
import 'package:robinhood_options_mobile/services/congress_trading_service.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/robinhood_service.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';
import 'package:robinhood_options_mobile/widgets/factor_collinearity_heatmap_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/macro_blackout_badge.dart';
import 'package:robinhood_options_mobile/widgets/rebalancing_widget.dart';
import 'package:robinhood_options_mobile/widgets/smart_money_divergence_heatmap_widget.dart';

class MacroAssessmentDashboardWidget extends StatelessWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;

  const MacroAssessmentDashboardWidget({
    super.key,
    this.user,
    this.userDocRef,
    this.brokerageUser,
  });

  @override
  Widget build(BuildContext context) {
    final macroData = context.select<
        AgenticTradingProvider,
        ({
          MacroAssessment? assessment,
          MacroAssessment? previousAssessment,
          List<MacroAssessment> history,
          bool isAiAnalysisLoading,
        })>((provider) => (
          assessment: provider.macroAssessment,
          previousAssessment: provider.previousMacroAssessment,
          history: provider.macroHistory,
          isAiAnalysisLoading: provider.isAiAnalysisLoading,
        ));
    final assessment = macroData.assessment;
    final indicatorDetailActions = <MacroIndicator, VoidCallback>{};

    if (assessment != null &&
        (assessment.aiAnalysis == null || assessment.aiAnalysis!.isEmpty) &&
        !macroData.isAiAnalysisLoading) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Provider.of<AgenticTradingProvider>(context, listen: false)
            .fetchMacroAiAnalysis();
      });
    }

    if (assessment == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text("Macro Assessment"),
        ),
        body: const Center(
          child: Text("No assessment data available."),
        ),
      );
    }

    return TooltipTheme(
      data: TooltipTheme.of(context).copyWith(
        showDuration: const Duration(seconds: 5),
      ),
      child: Scaffold(
        appBar: AppBar(
          title: const Text("Macro Assessment"),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Force Refresh',
              onPressed: () {
                // Trigger a force refresh
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Refreshing macro data from sources...')),
                );
                Provider.of<AgenticTradingProvider>(context, listen: false)
                    .fetchMacroAssessment(forceRefresh: true);
              },
            ),
            IconButton(
              icon: const Icon(Icons.info_outline),
              onPressed: () => _showAboutDialog(context),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          children: [
            // Summary Card
            _buildSummarySection(context, assessment),
            const SizedBox(height: 16),

            // Economic Cycle & Macro Radar Section
            _buildEconomicCycleSection(context, assessment),
            const SizedBox(height: 16),

            // Tier-1 Macro Catalyst Schedule & Blackout Guard
            _buildMacroCatalystSection(context),
            const SizedBox(height: 16),

            if (assessment.sectorBreadth != null &&
                assessment.sectorBreadth!.sectors.isNotEmpty) ...[
              _buildSectorBreadthSection(context, assessment),
              const SizedBox(height: 16),
            ],

            // Recent Changes (if any)
            if (macroData.previousAssessment != null) ...[
              _buildRecentChangesSection(
                  context, assessment, macroData.previousAssessment!),
              const SizedBox(height: 24),
            ],

            // Indicators Heatmap
            Row(
              children: [
                Text(
                  "Indicators Pulse",
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  triggerMode: TooltipTriggerMode.tap,
                  message:
                      "Real-time snapshot of 20 critical indicators. Signals update daily to quantify market health. Tap individual pillars below for more details.",
                  child: Icon(Icons.info_outline,
                      size: 16,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.4)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildIndicatorHeatmap(context, assessment, indicatorDetailActions),
            const SizedBox(height: 12),
            _buildDivergenceSection(context, assessment),
            const SizedBox(height: 24),

            // Score History Chart
            if (macroData.history.isNotEmpty) ...[
              Text(
                "Score Trend",
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              _buildMacroHistoryChart(context, macroData.history),
              const SizedBox(height: 24),
            ],

            // Indicators Grid
            Text(
              "Pillar Indicators",
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildIndicatorGrid(context, assessment, indicatorDetailActions),
            const SizedBox(height: 24),

            // Sector & Allocation
            if (assessment.sectorRotation != null ||
                assessment.assetAllocation != null) ...[
              Text(
                "Regime Guidance",
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              if (assessment.sectorRotation != null) ...[
                _buildSectorSection(context, assessment.sectorRotation!),
                const SizedBox(height: 12),
              ],
              if (assessment.assetAllocation != null) ...[
                _buildAllocationCard(context, assessment.assetAllocation!),
                const SizedBox(height: 24),
              ],
            ],

            // Options Strategy Guidance
            _buildStrategyGuidanceSection(context, assessment),
            const SizedBox(height: 24),

            // Analysis
            Text(
              "AI Analysis",
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildAnalysisSection(context, assessment,
                isAiAnalysisLoading: macroData.isAiAnalysisLoading),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildStrategyGuidanceSection(
      BuildContext context, MacroAssessment assessment) {
    final colorScheme = Theme.of(context).colorScheme;

    // Use dynamic strategies from backend if available, otherwise fallback
    final strategies = assessment.strategies ??
        (assessment.status == 'RISK_ON'
            ? [
                MacroStrategy(
                    name: 'Bull Call Spread',
                    icon: 'call_made',
                    risk: 'Limited',
                    description: 'Capitalize on upside while limiting cost.'),
                MacroStrategy(
                    name: 'Cash Secured Put',
                    icon: 'shield',
                    risk: 'Defined',
                    description: 'Generate income and entry at lower prices.'),
                MacroStrategy(
                    name: 'Long Call',
                    icon: 'add_circle',
                    risk: 'Premium',
                    description: 'Max leverage for strong directional moves.'),
              ]
            : assessment.status == 'RISK_OFF'
                ? [
                    MacroStrategy(
                        name: 'Bear Put Spread',
                        icon: 'call_received',
                        risk: 'Limited',
                        description:
                            'Profit from downside with lower premium cost.'),
                    MacroStrategy(
                        name: 'Covered Call',
                        icon: 'security',
                        risk: 'Stock Risk',
                        description:
                            'Generate income to offset potential losses.'),
                    MacroStrategy(
                        name: 'Long Put',
                        icon: 'remove_circle',
                        risk: 'Premium',
                        description:
                            'Direct hedge against market further declines.'),
                  ]
                : [
                    MacroStrategy(
                        name: 'Iron Condor',
                        icon: 'compare_arrows',
                        risk: 'Limited',
                        description:
                            'Profit from range-bound, sideways markets.'),
                    MacroStrategy(
                        name: 'Calendar Spread',
                        icon: 'calendar_today',
                        risk: 'Volatility',
                        description: 'Benefit from time decay and rising IV.'),
                    MacroStrategy(
                        name: 'Butterfly',
                        icon: 'filter_vintage',
                        risk: 'Limited',
                        description:
                            'Low cost way to play a specific price target.'),
                  ]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Options Strategy Insights",
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 0.8,
          ),
          itemCount: strategies.length,
          itemBuilder: (context, index) {
            final strategy = strategies[index];
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: colorScheme.outline.withValues(alpha: 0.1)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(_getStrategyIcon(strategy.icon),
                      color: colorScheme.primary, size: 28),
                  const SizedBox(height: 8),
                  Text(
                    strategy.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      strategy.risk,
                      style: TextStyle(
                          fontSize: 8,
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  IconData _getStrategyIcon(String iconName) {
    switch (iconName) {
      case 'call_made':
        return Icons.call_made;
      case 'shield':
        return Icons.shield;
      case 'add_circle':
        return Icons.add_circle;
      case 'call_received':
        return Icons.call_received;
      case 'security':
        return Icons.security;
      case 'remove_circle':
        return Icons.remove_circle;
      case 'compare_arrows':
        return Icons.compare_arrows;
      case 'calendar_today':
        return Icons.calendar_today;
      case 'filter_vintage':
        return Icons.filter_vintage;
      default:
        return Icons.help_outline;
    }
  }

  Widget _buildAnalysisSection(BuildContext context, MacroAssessment assessment,
      {bool isAiAnalysisLoading = false}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
      ),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  "AI Insight Engine",
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    "GEMINI",
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontSize: 8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            if (assessment.aiAnalysis != null &&
                assessment.aiAnalysis!.isNotEmpty) ...[
              MarkdownBody(
                data: assessment.aiAnalysis!,
                styleSheet: MarkdownStyleSheet(
                  p: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        height: 1.5,
                        color: colorScheme.onSurface.withValues(alpha: 0.8),
                      ),
                  listBullet: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              Text(
                "Indicator Logic",
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
            ] else if (isAiAnalysisLoading) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12.0),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      "Synthesizing macro narrative with Gemini...",
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
                            color: colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 16),
              Text(
                "Indicator Logic",
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
            ] else ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Provider.of<AgenticTradingProvider>(context, listen: false)
                        .fetchMacroAiAnalysis();
                  },
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text("Generate AI Analysis"),
                ),
              ),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 16),
              Text(
                "Indicator Logic",
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
            ],
            MarkdownBody(
              data: assessment.reason,
              styleSheet: MarkdownStyleSheet(
                p: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.5,
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                listBullet: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentChangesSection(
      BuildContext context, MacroAssessment current, MacroAssessment previous) {
    final colorScheme = Theme.of(context).colorScheme;

    final List<Widget> changes = [];

    // Check regime change
    if (current.status != previous.status) {
      changes.add(_buildChangeItem(
        context,
        Icons.swap_horiz_rounded,
        "Regime Shift",
        "Regime changed from ${previous.status} to ${current.status}",
        _getStatusColor(context, current.status),
      ));
    }

    // Check score change
    final scoreDiff = current.score - previous.score;
    if (scoreDiff.abs() >= 10) {
      changes.add(_buildChangeItem(
        context,
        scoreDiff > 0 ? Icons.trending_up : Icons.trending_down,
        "Significant Score Move",
        "Macro score ${scoreDiff > 0 ? 'increased' : 'decreased'} by ${scoreDiff.abs()} points.",
        scoreDiff > 0 ? Colors.green : Colors.red,
      ));
    }

    // Check indicator signals
    final List<String> signalKeys = [
      'VIX',
      'TNX',
      'SPY',
      'QQQ',
      'Put/Call',
      'Credit (HYG)',
      'Dollar (DXY)',
      'Yield Curve',
      'TIPS Inflation',
    ];
    final curMap = {
      'VIX': current.indicators.vix.signal,
      'TNX': current.indicators.tnx.signal,
      'SPY': current.indicators.marketTrend.signal,
      'QQQ': current.indicators.technologyLeadership?.signal,
      'Put/Call': current.indicators.putCallRatio?.signal,
      'Credit (HYG)': current.indicators.hyg?.signal,
      'Dollar (DXY)': current.indicators.dxy?.signal,
      'Yield Curve': current.indicators.yieldCurve?.signal,
      'TIPS Inflation': current.indicators.inflationExpectations?.signal,
    };
    final prevMap = {
      'VIX': previous.indicators.vix.signal,
      'TNX': previous.indicators.tnx.signal,
      'SPY': previous.indicators.marketTrend.signal,
      'QQQ': previous.indicators.technologyLeadership?.signal,
      'Put/Call': previous.indicators.putCallRatio?.signal,
      'Credit (HYG)': previous.indicators.hyg?.signal,
      'Dollar (DXY)': previous.indicators.dxy?.signal,
      'Yield Curve': previous.indicators.yieldCurve?.signal,
      'TIPS Inflation': previous.indicators.inflationExpectations?.signal,
    };

    for (final key in signalKeys) {
      final curVal = curMap[key];
      final prevVal = prevMap[key];
      if (curVal != null && prevVal != null && curVal != prevVal) {
        changes.add(_buildChangeItem(
          context,
          Icons.lens_blur_rounded,
          "$key Signal Shift",
          "Shifted from $prevVal to $curVal",
          _getStatusColor(context, curVal),
        ));
      }
    }

    if (changes.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Market Shifts",
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(16),
            border:
                Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
          ),
          child: Column(
            children: changes.asMap().entries.map((entry) {
              return Column(
                children: [
                  entry.value,
                  if (entry.key < changes.length - 1)
                    const Divider(height: 24, indent: 32),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildChangeItem(BuildContext context, IconData icon, String title,
      String description, Color color) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.7),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectorSection(BuildContext context, SectorRotation rotation) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildSectorCard(
            context,
            "FAVORED",
            rotation.bullish,
            Colors.green,
            Icons.keyboard_double_arrow_up_rounded,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildSectorCard(
            context,
            "AVOID",
            rotation.bearish,
            Colors.red,
            Icons.keyboard_double_arrow_down_rounded,
          ),
        ),
      ],
    );
  }

  Widget _buildIndicatorGrid(BuildContext context, MacroAssessment assessment,
      Map<MacroIndicator, VoidCallback> indicatorDetailActions) {
    Widget buildIndicatorCard(BuildContext context, String symbol, String name,
            MacroIndicator indicator, String description, IconData icon,
            {String? unit}) =>
        _buildDetailedIndicatorCard(
          context,
          symbol,
          name,
          indicator,
          description,
          icon,
          unit: unit,
          indicatorDetailActions: indicatorDetailActions,
        );

    return Column(
      children: [
        buildIndicatorCard(
          context,
          "VIX",
          "Volatility Index",
          assessment.indicators.vix,
          "The CBOE Volatility Index (VIX) measures the market's expectation of 30-day volatility. Often called the 'Fear Gauge', values below 20 typically signal a stable, constructive environment for equities, while spikes above 30 indicate high stress or panic.",
          Icons.warning_amber_rounded,
        ),
        const SizedBox(height: 12),
        buildIndicatorCard(
          context,
          "TNX",
          "10-Year Yield",
          assessment.indicators.tnx,
          "The 10-Year Treasury Yield serves as a benchmark for the risk-free rate. Rising yields increase borrowing costs and lower the present value of future earnings, often putting pressure on high-growth stock valuations and P/E multiples.",
          Icons.account_balance_rounded,
          unit: '%',
        ),
        const SizedBox(height: 12),
        buildIndicatorCard(
          context,
          "SPY",
          "Market Trend",
          assessment.indicators.marketTrend,
          "Follows the relative performance of the S&P 500 (SPY). Trading above the 200-day moving average is generally bullish, indicating long-term upward momentum, while falling below suggests a potential primary downtrend.",
          Icons.show_chart_rounded,
          unit: '\$',
        ),
        if (assessment.indicators.technologyLeadership != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "QQQ",
            "Technology Leadership",
            assessment.indicators.technologyLeadership!,
            "The Nasdaq-100 (QQQ) reflects leadership from large-cap technology and growth companies. Strength above its 50-day average confirms participation from growth leaders, while weakness can signal narrowing risk appetite.",
            Icons.computer_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.yieldCurve != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "CURV",
            "Yield Curve",
            assessment.indicators.yieldCurve!,
            "The spread between 10-Year and 3-Month yields. A 'normal' upward-sloping curve signals economic growth. An 'inverted' (negative) curve has historically been one of the most reliable leading indicators of an upcoming recession.",
            Icons.insights_rounded,
            unit: '%',
          ),
        ],
        if (assessment.hasOfficialInflation) ...[
          const SizedBox(height: 12),
          _buildOfficialInflationCard(
            context,
            assessment.officialInflation!,
            tipsBreakeven: assessment.indicators.inflationExpectations?.value,
          ),
        ],
        const SizedBox(height: 12),
        _buildLiveSmartMoneyHeatmap(context),
        const SizedBox(height: 12),
        const FactorCollinearityHeatmapWidget(symbol: 'SPY'),
        if (assessment.indicators.inflationExpectations != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "TIP",
            "TIPS Inflation Expectations",
            assessment.indicators.inflationExpectations!,
            "10-Year TIPS Breakeven Inflation Rate. Derived from Treasury Inflation-Protected Securities (TIP) vs nominal Treasuries, reflecting financial market expectations of consumer price inflation over the next decade. Values between 2.0% and 2.5% indicate stable price expectations supportive of economic expansion.",
            Icons.price_change_outlined,
            unit: '%',
          ),
        ],
        if (assessment.indicators.putCallRatio != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "PCCR",
            "Put/Call Ratio",
            assessment.indicators.putCallRatio!,
            "The ratio of put options to call options traded. High ratios (excessive puts) suggest extreme pessimism, while low ratios suggest over-complacency. These extremes often act as powerful contrarian signals for market reversals.",
            Icons.pie_chart_rounded,
          ),
        ],
        if (assessment.indicators.btc != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "BTC",
            "Risk Appetite",
            assessment.indicators.btc!,
            "Bitcoin often acts as a leading indicator for global liquidity and speculative risk appetite. Strength in crypto frequently correlates with increased interest in high-beta tech sectors and speculative growth stocks.",
            Icons.currency_bitcoin_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.hyg != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "HYG",
            "Credit Health",
            assessment.indicators.hyg!,
            "Tracks the High-Yield Corporate Bond market. Since 'junk' bonds are sensitive to economic stress, strength here indicates robust credit conditions and corporate solvency, while weakness often precedes broad equity sell-offs.",
            Icons.credit_card_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.dxy != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "DXY",
            "U.S. Dollar Index",
            assessment.indicators.dxy!,
            "The U.S. Dollar Index (DXY) measures the greenback against a basket of currencies. A rapidly rising dollar can squeeze global liquidity and hurt international earnings for U.S.-based multinational corporations.",
            Icons.currency_exchange_rounded,
          ),
        ],
        if (assessment.indicators.gold != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "GOLD",
            "Safe Haven",
            assessment.indicators.gold!,
            "Gold serves as a traditional hedge against inflation and geopolitical instability. It often moves inversely to stocks during periods of extreme market fear or when real interest rates are falling.",
            Icons.monetization_on_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.oil != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "OIL",
            "Energy & Inflation",
            assessment.indicators.oil!,
            "Tracks Crude Oil prices. While moderate prices support growth, rapid spikes in energy costs can act as an 'inflation tax' on consumers, potentially slowing economic activity and increasing corporate input costs.",
            Icons.oil_barrel_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.advDecline != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "NYA",
            "Market Breadth",
            assessment.indicators.advDecline!,
            "The NYSE Advance-Decline line measures the net number of stocks rising versus falling. Healthy uptrends are typically 'broad-based' with many stocks participating, rather than being driven by just a few mega-cap names.",
            Icons.grid_view_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.riskAppetite != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "IWM",
            "Small Caps",
            assessment.indicators.riskAppetite!,
            "The Russell 2000 tracks smaller, domestically-focused companies. Outperformance in small caps is a key sign of 'risk-on' behavior, suggesting investors are confident enough to rotate away from defensive large-cap safety.",
            Icons.rocket_launch_rounded,
          ),
        ],
        if (assessment.indicators.creditSpreads != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "LQD",
            "Credit Spreads",
            assessment.indicators.creditSpreads!,
            "Investment Grade Corporate Bonds (LQD). Comparing credit performance against Treasuries reveals corporate borrowing stress; widening spreads often precede economic slowdowns.",
            Icons.analytics_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.globalRisk != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "EEM",
            "Global Risk",
            assessment.indicators.globalRisk!,
            "Emerging Markets (EEM) performance. Weakness in global markets while the US remains strong can signal 'divergence' risk and overall declining global liquidity.",
            Icons.public_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.copper != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "HG=F",
            "Copper (Dr. Copper)",
            assessment.indicators.copper!,
            "Copper is a primary leading indicator of industrial growth. If copper prices drop while equities rise, it may signal an unsustainable rally disconnected from manufacturing reality.",
            Icons.precision_manufacturing_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.interestRateVol != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "^MOVE",
            "Interest Rate Vol",
            assessment.indicators.interestRateVol!,
            "The Treasury Volatility Index (^MOVE) is the 'bond market VIX.' Elevated MOVE readings signal instability in the Treasury market, which often forces institutional liquidations and de-risking in equities.",
            Icons.speed_rounded,
          ),
        ],
        if (assessment.indicators.bankingHealth != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "KRE",
            "Banking Health",
            assessment.indicators.bankingHealth!,
            "Regional Banking Index (KRE). Regional banks are the primary transmission mechanism for domestic liquidity and lending. Weakness here often signals credit contraction and hidden economic stress.",
            Icons.account_balance_rounded,
            unit: '\$',
          ),
        ],
        if (assessment.indicators.breadthQuality != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "RSP/SPY",
            "Breadth Quality",
            assessment.indicators.breadthQuality!,
            "Equal-Weight vs. Cap-Weight S&P 500 ratio. A rising ratio indicates the rally is broad-based across hundreds of stocks. A falling ratio signals high-concentration fragility, where only a few mega-caps are holding up the index.",
            Icons.layers_rounded,
          ),
        ],
        if (assessment.indicators.globalLeadership != null) ...[
          const SizedBox(height: 12),
          buildIndicatorCard(
            context,
            "FXI",
            "Global Leadership",
            assessment.indicators.globalLeadership!,
            "iShares China Large-Cap ETF (FXI). As the world's second-largest economy and a primary driver of commodities and Emerging Markets, China's credit cycle often leads global risk sentiment by several weeks.",
            Icons.flag_rounded,
            unit: '\$',
          ),
        ],
      ],
    );
  }

  Widget _buildEconomicCycleSection(
      BuildContext context, MacroAssessment assessment) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentPhase = assessment.cyclePhase;

    final phases = [
      (
        name: 'Expansion',
        inflation: '2.4%',
        curve: '+18 bps',
        description:
            'Healthy economic growth, robust liquidity & steepening yield curve.',
        color: Colors.green,
        icon: Icons.trending_up,
      ),
      (
        name: 'Late-Cycle',
        inflation: '3.1%',
        curve: '+2 bps',
        description:
            'Tightening policy, elevated inflation & yield curve flattening.',
        color: Colors.orange,
        icon: Icons.speed,
      ),
      (
        name: 'Recession Watch',
        inflation: '1.8%',
        curve: '-24 bps',
        description:
            'Yield curve inversion, contracting demand & defensive flight to safety.',
        color: Colors.red,
        icon: Icons.warning_amber_rounded,
      ),
    ];

    final activePhaseInfo = phases.firstWhere(
      (p) => p.name.toLowerCase() == currentPhase.toLowerCase(),
      orElse: () => phases[0],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: activePhaseInfo.color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: activePhaseInfo.color.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cyclone, size: 20, color: activePhaseInfo.color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cycle Radar',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: activePhaseInfo.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: activePhaseInfo.color.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  activePhaseInfo.name,
                  style: TextStyle(
                    color: activePhaseInfo.color,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            activePhaseInfo.description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface.withValues(alpha: 0.75),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),
          // 3-Phase Stage Track
          Row(
            children: phases.map((phase) {
              final isCurrent =
                  phase.name.toLowerCase() == currentPhase.toLowerCase();
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding:
                      const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? phase.color.withValues(alpha: 0.18)
                        : colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isCurrent
                          ? phase.color
                          : colorScheme.outline.withValues(alpha: 0.1),
                      width: isCurrent ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        phase.icon,
                        size: 16,
                        color: isCurrent
                            ? phase.color
                            : colorScheme.onSurface.withValues(alpha: 0.4),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        phase.name,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              isCurrent ? FontWeight.bold : FontWeight.w500,
                          color: isCurrent
                              ? phase.color
                              : colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          // Metrics Row: Economic Cycle | Inflation YoY | Yield Curve
          Row(
            children: [
              Expanded(
                child: _buildCycleMetricCard(
                  context,
                  label: 'Economic Cycle',
                  value: assessment.cyclePhase,
                  color: activePhaseInfo.color,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCycleMetricCard(
                  context,
                  label: assessment.officialInflation?.cpiYoY != null
                      ? 'Official CPI'
                      : 'Inflation YoY',
                  value:
                      '${assessment.effectiveInflationYoY.toStringAsFixed(1)}%',
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildCycleMetricCard(
                  context,
                  label: 'Yield Curve',
                  value: assessment.yieldCurveSpreadDisplay,
                  color: Colors.blue,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatMoM(double? mom) {
    if (mom == null) return '';
    final sign = mom >= 0 ? '+' : '';
    return '$sign${mom.toStringAsFixed(2)}% MoM';
  }

  Widget _buildLiveSmartMoneyHeatmap(BuildContext context) {
    final heldSymbols = <String>{};
    try {
      heldSymbols.addAll(
        Provider.of<InstrumentPositionStore>(context, listen: false)
            .items
            .map((p) => p.instrumentObj?.symbol)
            .whereType<String>()
            .map((s) => s.toUpperCase()),
      );
    } catch (_) {}
    try {
      heldSymbols.addAll(
        Provider.of<OptionPositionStore>(context, listen: false)
            .items
            .map((o) => o.symbol.toUpperCase()),
      );
    } catch (_) {}

    Set<String> watchlistSymbols = const {};
    try {
      watchlistSymbols = Provider.of<InstrumentStore>(context, listen: false)
          .items
          .map((i) => i.symbol.toUpperCase())
          .toSet();
    } catch (_) {}

    List<OptionFlowItem> flowItems = const [];
    try {
      flowItems =
          Provider.of<OptionsFlowStore>(context, listen: false).allItems;
    } catch (_) {}

    List<InstrumentOrder> orders = const [];
    List<Quote> quotes = const [];
    try {
      orders = Provider.of<InstrumentOrderStore>(context, listen: false).items;
    } catch (_) {}
    try {
      quotes = Provider.of<QuoteStore>(context, listen: false).items;
    } catch (_) {}
    final observedRetailFlows =
        SmartMoneyConvergenceService.deriveObservedRetailFlows(
      recentOrders: orders,
      optionsFlowItems: flowItems,
      quotes: quotes,
    );

    return StreamBuilder<WhaleWatchAggregate>(
      stream: FirestoreService().streamWhaleWatchAggregate(),
      builder: (context, snapshot) {
        return FutureBuilder<CongressTradingSnapshot>(
          future: CongressTradingService().getTrades(
            userPortfolioSymbols: heldSymbols.toList(),
          ),
          builder: (context, congressSnap) {
            final results =
                SmartMoneyConvergenceService.fromWhaleWatchAggregate(
              snapshot.data,
              heldSymbols: heldSymbols,
              watchlistSymbols: watchlistSymbols,
              optionsFlowItems: flowItems,
              congressTrades: snapshot.data != null
                  ? (congressSnap.data?.trades ?? const [])
                  : const [],
              observedRetailFlows: observedRetailFlows,
            );
            return SmartMoneyDivergenceHeatmapWidget(
              results: results,
              heldSymbols: heldSymbols,
              onNavigateSymbol: brokerageUser != null
                  ? (sym) => _openSymbolFromMacro(context, sym)
                  : null,
            );
          },
        );
      },
    );
  }

  Future<void> _openSymbolFromMacro(
    BuildContext context,
    String symbol,
  ) async {
    final activeUser = brokerageUser;
    if (activeUser == null) return;
    final firestoreService = FirestoreService();
    final instrument = await firestoreService.getInstrument(symbol: symbol);
    if (instrument != null && context.mounted) {
      final svc = activeUser.source == BrokerageSource.demo
          ? DemoService()
          : RobinhoodService();
      final analytics = FirebaseAnalytics.instance;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => InstrumentWidget(
            activeUser,
            svc,
            instrument,
            analytics: analytics,
            observer: FirebaseAnalyticsObserver(analytics: analytics),
            generativeService: GenerativeService(),
            user: user,
            userDocRef: userDocRef,
          ),
        ),
      );
    }
  }

  Widget _buildOfficialInflationCard(
    BuildContext context,
    OfficialInflationData data, {
    double? tipsBreakeven,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cpiStr =
        data.cpiYoY != null ? '${data.cpiYoY!.toStringAsFixed(1)}%' : '--';
    final coreCpiStr = data.coreCpiYoY != null
        ? '${data.coreCpiYoY!.toStringAsFixed(1)}%'
        : '--';
    final corePceStr = data.corePceYoY != null
        ? '${data.corePceYoY!.toStringAsFixed(1)}%'
        : '--';
    final releaseInfo = data.latestReleaseDate != null
        ? '${data.source} · Release ${data.latestReleaseDate}'
        : data.source;
    final direction = data.directionLabel;
    final directionColor = direction == null
        ? colorScheme.onSurfaceVariant
        : (direction.startsWith('Cooling')
            ? Colors.green
            : (direction.startsWith('Heating')
                ? Colors.redAccent
                : colorScheme.onSurfaceVariant));

    final hasFedFunds = data.fedFundsRate != null;
    final fedFundsStr =
        hasFedFunds ? '${data.fedFundsRate!.toStringAsFixed(2)}%' : '--';
    final realRateStr = data.realPolicyRate != null
        ? '${data.realPolicyRate! >= 0 ? '+' : ''}${data.realPolicyRate!.toStringAsFixed(2)}%'
        : '--';
    final realRateColor =
        (data.realPolicyRate ?? 0) >= 0 ? Colors.indigo : Colors.orange;

    final hasComparison = data.cpiYoY != null &&
        tipsBreakeven != null &&
        tipsBreakeven > 0 &&
        tipsBreakeven < 20;
    final spreadBps =
        hasComparison ? ((data.cpiYoY! - tipsBreakeven) * 100).round() : 0;
    final spreadStr = spreadBps >= 0 ? '+$spreadBps bps' : '$spreadBps bps';

    return Semantics(
      container: true,
      label:
          'Official government inflation from ${data.source}. CPI YoY $cpiStr, '
          'Core CPI YoY $coreCpiStr, Core PCE YoY $corePceStr.'
          '${direction != null ? ' Trend $direction.' : ''}'
          '${hasFedFunds ? ' Fed Funds $fedFundsStr, Real Policy Rate $realRateStr.' : ''}'
          '${data.latestReleaseDate != null ? ' Latest release ${data.latestReleaseDate}.' : ''}',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.account_balance_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Official Government Inflation',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (direction != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: directionColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      direction,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: directionColor,
                      ),
                    ),
                  ),
                ],
                if (data.isFallback) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'CACHED',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              releaseInfo,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildCycleMetricCard(
                    context,
                    label: 'CPI YoY',
                    value: cpiStr,
                    sublabel: _formatMoM(data.cpiMoM),
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildCycleMetricCard(
                    context,
                    label: 'Core CPI',
                    value: coreCpiStr,
                    sublabel: _formatMoM(data.coreCpiMoM),
                    color: colorScheme.secondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildCycleMetricCard(
                    context,
                    label: 'Core PCE',
                    value: corePceStr,
                    sublabel: _formatMoM(data.corePceMoM),
                    color: Colors.teal,
                  ),
                ),
              ],
            ),
            if (hasFedFunds) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildCycleMetricCard(
                      context,
                      label: 'Fed Funds',
                      value: fedFundsStr,
                      sublabel: 'Effective Rate',
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildCycleMetricCard(
                      context,
                      label: 'Real Policy Rate',
                      value: realRateStr,
                      sublabel: (data.realPolicyRate ?? 0) >= 0
                          ? 'Restrictive'
                          : 'Accommodative',
                      color: realRateColor,
                    ),
                  ),
                ],
              ),
            ],
            if (hasComparison) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outline.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.compare_arrows_rounded,
                      size: 15,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Official ${data.cpiYoY!.toStringAsFixed(1)}% vs. '
                        '10Y Breakeven ${tipsBreakeven.toStringAsFixed(1)}% '
                        '($spreadStr)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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

  Widget _buildCycleMetricCard(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
    String? sublabel,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              maxLines: 1,
            ),
          ),
          if (sublabel != null && sublabel.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectorBreadthSection(
      BuildContext context, MacroAssessment assessment) {
    final breadth = assessment.sectorBreadth!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final positivePct = (breadth.breadthPositive20dRatio * 100).round();
    final outperfPct = (breadth.breadthOutperformingSpyRatio * 100).round();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.pie_chart_outline_rounded,
                      size: 18, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Sector Velocity & Breadth',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              Text(
                '$positivePct% +20d · $outperfPct% > SPY',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: breadth.sectors.map((s) {
              final color = s.alignment.name == 'leading'
                  ? Colors.green
                  : (s.alignment.name == 'lagging'
                      ? Colors.red
                      : Colors.blueGrey);
              final pct = (s.velocityScore * 100).toStringAsFixed(1);
              return Semantics(
                container: true,
                label:
                    '${s.sectorName} (${s.etf}), ${s.alignment.label}, $pct%',
                child: ExcludeSemantics(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: color.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      '${s.etf} ${s.velocityScore >= 0 ? "+" : ""}$pct%',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildMacroCatalystSection(BuildContext context) {
    final provider = Provider.of<AgenticTradingProvider>(context);
    final blackout = provider.evaluateMacroBlackout();
    final schedule = provider.getUpcomingMacroCatalysts();
    final nowUtc = DateTime.now().toUtc();
    final upcoming = schedule.events
        .where((e) =>
            e.scheduledAtUtc.isAfter(nowUtc.subtract(const Duration(hours: 1))))
        .take(4)
        .toList();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.event_note_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Tier-1 Macro Catalysts (ET)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: blackout.isStaleFallback
                      ? Colors.amber.withValues(alpha: 0.14)
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  schedule.provenanceLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (blackout.isBlackoutActive || blackout.isApproaching) ...[
            const SizedBox(height: 12),
            MacroBlackoutBadge(result: blackout, expanded: true),
          ],
          const SizedBox(height: 12),
          if (upcoming.isEmpty)
            Text(
              'No upcoming Tier-1 macro catalysts in window.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          else
            ...upcoming.map((event) {
              final diff = event.scheduledAtUtc.difference(nowUtc);
              final isLive = diff.inMinutes.abs() <= 30;
              final countdown = isLive
                  ? 'Live'
                  : diff.inHours < 24
                      ? 'In ${diff.inHours}h ${diff.inMinutes % 60}m'
                      : 'In ${diff.inDays}d ${diff.inHours % 24}h';
              return Semantics(
                container: true,
                label: '${event.label}, ${event.easternTimeLabel}, $countdown.',
                child: ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            event.type.code,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                event.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                event.easternTimeLabel,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          countdown,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isLive
                                ? Colors.red
                                : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildSummarySection(
      BuildContext context, MacroAssessment assessment) {
    final statusColor = _getStatusColor(context, assessment.status);
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: statusColor.withValues(alpha: 0.2), width: 2),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          assessment.status == 'RISK_ON'
                              ? Icons.trending_up
                              : assessment.status == 'RISK_OFF'
                                  ? Icons.trending_down
                                  : Icons.trending_flat,
                          color: statusColor,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text('Current Regime',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(width: 4),
                        Tooltip(
                          triggerMode: TooltipTriggerMode.tap,
                          message: _getRegimeTooltip(assessment.status),
                          child: Icon(Icons.info_outline,
                              size: 14,
                              color: statusColor.withValues(alpha: 0.6)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            assessment.status,
                            style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w900,
                                fontSize: 18),
                          ),
                          Text(
                            assessment.statusFriendlyTitle,
                            style: TextStyle(
                              color: statusColor.withValues(alpha: 0.9),
                              fontWeight: FontWeight.w500,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Macro Score',
                          style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(width: 4),
                      Tooltip(
                        triggerMode: TooltipTriggerMode.tap,
                        message:
                            "Composite score (0-100) based on all 20 indicators. Higher values indicate a more favorable 'Risk-On' environment.",
                        child: Icon(Icons.info_outline,
                            size: 14,
                            color: statusColor.withValues(alpha: 0.6)),
                      ),
                    ],
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(
                        begin: 0, end: assessment.score.toDouble()),
                    duration: const Duration(seconds: 1),
                    builder: (context, value, child) {
                      return FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${value.toInt()}/100',
                          style: Theme.of(context)
                              .textTheme
                              .headlineMedium
                              ?.copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 140,
            width: 140,
            child: Stack(
              children: [
                Center(
                  child: CustomPaint(
                    size: const Size(140, 140),
                    painter: _MacroScoreGaugePainter(
                      score: assessment.score.toDouble(),
                      color: statusColor,
                      backgroundColor: statusColor.withValues(alpha: 0.05),
                    ),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${assessment.score}',
                        style:
                            Theme.of(context).textTheme.headlineLarge?.copyWith(
                                  color: statusColor,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 40,
                                ),
                      ),
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${assessment.confidence}% CONF',
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: statusColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 9,
                                  ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'POINTS',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: statusColor.withValues(alpha: 0.6),
                              fontWeight: FontWeight.bold,
                              letterSpacing: 2,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          // Confidence and Signal Divergence Section
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  statusColor.withValues(alpha: 0.05),
                  colorScheme.surface,
                ],
              ),
              border: Border.all(color: statusColor.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Summary Stats Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildSummaryStat(
                        context,
                        "Confidence",
                        "${assessment.confidence}%",
                        _getConfidenceColor(assessment.confidence)),
                    Container(
                        height: 30,
                        width: 1,
                        color: colorScheme.outline.withValues(alpha: 0.1)),
                    _buildSummaryStat(
                        context,
                        "Volatility",
                        assessment.indicators.vix.value != null
                            ? assessment.indicators.vix.value! < 20
                                ? "LOW"
                                : "HIGH"
                            : "--",
                        assessment.indicators.vix.signal == 'BULLISH'
                            ? Colors.green
                            : Colors.red),
                    Container(
                        height: 30,
                        width: 1,
                        color: colorScheme.outline.withValues(alpha: 0.1)),
                    _buildSummaryStat(
                        context,
                        "Momentum",
                        assessment.indicators.marketTrend.momentum
                                ?.split(' ')
                                .first ??
                            "Neutral",
                        _getStatusColor(
                            context, assessment.indicators.marketTrend.signal)),
                  ],
                ),
                const Divider(height: 24),
                // Signal Breadth
                _buildSignalDistribution(context, assessment),
                const SizedBox(height: 20),
                // Guidance Section
                _buildSummaryGuidance(context, assessment),
                // const SizedBox(height: 20),
                // Confidence Meter

                // Redundant with pillar indicators below
                // Row(
                //   children: [
                //     Icon(Icons.info_outline,
                //         size: 14, color: statusColor.withValues(alpha: 0.6)),
                //     const SizedBox(width: 8),
                //     Flexible(
                //       child: Text(
                //         assessment.reason,
                //         style: Theme.of(context).textTheme.bodySmall?.copyWith(
                //               color:
                //                   colorScheme.onSurface.withValues(alpha: 0.7),
                //               fontStyle: FontStyle.italic,
                //               height: 1.3,
                //             ),
                //       ),
                //     ),
                //   ],
                // ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryGuidance(
      BuildContext context, MacroAssessment assessment) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      width: double.infinity,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                "Guidance",
                style: TextStyle(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _getStrategyImplication(assessment.status),
            style:
                Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }

  Color _getConfidenceColor(int confidence) {
    if (confidence >= 80) return Colors.green;
    if (confidence >= 60) return Colors.blue;
    if (confidence >= 40) return Colors.orange;
    return Colors.red;
  }

  Widget _buildSummaryStat(
      BuildContext context, String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildSignalDistribution(
      BuildContext context, MacroAssessment assessment) {
    final colorScheme = Theme.of(context).colorScheme;
    int bullish = 0;
    int neutral = 0;
    int bearish = 0;

    final signals = [
      assessment.indicators.vix.signal,
      assessment.indicators.tnx.signal,
      assessment.indicators.marketTrend.signal,
      if (assessment.indicators.technologyLeadership != null)
        assessment.indicators.technologyLeadership!.signal,
      if (assessment.indicators.yieldCurve != null)
        assessment.indicators.yieldCurve!.signal,
      if (assessment.indicators.putCallRatio != null)
        assessment.indicators.putCallRatio!.signal,
      if (assessment.indicators.btc != null) assessment.indicators.btc!.signal,
      if (assessment.indicators.hyg != null) assessment.indicators.hyg!.signal,
      if (assessment.indicators.dxy != null) assessment.indicators.dxy!.signal,
      if (assessment.indicators.gold != null)
        assessment.indicators.gold!.signal,
      if (assessment.indicators.oil != null) assessment.indicators.oil!.signal,
      if (assessment.indicators.advDecline != null)
        assessment.indicators.advDecline!.signal,
      if (assessment.indicators.riskAppetite != null)
        assessment.indicators.riskAppetite!.signal,
      if (assessment.indicators.creditSpreads != null)
        assessment.indicators.creditSpreads!.signal,
      if (assessment.indicators.globalRisk != null)
        assessment.indicators.globalRisk!.signal,
      if (assessment.indicators.copper != null)
        assessment.indicators.copper!.signal,
      if (assessment.indicators.interestRateVol != null)
        assessment.indicators.interestRateVol!.signal,
      if (assessment.indicators.bankingHealth != null)
        assessment.indicators.bankingHealth!.signal,
      if (assessment.indicators.breadthQuality != null)
        assessment.indicators.breadthQuality!.signal,
      if (assessment.indicators.globalLeadership != null)
        assessment.indicators.globalLeadership!.signal,
    ];

    for (var s in signals) {
      if (s == 'BULLISH' || s == 'RISK_ON') {
        bullish++;
      } else if (s == 'BEARISH' || s == 'RISK_OFF') {
        bearish++;
      } else {
        neutral++;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Text(
                  "Signal Breadth",
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(width: 4),
                Tooltip(
                  triggerMode: TooltipTriggerMode.tap,
                  message:
                      "Shows the internal alignment of all 20 indicators. High 'Signal Breadth' (more Bullish than Bearish) confirms the strength of the current regime.",
                  child: Icon(Icons.info_outline,
                      size: 14,
                      color: colorScheme.onSurface.withValues(alpha: 0.4)),
                ),
              ],
            ),
            Text(
              "$bullish Bull / $bearish Bear",
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                if (bullish > 0)
                  Expanded(
                    flex: bullish,
                    child: Container(color: Colors.green),
                  ),
                if (neutral > 0)
                  Expanded(
                    flex: neutral,
                    child: Container(color: Colors.amber),
                  ),
                if (bearish > 0)
                  Expanded(
                    flex: bearish,
                    child: Container(color: Colors.red),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailedIndicatorCard(BuildContext context, String symbol,
      String name, MacroIndicator indicator, String description, IconData icon,
      {String? unit,
      required Map<MacroIndicator, VoidCallback> indicatorDetailActions}) {
    final color = _getStatusColor(context, indicator.signal);
    final colorScheme = Theme.of(context).colorScheme;

    void showDetails() {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(icon, color: color, size: 32),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color:
                                    colorScheme.outline.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                symbol,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w900,
                                  color: colorScheme.onSurface
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    "Analysis & Impact",
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  _buildWeightBadge(context, symbol),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                description,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.8),
                      height: 1.5,
                    ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStatTile(
                    context,
                    "Current Value",
                    unit == '\$'
                        ? '\$${indicator.value?.toStringAsFixed(2) ?? '--'}'
                        : "${indicator.value?.toStringAsFixed(2) ?? '--'}${unit ?? ''}",
                    colorScheme.onSurface,
                  ),
                  _buildStatTile(
                    context,
                    "Current Signal",
                    indicator.signal,
                    color,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStatTile(
                    context,
                    "Market Trend",
                    indicator.trend,
                    colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                  if (indicator.momentum != null)
                    _buildStatTile(
                      context,
                      "Momentum",
                      indicator.momentum!,
                      color,
                    ),
                ],
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      );
    }

    indicatorDetailActions[indicator] = showDetails;

    return GestureDetector(
      onTap: showDetails,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
          border: Border.all(color: color.withValues(alpha: 0.2)),
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: 0.05),
              colorScheme.surface,
            ],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: color, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: colorScheme.outline
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    symbol,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: colorScheme.onSurface
                                          .withValues(alpha: 0.9),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                if (indicator.trend != 'Unknown') ...[
                                  Icon(
                                    indicator.trend
                                                .toUpperCase()
                                                .contains('UP') ||
                                            indicator.trend
                                                .toUpperCase()
                                                .contains('RISING')
                                        ? Icons.trending_up_rounded
                                        : indicator.trend
                                                    .toUpperCase()
                                                    .contains('DOWN') ||
                                                indicator.trend
                                                    .toUpperCase()
                                                    .contains('FALLING')
                                            ? Icons.trending_down_rounded
                                            : Icons.trending_flat_rounded,
                                    size: 14,
                                    color: color.withValues(alpha: 0.7),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  indicator.trend,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: colorScheme.onSurface
                                            .withValues(alpha: 0.6),
                                        fontWeight: FontWeight.w500,
                                      ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          unit == '\$'
                              ? '\$${indicator.value?.toStringAsFixed(2) ?? '--'}'
                              : "${indicator.value?.toStringAsFixed(2) ?? '--'}${unit ?? ''}",
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: colorScheme.onSurface,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                          border:
                              Border.all(color: color.withValues(alpha: 0.3))),
                      child: Text(
                        indicator.signal,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: color,
                          letterSpacing: 0.5,
                        ),
                      ),
                    )
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.85),
                    height: 1.4,
                  ),
            ),
            if (indicator.momentum != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.speed_rounded, size: 14, color: color),
                    const SizedBox(width: 6),
                    Text(
                      "Momentum: ",
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                    Text(
                      indicator.momentum!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color,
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

  Widget _buildStatTile(
      BuildContext context, String label, String value, Color valueColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  Widget _buildAllocationCard(
      BuildContext context, AssetAllocation allocation) {
    final colorScheme = Theme.of(context).colorScheme;
    final canNavigateToRebalancing = user != null &&
        userDocRef != null &&
        brokerageUser != null &&
        brokerageUser!.accounts.isNotEmpty;

    // Parse percentages for the chart
    double equityVal =
        double.tryParse(allocation.equity.replaceAll('%', '')) ?? 0;
    double fixedVal =
        double.tryParse(allocation.fixedIncome.replaceAll('%', '')) ?? 0;
    double cashVal = double.tryParse(allocation.cash.replaceAll('%', '')) ?? 0;
    double commodityVal =
        double.tryParse(allocation.commodities.replaceAll('%', '')) ?? 0;

    final data = [
      _AllocationData('Equity', equityVal, Colors.blue),
      _AllocationData('Fixed Inc', fixedVal, Colors.purple),
      _AllocationData('Cash', cashVal, Colors.green),
      _AllocationData('Cmdty', commodityVal, Colors.orange),
    ].where((d) => d.value > 0).toList();

    final seriesList = [
      charts.Series<_AllocationData, String>(
        id: 'Allocation',
        domainFn: (_AllocationData d, _) => d.label,
        measureFn: (_AllocationData d, _) => d.value,
        colorFn: (_AllocationData d, _) =>
            charts.ColorUtil.fromDartColor(d.color),
        data: data,
        labelAccessorFn: (_AllocationData d, _) => '${d.value.toInt()}%',
      )
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                height: 110,
                width: 110,
                child: charts.PieChart<String>(
                  seriesList,
                  animate: false,
                  defaultRenderer: charts.ArcRendererConfig<String>(
                    arcWidth: 28,
                    arcRendererDecorators: [
                      charts.ArcLabelDecorator<String>(
                        labelPosition: charts.ArcLabelPosition.inside,
                      )
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    _buildAllocationRow(
                        context, "Equity", allocation.equity, Colors.blue),
                    _buildAllocationRow(context, "Fixed Inc",
                        allocation.fixedIncome, Colors.purple),
                    _buildAllocationRow(
                        context, "Cash", allocation.cash, Colors.green),
                    _buildAllocationRow(context, "Commodities",
                        allocation.commodities, Colors.orange),
                  ],
                ),
              ),
            ],
          ),
          if (canNavigateToRebalancing) ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => _applyToRebalancing(context, allocation),
                icon: const Icon(Icons.balance, size: 18),
                label: const Text('Apply to Rebalancing'),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _applyToRebalancing(BuildContext context, AssetAllocation allocation) {
    // Parse percentages and convert to 0-1 range
    final Map<String, double> macroAllocation = {
      'Stocks':
          (double.tryParse(allocation.equity.replaceAll('%', '')) ?? 0) / 100,
      'Fixed Income':
          (double.tryParse(allocation.fixedIncome.replaceAll('%', '')) ?? 0) /
              100,
      'Cash': (double.tryParse(allocation.cash.replaceAll('%', '')) ?? 0) / 100,
      'Crypto':
          (double.tryParse(allocation.commodities.replaceAll('%', '')) ?? 0) /
              100,
      'Options': 0.0,
    };

    // Navigate to rebalancing widget with pre-populated allocation
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RebalancingWidget(
          user: user!,
          userDocRef: userDocRef!,
          account: brokerageUser!.accounts.first,
          initialAssetAllocation: macroAllocation,
          applyMacroGuidance: true,
        ),
      ),
    );
  }

  Widget _buildAllocationRow(
      BuildContext context, String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildDivergenceSection(
      BuildContext context, MacroAssessment assessment) {
    final div = assessment.signalDivergence;
    final total = div.bullishCount + div.bearishCount + div.neutralCount;
    if (total == 0) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              "Signal Composition",
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              triggerMode: TooltipTriggerMode.tap,
              message:
                  "Aggregated view of all active signals. Conflict (Divergence) occurs when key indicators like VIX and SPY move in unexpected directions together, signaling potential instability.",
              child: Icon(Icons.info_outline,
                  size: 14,
                  color: colorScheme.onSurface.withValues(alpha: 0.4)),
            ),
            const Spacer(),
            if (div.isConflicted)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.compare_arrows, size: 12, color: Colors.orange),
                    SizedBox(width: 4),
                    Text(
                      "DIVERGENCE DETECTED",
                      style: TextStyle(
                          color: Colors.orange,
                          fontSize: 8,
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                if (div.bullishCount > 0)
                  Expanded(
                    flex: div.bullishCount,
                    child: Container(color: Colors.green),
                  ),
                if (div.neutralCount > 0)
                  Expanded(
                    flex: div.neutralCount,
                    child: Container(color: Colors.amber),
                  ),
                if (div.bearishCount > 0)
                  Expanded(
                    flex: div.bearishCount,
                    child: Container(color: Colors.red),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildDivLabel(context, "Bullish", div.bullishCount, Colors.green),
            _buildDivLabel(context, "Neutral", div.neutralCount, Colors.amber),
            _buildDivLabel(context, "Bearish", div.bearishCount, Colors.red),
          ],
        ),
        if (div.isConflicted) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.warning_rounded,
                    color: Colors.orange, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "Mixed signals detected. Traditional correlations are decoupling, which often happens at major market turning points or during 'volatility expansion' regimes.",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.orange,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDivLabel(
      BuildContext context, String label, int count, Color color) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          "$label ($count)",
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.7),
                fontSize: 10,
              ),
        ),
      ],
    );
  }

  Widget _buildWeightBadge(BuildContext context, String symbol) {
    // Weights from backend (MACRO_WEIGHTS)
    final weights = {
      'VIX': 15,
      'SPY': 15,
      'TNX': 10,
      'CURV': 10,
      'HYG': 8,
      'PCCR': 8,
      'NYA': 6,
      'IWM': 6,
      'LQD': 5,
      'BTC': 4,
      'HG=F': 3,
      'COPX': 3,
      'EEM': 2,
      'GOLD': 2,
      'OIL': 2,
      'DXY': 1,
      '^MOVE': 1,
      'MOVE': 1,
      'KRE': 1,
      'RSP/SPY': 1,
      'RSP': 1,
    };

    final weight = weights[symbol];
    if (weight == null) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final bool isHighWeight = weight >= 10;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isHighWeight
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isHighWeight
              ? colorScheme.primary.withValues(alpha: 0.3)
              : colorScheme.outline.withValues(alpha: 0.1),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isHighWeight ? Icons.anchor : Icons.scale,
            size: 14,
            color: isHighWeight
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            "Weight: $weight%",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: isHighWeight
                  ? colorScheme.onPrimaryContainer
                  : colorScheme.onSurface,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIndicatorHeatmap(BuildContext context,
      MacroAssessment assessment, Map<MacroIndicator, VoidCallback> actions) {
    final Map<String, MacroIndicator?> indicatorsMap = {
      'VIX': assessment.indicators.vix,
      'TNX': assessment.indicators.tnx,
      'SPY': assessment.indicators.marketTrend,
      'QQQ': assessment.indicators.technologyLeadership,
      'CURV': assessment.indicators.yieldCurve,
      'PCR': assessment.indicators.putCallRatio,
      'BTC': assessment.indicators.btc,
      'HYG': assessment.indicators.hyg,
      'DXY': assessment.indicators.dxy,
      'GOLD': assessment.indicators.gold,
      'OIL': assessment.indicators.oil,
      'NYA': assessment.indicators.advDecline,
      'IWM': assessment.indicators.riskAppetite,
      'LQD': assessment.indicators.creditSpreads,
      'EEM': assessment.indicators.globalRisk,
      'COP': assessment.indicators.copper,
      'MOVE': assessment.indicators.interestRateVol,
      'KRE': assessment.indicators.bankingHealth,
      'RSP': assessment.indicators.breadthQuality,
      'FXI': assessment.indicators.globalLeadership,
    };

    final children = <Widget>[];
    indicatorsMap.forEach((key, value) {
      if (value != null) {
        final color = _getStatusColor(context, value.signal);
        final bool isBullish =
            value.signal == 'BULLISH' || value.signal == 'RISK_ON';
        final bool isBearish =
            value.signal == 'BEARISH' || value.signal == 'RISK_OFF';

        children.add(
          Tooltip(
            message: '${value.signal}: ${value.trend}',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => actions[value]?.call(),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        color.withValues(
                            alpha: isBullish || isBearish ? 0.25 : 0.1),
                        color.withValues(alpha: 0.05),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: color.withValues(
                          alpha: isBullish || isBearish ? 0.5 : 0.2),
                      width: isBullish || isBearish ? 1.2 : 0.8,
                    ),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          key,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 1),
                        if (value.value != null)
                          Text(
                            key == 'SPY' ||
                                    key == 'BTC' ||
                                    key == 'DXY' ||
                                    key == 'NYA' ||
                                    key == 'VIX' ||
                                    key == 'OIL' ||
                                    key == 'GOLD'
                                ? (value.value! > 1000
                                    ? '${(value.value! / 1000).toStringAsFixed(1)}k'
                                    : value.value!.toStringAsFixed(
                                        value.value! < 10 ? 1 : 0))
                                : value.value!.toStringAsFixed(1),
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }
    });

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 5,
      mainAxisSpacing: 4,
      crossAxisSpacing: 4,
      childAspectRatio: 1.3,
      children: children,
    );
  }

  Widget _buildMacroHistoryChart(
      BuildContext context, List<MacroAssessment> history) {
    if (history.isEmpty) return const SizedBox.shrink();
    return _MacroScoreTimeline(history: history);
  }

  Widget _buildSectorCard(BuildContext context, String title,
      List<String> sectors, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                title,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...sectors.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  "• $s",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                ),
              )),
        ],
      ),
    );
  }

  String _getStrategyImplication(String status) {
    switch (status) {
      case 'RISK_ON':
        return "Market conditions are favorable. Focus on growth assets, aggressive entry strategies, and larger position sizes. Consider selling puts on pullbacks.";
      case 'RISK_OFF':
        return "High risk environment. Prioritize capital preservation. Increase cash levels, use tighter stop losses, and consider hedging with puts or inverse ETFs.";
      default:
        return "Neutral regime. Expect range-bound action. Focus on high-quality setups and income-generating strategies like covered calls or iron condors.";
    }
  }

  void _showAboutDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final colorScheme = Theme.of(context).colorScheme;
        final textTheme = Theme.of(context).textTheme;

        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.5,
          maxChildSize: 0.96,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(32),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Icon(Icons.psychology,
                                    color: colorScheme.primary, size: 32),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text("Macro Analysis",
                                        style: textTheme.headlineSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.bold)),
                                    Text("Methodology & Regime Insights",
                                        style: textTheme.bodySmall?.copyWith(
                                            color: colorScheme.secondary)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 48),

                          // How it Works Section with subtle background
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.auto_awesome,
                                        size: 20, color: colorScheme.primary),
                                    const SizedBox(width: 8),
                                    Text("The Macro Engine",
                                        style: textTheme.titleMedium?.copyWith(
                                            fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  "RealizeAlpha's proprietary engine synthesizes 20 institutional-grade indicators into a single actionable signal. It continuously monitors the 'Market Regime'—the underlying DNA of price action—to distinguish between sustainable trends and trap-filled environments.",
                                  style: textTheme.bodyMedium
                                      ?.copyWith(height: 1.5),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 32),

                          Text("Regime Classifications",
                              style: textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold, fontSize: 18)),
                          const SizedBox(height: 8),
                          Text("How we quantify market risk and opportunity",
                              style: textTheme.bodySmall),
                          const SizedBox(height: 20),
                          _buildRegimeItem(
                              context,
                              "RISK ON",
                              "SCORE: 60 - 100",
                              _getStatusColor(context, "RISK_ON"),
                              "Constructive environment. High correlation between price and market internals. Volatility is compressed, and credit spreads are tightening. Focus on growth and aggressive accumulation."),
                          _buildRegimeItem(
                              context,
                              "NEUTRAL",
                              "SCORE: 41 - 59",
                              _getStatusColor(context, "NEUTRAL"),
                              "Transition phase. Indicators are Divergent (e.g., price is up but breadth is down). Expect high rotation, 'sawtooth' price action, and sector-specific performance. Capital preservation starts becoming priority."),
                          _buildRegimeItem(
                              context,
                              "RISK OFF",
                              "SCORE: 0 - 40",
                              _getStatusColor(context, "RISK_OFF"),
                              "Defensive environment. Systemic stress detected in credit or volatility. Trend persistence is low. Focus on hedging, cash positions, and reducing beta exposure. Avoid 'dip-buying' until internals stabilize."),

                          const Divider(height: 48),

                          Text("Core Analysis Pillars",
                              style: textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold, fontSize: 18)),
                          const SizedBox(height: 20),
                          _buildPillarItem(
                              context,
                              Icons.speed,
                              "Volatility Multi-Asset",
                              "Analyzes VIX (Equities), MOVE (Bonds), and GVZ (Gold) to detect cross-asset fear levels and regime shifts."),
                          _buildPillarItem(
                              context,
                              Icons.trending_up,
                              "Credit & Liquidity Pulse",
                              "Monitors Junk Bond spreads (HYG) and the Yield Curve (10Y-2Y) to track systemic liquidity and recession probability."),
                          _buildPillarItem(
                              context,
                              Icons.grid_view_rounded,
                              "Trend Breadth internals",
                              "Uses NYSE Advance-Decline, New Highs/Lows, and Volatility Skew to verify if the 'majority' of stocks are participating."),
                          _buildPillarItem(
                              context,
                              Icons.pie_chart_rounded,
                              "Contrarian & Sentiment",
                              "Tracks extreme Put/Call ratios and Dark Pool positioning to identify potential exhaustion and reversal points."),

                          const Divider(height: 48),

                          Text("Tactical Strategy Guide",
                              style: textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold, fontSize: 18)),
                          const SizedBox(height: 20),
                          _buildStrategyGuideItem(
                            context,
                            "Bullish (Risk-On)",
                            "Market favors momentum. Strategies: Long Calls, Bull Call Spreads, and Selling OTM Puts on quality names. Overweight Technology and Cyclicals.",
                            Colors.green,
                          ),
                          _buildStrategyGuideItem(
                            context,
                            "Bearish (Risk-Off)",
                            "Market favors defensive posture. Strategies: Bear Put Spreads, Long Puts, and moving to T-Bills/Cash. Focus on Utilities and Consumer Staples.",
                            Colors.red,
                          ),
                          _buildStrategyGuideItem(
                            context,
                            "Choppy (Neutral)",
                            "Market favors range-bound income. Strategies: Iron Condors, Calendar Spreads, and Butterfly Spreads. Focus on high-quality 'Value' stocks.",
                            Colors.orange,
                          ),

                          const SizedBox(height: 40),
                          _buildRiskDisclaimer(context),
                          const SizedBox(height: 32),

                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: () => Navigator.pop(context),
                              style: FilledButton.styleFrom(
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                                padding: const EdgeInsets.all(20),
                                backgroundColor: colorScheme.primaryContainer,
                                foregroundColor: colorScheme.onPrimaryContainer,
                              ),
                              child: const Text("Understand Regime",
                                  style:
                                      TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRegimeItem(BuildContext context, String title, String range,
      Color color, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Text(
              range,
              style: TextStyle(
                  color: color, fontWeight: FontWeight.bold, fontSize: 10),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w900,
                        fontSize: 12)),
                Text(description, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillarItem(
      BuildContext context, IconData icon, String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(description, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(BuildContext context, String? status) {
    status = status?.toUpperCase();
    final isLight = Theme.of(context).brightness == Brightness.light;
    if (status == 'RISK_ON' ||
        status == 'BULLISH' ||
        status == 'BULL' ||
        status == 'OVERWEIGHT') {
      return isLight ? Colors.green.shade700 : Colors.green;
    } else if (status == 'RISK_OFF' ||
        status == 'BEARISH' ||
        status == 'BEAR' ||
        status == 'UNDERWEIGHT') {
      return isLight ? Colors.red.shade700 : Colors.red;
    } else {
      return isLight ? Colors.orange.shade800 : Colors.amber;
    }
  }

  Widget _buildStrategyGuideItem(
      BuildContext context, String title, String strategy, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 4),
            Text(strategy,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(height: 1.3)),
          ],
        ),
      ),
    );
  }

  Widget _buildRiskDisclaimer(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              "Macro signals are probabilistic. Market conditions can shift rapidly. External events (economic prints, geopolitics) may override regime status.",
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.error,
                    fontStyle: FontStyle.italic,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  String _getRegimeTooltip(String status) {
    switch (status.toUpperCase()) {
      case 'RISK_ON':
      case 'BULLISH':
        return "Constructive Regime: Indicators are aligned for trend persistence. Volatility is low, credit flows are positive, and breadth is broad. Focus: Aggressive Growth.";
      case 'RISK_OFF':
      case 'BEARISH':
        return "Defensive Regime: Systemic stress detected. High yields, rising fear (VIX), and narrow breadth suggest significant downside risk. Focus: Hedging & Capital Preservation.";
      case 'NEUTRAL':
      case 'CHOPPY':
        return "Transition Regime: Conflicting signals. Price may be rising while internals deteriorate. Expect high sector rotation and sawtooth action. Focus: Range-bound income.";
      default:
        return "Undetermined Regime: Market is searching for clear direction. Monitor for divergence in key pillars like Credit and Volatility.";
    }
  }
}

enum _ScoreTimelineRange {
  sevenDays,
  fourteenDays,
  thirtyDays,
  ninetyDays,
  oneYear,
}

class _MacroScoreTimeline extends StatefulWidget {
  const _MacroScoreTimeline({required this.history});

  final List<MacroAssessment> history;

  @override
  State<_MacroScoreTimeline> createState() => _MacroScoreTimelineState();
}

class _MacroScoreTimelineState extends State<_MacroScoreTimeline> {
  static const _eventChipWidth = 118.0;
  static const _eventChipSpacing = 6.0;

  final ScrollController _eventScrollController = ScrollController();
  _ScoreTimelineRange _range = _ScoreTimelineRange.thirtyDays;
  MacroAssessment? _selectedAssessment;
  _MacroTimelineEvent? _selectedEvent;

  @override
  void initState() {
    super.initState();
    final events = _buildEvents(_historyForRange(_range));
    if (events.isNotEmpty) {
      _selectedEvent = events.last;
      _selectedAssessment = events.last.assessment;
      _scrollToEvent(events.last, events);
    }
  }

  @override
  void dispose() {
    _eventScrollController.dispose();
    super.dispose();
  }

  List<MacroAssessment> get _sortedHistory {
    final sorted = List<MacroAssessment>.from(widget.history);
    sorted.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return sorted;
  }

  List<MacroAssessment> _historyForRange(_ScoreTimelineRange range) {
    final sorted = _sortedHistory;
    if (sorted.isEmpty) return sorted;

    final days = switch (range) {
      _ScoreTimelineRange.sevenDays => 7,
      _ScoreTimelineRange.fourteenDays => 14,
      _ScoreTimelineRange.thirtyDays => 30,
      _ScoreTimelineRange.ninetyDays => 90,
      _ScoreTimelineRange.oneYear => 365,
    };
    final cutoff = sorted.last.timestamp.subtract(Duration(days: days));
    return sorted
        .where((assessment) => !assessment.timestamp.isBefore(cutoff))
        .toList();
  }

  void _selectRange(_ScoreTimelineRange range) {
    final filtered = _historyForRange(range);
    setState(() {
      _range = range;
      _selectedAssessment = filtered.isEmpty ? null : filtered.last;
      _selectedEvent = null;
    });

    final (targetLimit, targetDays) = switch (range) {
      _ScoreTimelineRange.sevenDays => (30, 7),
      _ScoreTimelineRange.fourteenDays => (30, 14),
      _ScoreTimelineRange.thirtyDays => (45, 30),
      _ScoreTimelineRange.ninetyDays => (120, 90),
      _ScoreTimelineRange.oneYear => (400, 365),
    };
    if (range == _ScoreTimelineRange.ninetyDays ||
        range == _ScoreTimelineRange.oneYear) {
      try {
        final provider =
            Provider.of<AgenticTradingProvider>(context, listen: false);
        if (provider.macroHistoryLoadedLimit < targetLimit) {
          provider.fetchMacroHistory(
            limit: targetLimit,
            days: targetDays,
          );
        }
      } on ProviderNotFoundException {
        // Ignore when rendered in isolated widget tests without provider.
      }
    }
  }

  void _onSelectionChanged(charts.SelectionModel<DateTime> model) {
    if (!model.hasDatumSelection) return;
    final assessmentSelection = model.selectedDatum
        .map((selection) => selection.datum)
        .whereType<MacroAssessment>()
        .firstOrNull;
    if (assessmentSelection != null) {
      final history = _historyForRange(_range);
      final eventSelection = _eventNearAssessment(
        assessmentSelection,
        history,
        _buildEvents(history),
      );
      final resolvedAssessment =
          eventSelection?.assessment ?? assessmentSelection;
      if (resolvedAssessment == _selectedAssessment &&
          eventSelection?.assessment.timestamp ==
              _selectedEvent?.assessment.timestamp) {
        return;
      }
      setState(() {
        _selectedAssessment = resolvedAssessment;
        _selectedEvent = eventSelection;
      });
      if (eventSelection != null) {
        _scrollToEvent(eventSelection, _buildEvents(history));
      }
    }
  }

  void _scrollToEvent(
    _MacroTimelineEvent event,
    List<_MacroTimelineEvent> events,
  ) {
    final eventIndex = events.indexWhere(
      (item) => item.assessment.timestamp == event.assessment.timestamp,
    );
    if (eventIndex == -1) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_eventScrollController.hasClients) return;
      final position = _eventScrollController.position;
      final itemOffset = eventIndex * (_eventChipWidth + _eventChipSpacing);
      final centeredOffset =
          itemOffset - (position.viewportDimension - _eventChipWidth) / 2;
      final targetOffset = centeredOffset
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      _eventScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  _MacroTimelineEvent? _eventNearAssessment(
    MacroAssessment assessment,
    List<MacroAssessment> history,
    List<_MacroTimelineEvent> events,
  ) {
    final selectedIndex = history.indexWhere(
      (item) => item.timestamp == assessment.timestamp,
    );
    if (selectedIndex == -1) return null;

    _MacroTimelineEvent? nearestEvent;
    var nearestDistance = 2;
    for (final event in events) {
      final eventIndex = history.indexWhere(
        (item) => item.timestamp == event.assessment.timestamp,
      );
      if (eventIndex == -1) continue;
      final distance = (eventIndex - selectedIndex).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestEvent = event;
      }
    }
    return nearestEvent;
  }

  void _selectEvent(_MacroTimelineEvent event) {
    setState(() {
      _selectedAssessment = event.assessment;
      _selectedEvent = event;
    });
  }

  List<_MacroTimelineEvent> _buildEvents(List<MacroAssessment> history) {
    final events = <_MacroTimelineEvent>[];
    for (var index = 1; index < history.length; index++) {
      final previous = history[index - 1];
      final current = history[index];
      final scoreChange = current.score - previous.score;
      final statusChanged = current.status != previous.status;
      final previousIndicators = _indicatorMap(previous.indicators);
      final currentIndicators = _indicatorMap(current.indicators);
      final indicatorChanges = <String>[];

      for (final entry in currentIndicators.entries) {
        final previousIndicator = previousIndicators[entry.key];
        final currentIndicator = entry.value;
        if (previousIndicator == null || currentIndicator == null) continue;
        if (previousIndicator.signal == currentIndicator.signal) continue;

        final previousValue = previousIndicator.value;
        final currentValue = currentIndicator.value;
        final valueChange = previousValue != null && currentValue != null
            ? ' (${_formatIndicatorValue(previousValue)} to ${_formatIndicatorValue(currentValue)})'
            : '';
        indicatorChanges.add(
          '${entry.key}: ${previousIndicator.signal.replaceAll('_', ' ')} to ${currentIndicator.signal.replaceAll('_', ' ')}$valueChange',
        );
      }

      if (!statusChanged &&
          scoreChange.abs() < 10 &&
          indicatorChanges.isEmpty) {
        continue;
      }

      events.add(_MacroTimelineEvent(
        previousAssessment: previous,
        assessment: current,
        title: statusChanged
            ? '${previous.status.replaceAll('_', ' ')} to ${current.status.replaceAll('_', ' ')}'
            : indicatorChanges.length == 1
                ? '${indicatorChanges.first.split(':').first} signal changed'
                : indicatorChanges.isNotEmpty
                    ? '${indicatorChanges.length} indicator signals changed'
                    : scoreChange > 0
                        ? 'Score increased sharply'
                        : 'Score decreased sharply',
        summary:
            'Score ${previous.score} to ${current.score} (${scoreChange >= 0 ? '+' : ''}$scoreChange)',
        indicatorChanges: indicatorChanges,
      ));
    }
    return events;
  }

  Map<String, MacroIndicator?> _indicatorMap(MacroIndicators indicators) => {
        'VIX': indicators.vix,
        'TNX': indicators.tnx,
        'SPY': indicators.marketTrend,
        'QQQ': indicators.technologyLeadership,
        'CURV': indicators.yieldCurve,
        'PCR': indicators.putCallRatio,
        'BTC': indicators.btc,
        'HYG': indicators.hyg,
        'DXY': indicators.dxy,
        'GOLD': indicators.gold,
        'OIL': indicators.oil,
        'NYA': indicators.advDecline,
        'IWM': indicators.riskAppetite,
        'LQD': indicators.creditSpreads,
        'EEM': indicators.globalRisk,
        'COP': indicators.copper,
        'MOVE': indicators.interestRateVol,
        'KRE': indicators.bankingHealth,
        'RSP': indicators.breadthQuality,
        'FXI': indicators.globalLeadership,
      };

  String _formatIndicatorValue(double value) {
    final magnitude = value.abs();
    if (magnitude >= 1000) return value.toStringAsFixed(0);
    if (magnitude >= 10) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }

  void _showEventDetails(BuildContext context, _MacroTimelineEvent event) {
    final colorScheme = Theme.of(context).colorScheme;
    final assessment = event.assessment;
    final divergence = assessment.signalDivergence;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.event_note, color: colorScheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat.yMMMd()
                              .add_jm()
                              .format(assessment.timestamp),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(event.summary,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildEventMetric(
                    context,
                    'Regime',
                    assessment.status.replaceAll('_', ' '),
                  ),
                  _buildEventMetric(
                      context, 'Score', '${assessment.score}/100'),
                  _buildEventMetric(
                      context, 'Confidence', '${assessment.confidence}%'),
                  _buildEventMetric(
                    context,
                    'Breadth',
                    '${divergence.bullishCount}B / ${divergence.neutralCount}N / ${divergence.bearishCount}S',
                  ),
                ],
              ),
              if (event.previousAssessment.status != assessment.status) ...[
                const SizedBox(height: 20),
                Text('Regime Transition',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                  '${event.previousAssessment.status.replaceAll('_', ' ')}  →  ${assessment.status.replaceAll('_', ' ')}',
                  style: TextStyle(
                    color: _statusColor(context, assessment.status),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
              if (event.indicatorChanges.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Indicator Changes (${event.indicatorChanges.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...event.indicatorChanges.map(
                  (change) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.change_circle_outlined,
                            size: 18, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Expanded(child: Text(change)),
                      ],
                    ),
                  ),
                ),
              ],
              if (assessment.reason.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Assessment Reason',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                MarkdownBody(data: assessment.reason),
              ],
              if (assessment.aiAnalysis?.isNotEmpty == true) ...[
                const SizedBox(height: 20),
                Text('AI Analysis',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                MarkdownBody(data: assessment.aiAnalysis!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEventMetric(BuildContext context, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Color _statusColor(BuildContext context, String status) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    switch (status.toUpperCase()) {
      case 'RISK_ON':
      case 'BULLISH':
        return isLight ? Colors.green.shade700 : Colors.green;
      case 'RISK_OFF':
      case 'BEARISH':
        return isLight ? Colors.red.shade700 : Colors.red;
      default:
        return isLight ? Colors.orange.shade800 : Colors.amber;
    }
  }

  DateFormat _axisDateFormat(List<MacroAssessment> history) {
    if (history.length < 2) return DateFormat.MMMd();
    final span = history.last.timestamp.difference(history.first.timestamp);
    if (span.inDays > 365) return DateFormat('MMM yy');
    if (span.inDays <= 2) return DateFormat('MMM d, ha');
    return DateFormat.MMMd();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final history = _historyForRange(_range);
    if (history.isEmpty) return const SizedBox.shrink();
    final events = _buildEvents(history);

    final selected = history.contains(_selectedAssessment)
        ? _selectedAssessment!
        : history.last;
    final selectedIndex = history.indexOf(selected);
    final previous = selectedIndex > 0 ? history[selectedIndex - 1] : null;
    final scoreChange =
        previous == null ? null : selected.score - previous.score;
    final selectedColor = _statusColor(context, selected.status);
    final axisColor = charts.ColorUtil.fromDartColor(
        colorScheme.onSurface.withValues(alpha: 0.55));
    final gridColor = charts.ColorUtil.fromDartColor(
        colorScheme.outline.withValues(alpha: 0.12));

    final series = <charts.Series<MacroAssessment, DateTime>>[
      charts.Series<MacroAssessment, DateTime>(
        id: 'Macro Score',
        data: history,
        domainFn: (assessment, _) => assessment.timestamp,
        measureFn: (assessment, _) => assessment.score,
        colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
          _statusColor(context, assessment.status),
        ),
      ),
      charts.Series<MacroAssessment, DateTime>(
        id: 'Events',
        data: events.map((event) => event.assessment).toList(),
        domainFn: (assessment, _) => assessment.timestamp,
        measureFn: (_, __) => 3,
        colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
          _statusColor(context, assessment.status),
        ),
      )..setAttribute(charts.rendererIdKey, 'eventPoints'),
      if (_selectedEvent != null)
        charts.Series<MacroAssessment, DateTime>(
          id: 'Selected Event',
          data: [_selectedEvent!.assessment],
          domainFn: (assessment, _) => assessment.timestamp,
          measureFn: (_, __) => 3,
          colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
            _statusColor(context, assessment.status),
          ),
          overlaySeries: true,
        )..setAttribute(charts.rendererIdKey, 'selectedEventPoint'),
    ];

    bool isLoadingHistory = false;
    try {
      isLoadingHistory =
          Provider.of<AgenticTradingProvider>(context).isMacroHistoryLoading;
    } on ProviderNotFoundException {
      isLoadingHistory = false;
    }
    final rangeDelta =
        history.length >= 2 ? history.last.score - history.first.score : null;
    final actualSpanDays = history.length >= 2
        ? history.last.timestamp.difference(history.first.timestamp).inDays
        : 0;
    final requestedDays = switch (_range) {
      _ScoreTimelineRange.sevenDays => 7,
      _ScoreTimelineRange.fourteenDays => 14,
      _ScoreTimelineRange.thirtyDays => 30,
      _ScoreTimelineRange.ninetyDays => 90,
      _ScoreTimelineRange.oneYear => 365,
    };
    final dateFmt =
        actualSpanDays > 180 ? DateFormat('MMM d, yy') : DateFormat.MMMd();
    final spanLabel = history.length >= 2
        ? '${dateFmt.format(history.first.timestamp)} – ${dateFmt.format(history.last.timestamp)} · ${history.length} pts'
        : '${history.length} pt';
    final isPartialWindow = requestedDays > 0 &&
        history.length >= 2 &&
        actualSpanDays + 2 < requestedDays;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<_ScoreTimelineRange>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: _ScoreTimelineRange.sevenDays, label: Text('7D')),
                ButtonSegment(
                    value: _ScoreTimelineRange.fourteenDays,
                    label: Text('14D')),
                ButtonSegment(
                    value: _ScoreTimelineRange.thirtyDays, label: Text('30D')),
                ButtonSegment(
                    value: _ScoreTimelineRange.ninetyDays, label: Text('90D')),
                ButtonSegment(
                    value: _ScoreTimelineRange.oneYear, label: Text('1Y')),
              ],
              selected: {_range},
              onSelectionChanged: (selection) => _selectRange(selection.first),
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          if (isLoadingHistory) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildLegendDot(Colors.green, 'Risk On'),
              _buildLegendDot(Colors.amber, 'Neutral'),
              _buildLegendDot(Colors.red, 'Risk Off'),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                spanLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              if (rangeDelta != null)
                Text(
                  '${rangeDelta >= 0 ? '+' : ''}${rangeDelta.toStringAsFixed(0)} pts',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: rangeDelta > 0
                            ? Colors.green
                            : (rangeDelta < 0
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant),
                      ),
                ),
              if (isPartialWindow)
                Text(
                  '(showing ${actualSpanDays}d available)',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.75),
                      ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    children: [
                      Expanded(
                          flex: 40,
                          child: ColoredBox(
                              color: Colors.green.withValues(alpha: 0.04))),
                      Expanded(
                          flex: 20,
                          child: ColoredBox(
                              color: Colors.amber.withValues(alpha: 0.04))),
                      Expanded(
                          flex: 40,
                          child: ColoredBox(
                              color: Colors.red.withValues(alpha: 0.04))),
                    ],
                  ),
                ),
                charts.TimeSeriesChart(
                  series,
                  animate: false,
                  defaultRenderer: charts.LineRendererConfig(
                    includePoints: false,
                    strokeWidthPx: 2,
                  ),
                  customSeriesRenderers: [
                    charts.PointRendererConfig<DateTime>(
                      customRendererId: 'eventPoints',
                      radiusPx: 4,
                    ),
                    charts.PointRendererConfig<DateTime>(
                      customRendererId: 'selectedEventPoint',
                      radiusPx: 6,
                      strokeWidthPx: 2,
                    ),
                  ],
                  primaryMeasureAxis: charts.NumericAxisSpec(
                    viewport: const charts.NumericExtents(0, 100),
                    tickProviderSpec: const charts.BasicNumericTickProviderSpec(
                        desiredTickCount: 5),
                    renderSpec: charts.GridlineRendererSpec(
                      labelStyle: charts.TextStyleSpec(color: axisColor),
                      lineStyle: charts.LineStyleSpec(color: gridColor),
                    ),
                  ),
                  domainAxis: charts.DateTimeAxisSpec(
                    tickFormatterSpec:
                        charts.BasicDateTimeTickFormatterSpec.fromDateFormat(
                            _axisDateFormat(history)),
                    renderSpec: charts.SmallTickRendererSpec(
                      labelStyle: charts.TextStyleSpec(color: axisColor),
                      lineStyle: charts.LineStyleSpec(color: gridColor),
                    ),
                  ),
                  selectionModels: [
                    charts.SelectionModelConfig<DateTime>(
                      type: charts.SelectionModelType.info,
                      changedListener: _onSelectionChanged,
                    ),
                    charts.SelectionModelConfig<DateTime>(
                      type: charts.SelectionModelType.action,
                      changedListener: _onSelectionChanged,
                    ),
                  ],
                  behaviors: [
                    charts.SelectNearest(
                      selectionModelType: charts.SelectionModelType.action,
                      eventTrigger: charts.SelectionTrigger.tap,
                    ),
                    charts.SelectNearest(
                      eventTrigger: charts.SelectionTrigger.tapAndDrag,
                    ),
                    charts.LinePointHighlighter(
                      selectionModelType: charts.SelectionModelType.action,
                      showHorizontalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                      showVerticalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                    ),
                    charts.LinePointHighlighter(
                      showHorizontalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                      showVerticalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                    ),
                    for (final selectionModelType in [
                      charts.SelectionModelType.info,
                      charts.SelectionModelType.action,
                    ])
                      charts.InitialSelection<DateTime>(
                        selectionModelType: selectionModelType,
                        selectedDataConfig: [
                          charts.SeriesDatumConfig<DateTime>(
                            'Macro Score',
                            selected.timestamp,
                          ),
                          if (_selectedEvent?.assessment.timestamp ==
                              selected.timestamp)
                            charts.SeriesDatumConfig<DateTime>(
                              'Events',
                              selected.timestamp,
                            ),
                        ],
                        shouldPreserveSelectionOnDraw: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.event, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Text(
                  'Events',
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 42,
              child: ListView.separated(
                controller: _eventScrollController,
                scrollDirection: Axis.horizontal,
                itemCount: events.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: _eventChipSpacing),
                itemBuilder: (context, index) {
                  final event = events[index];
                  return SizedBox(
                    width: _eventChipWidth,
                    child: Tooltip(
                      message: event.title,
                      child: ChoiceChip(
                        selected: event.assessment.timestamp ==
                            _selectedEvent?.assessment.timestamp,
                        avatar: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _statusColor(
                              context,
                              event.assessment.status,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        label: Text(
                          DateFormat.MMMd().format(event.assessment.timestamp),
                          // maxLines: 1,
                          // overflow: TextOverflow.ellipsis,
                        ),
                        onSelected: (_) => _selectEvent(event),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selectedColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selectedColor.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selectedColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${selected.score}',
                    style: TextStyle(
                      color: selectedColor,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected.status.replaceAll('_', ' '),
                        style: TextStyle(
                          color: selectedColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        DateFormat.yMMMd().add_jm().format(selected.timestamp),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (scoreChange != null)
                  Text(
                    '${scoreChange >= 0 ? '+' : ''}$scoreChange',
                    style: TextStyle(
                      color: scoreChange > 0
                          ? Colors.green
                          : scoreChange < 0
                              ? Colors.red
                              : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
          if (_selectedEvent != null) ...[
            const SizedBox(height: 8),
            Material(
              color: colorScheme.primaryContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.25)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showEventDetails(context, _selectedEvent!),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.event, size: 20, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedEvent!.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(_selectedEvent!.summary),
                            if (_selectedEvent!
                                .indicatorChanges.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              ..._selectedEvent!.indicatorChanges
                                  .take(3)
                                  .map((change) => Text(
                                        change,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      )),
                              if (_selectedEvent!.indicatorChanges.length > 3)
                                Text(
                                  '+${_selectedEvent!.indicatorChanges.length - 3} more changes',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'Tap for full event details',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: colorScheme.primary),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Tap or drag across the timeline to inspect a score.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _MacroTimelineEvent {
  const _MacroTimelineEvent({
    required this.previousAssessment,
    required this.assessment,
    required this.title,
    required this.summary,
    required this.indicatorChanges,
  });

  final MacroAssessment previousAssessment;
  final MacroAssessment assessment;
  final String title;
  final String summary;
  final List<String> indicatorChanges;
}

class _MacroScoreGaugePainter extends CustomPainter {
  final double score;
  final Color color;
  final Color backgroundColor;

  _MacroScoreGaugePainter({
    required this.score,
    required this.color,
    required this.backgroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final strokeWidth = 8.0;

    // Background Arc
    final bgPaint = Paint()
      ..color = backgroundColor
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    final rect =
        Rect.fromCircle(center: center, radius: radius - strokeWidth / 2);
    const startAngle = 0.75 * math.pi;
    const totalSweep = 1.5 * math.pi;

    canvas.drawArc(
      rect,
      startAngle, // Start at bottom-left
      totalSweep, // 270 degree arc
      false,
      bgPaint,
    );

    // Match the progress arc to the current regime color.
    final progressPaint = Paint()
      ..color = color.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    // Normalize score to 0..1 then to radians
    final sweepAngle = (score / 100).clamp(0.0, 1.0) * totalSweep;

    canvas.drawArc(
      rect,
      startAngle,
      sweepAngle,
      false,
      progressPaint,
    );

    // Mark the same Risk-Off/Neutral/Risk-On thresholds used by the backend.
    final labelPaint = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    for (final threshold in const [0.0, 0.35, 0.65, 1.0]) {
      final angle = startAngle + threshold * totalSweep;
      final offset1 = Offset(
        center.dx + (radius - strokeWidth) * math.cos(angle),
        center.dy + (radius - strokeWidth) * math.sin(angle),
      );
      final offset2 = Offset(
        center.dx + (radius) * math.cos(angle),
        center.dy + (radius) * math.sin(angle),
      );
      canvas.drawLine(offset1, offset2, labelPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MacroScoreGaugePainter oldDelegate) {
    return oldDelegate.score != score || oldDelegate.color != color;
  }
}

class _AllocationData {
  final String label;
  final double value;
  final Color color;

  _AllocationData(this.label, this.value, this.color);
}
