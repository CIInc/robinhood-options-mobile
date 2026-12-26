import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart' as app_main;
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/options_flow_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/options_flow_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio_gex_dashboard_widget.dart';

/// Rich summary cards placed at the end of **Options** and **Stocks & ETFs**
/// position lists giving scoped access to **GEX** and **Options Flow** using
/// already-loaded holdings and cached flow data (zero extra fetches on open).
class PositionAnalyticsQuickLinks extends StatelessWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final GenerativeService generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final List<String> symbols;

  /// Optional label (e.g. `'Options'` or `'Stocks & ETFs'`) used for scoped
  /// card and destination titles such as `'Options GEX'`.
  final String? scopeLabel;

  const PositionAnalyticsQuickLinks({
    super.key,
    required this.brokerageUser,
    required this.service,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    required this.user,
    required this.userDocRef,
    this.symbols = const [],
    this.scopeLabel,
  });

  @override
  Widget build(BuildContext context) {
    UserRole? currentUserRole;
    try {
      currentUserRole = app_main.userRole;
    } catch (_) {}

    final featureService = FeatureAccessService.instance;
    final showGex = featureService.isFeatureEnabled(
      FeatureBundle.advancedResearch,
      userRole: currentUserRole,
    );
    final showFlow = featureService.isFeatureEnabled(
      FeatureBundle.advancedTrading,
      userRole: currentUserRole,
    );

    if (!showGex && !showFlow) {
      return const SizedBox.shrink();
    }

    final uniqueSymbols = symbols
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList();

    final gexTitle = scopeLabel != null ? '$scopeLabel GEX' : 'Portfolio GEX';
    final sampleSymbols = uniqueSymbols.take(4).toList();
    final extraCount = uniqueSymbols.length - sampleSymbols.length;

    final flowStore = Provider.of<OptionsFlowStore?>(context);
    final showBalances =
        context.select<AccountStore?, bool>((s) => s?.showBalances ?? true);
    final compact = NumberFormat.compactCurrency(symbol: r'$');

    final List<OptionFlowItem> matchingFlow = (flowStore == null ||
            uniqueSymbols.isEmpty)
        ? const <OptionFlowItem>[]
        : flowStore.items
            .where((item) => uniqueSymbols.contains(item.symbol.toUpperCase()))
            .toList();
    final callCount =
        matchingFlow.where((item) => item.type.toLowerCase() == 'call').length;
    final putCount = matchingFlow.length - callCount;
    final OptionFlowItem? topFlow =
        matchingFlow.isNotEmpty ? matchingFlow.first : null;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        children: [
          if (showGex)
            AnalyticsStyleCard(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PortfolioGexDashboardWidget(
                      user: user,
                      userDocRef: userDocRef,
                      brokerageUser: brokerageUser,
                      service: service,
                      analytics: analytics,
                      observer: observer,
                      generativeService: generativeService,
                      symbols: uniqueSymbols.isNotEmpty ? uniqueSymbols : null,
                      title: gexTitle,
                    ),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.radar_outlined, color: colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              gexTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              uniqueSymbols.isEmpty
                                  ? 'Dealer gamma flip & key walls'
                                  : '${uniqueSymbols.length} symbol${uniqueSymbols.length == 1 ? '' : 's'} · Gamma flip & walls',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  if (sampleSymbols.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final sym in sampleSymbols)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              sym,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (extraCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer
                                  .withValues(alpha: 0.28),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '+$extraCount more',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          if (showGex && showFlow) const SizedBox(height: 16),
          if (showFlow)
            AnalyticsStyleCard(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OptionsFlowWidget(
                      initialSymbols:
                          uniqueSymbols.isNotEmpty ? uniqueSymbols : null,
                      brokerageUser: brokerageUser,
                      service: service,
                      analytics: analytics,
                      observer: observer,
                      generativeService: generativeService,
                      user: user,
                      userDocRef: userDocRef,
                    ),
                  ),
                );
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.waves_outlined, color: colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Options Flow',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              matchingFlow.isNotEmpty
                                  ? '${matchingFlow.length} cached sweep${matchingFlow.length == 1 ? '' : 's'} ($callCount C · $putCount P)'
                                  : (uniqueSymbols.isEmpty
                                      ? 'Unusual institutional sweeps'
                                      : 'Scan sweeps for ${uniqueSymbols.length} symbol${uniqueSymbols.length == 1 ? '' : 's'}'),
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  if (topFlow != null) ...[
                    const SizedBox(height: 12),
                    Builder(builder: (context) {
                      final isCall = topFlow.type.toLowerCase() == 'call';
                      final flowColor = isCall ? Colors.green : Colors.red;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: flowColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${topFlow.symbol} ${isCall ? 'CALL' : 'PUT'}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: flowColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text(
                            showBalances
                                ? compact.format(topFlow.premium)
                                : r'$••••',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Latest matching flow',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
