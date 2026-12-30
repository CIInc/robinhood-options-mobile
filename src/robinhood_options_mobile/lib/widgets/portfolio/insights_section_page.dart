import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart' as app_main;
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_brief_models.dart';
import 'package:robinhood_options_mobile/services/congress_trading_service.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_brief_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/chat_widget.dart';
import 'package:robinhood_options_mobile/widgets/home/options_flow_card_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/personalized_coaching_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/ai_insights_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_brief_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_navigator.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_context.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_scaffold.dart';

/// The single home for AI, merging what were three separate entry points
/// scattered down the old scroll: the trading coach, portfolio insights, and
/// the market assistant.
class InsightsSectionPage extends StatefulWidget {
  final PortfolioSectionContext sectionContext;

  const InsightsSectionPage({super.key, required this.sectionContext});

  @override
  State<InsightsSectionPage> createState() => _InsightsSectionPageState();
}

class _InsightsSectionPageState extends State<InsightsSectionPage> {
  List<BriefFilingItem> _briefFilings = const [];
  DateTime? _briefFilingsAsOf;
  Set<String> _watchedSymbols = const {};

  @override
  void initState() {
    super.initState();
    widget.sectionContext.analyticsController.ensureLoaded();
    _loadBriefContext();
  }

  Future<void> _loadBriefContext() async {
    final ctx = widget.sectionContext;
    // Non-blocking watchlist hydration
    try {
      final lists = await ctx.service.getAllLists(ctx.brokerageUser);
      final watched = <String>{};
      for (final list in lists) {
        for (final item in list.items) {
          final sym = item.instrumentObj?.symbol.trim().toUpperCase() ?? '';
          if (sym.isNotEmpty) watched.add(sym);
        }
      }
      if (mounted && watched.isNotEmpty) {
        setState(() => _watchedSymbols = watched);
      }
    } catch (_) {}

    // Non-blocking congressional disclosures hydration
    try {
      final snapshot = await CongressTradingService().getTrades();
      final mapped = snapshot.trades
          .where((t) => t.symbol.trim().isNotEmpty)
          .map(
            (t) => BriefFilingItem(
              symbol: t.symbol.trim().toUpperCase(),
              source: 'Congress',
              summary: '${t.politicianName} (${t.transactionType.name})',
              filedAt: t.disclosureDate,
            ),
          )
          .toList();
      if (mounted && mapped.isNotEmpty) {
        setState(() {
          _briefFilings = mapped;
          _briefFilingsAsOf = snapshot.updatedAt;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.sectionContext;
    final controller = ctx.analyticsController;
    UserRole? currentUserRole;
    try {
      currentUserRole = app_main.userRole;
    } catch (_) {}
    final isAdvancedResearchEnabled =
        FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.advancedResearch,
      userRole: currentUserRole,
    );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) => PortfolioSectionScaffold(
        title: 'Insights',
        subtitle: 'AI brief, coaching & options flow',
        cards: [
          Builder(
            builder: (context) {
              final accountStore =
                  Provider.of<AccountStore?>(context, listen: true);
              final stockStore =
                  Provider.of<InstrumentPositionStore?>(context, listen: true);
              final optionStore =
                  Provider.of<OptionPositionStore?>(context, listen: true);
              final showBalances = accountStore?.showBalances ?? false;
              final List<InstrumentPosition> positions =
                  stockStore?.items.toList() ?? const [];
              final List<OptionAggregatePosition> options =
                  optionStore?.items.toList() ?? const [];
              final alerts = PortfolioAlertService.buildAlerts(
                instrumentPositions: positions,
                optionPositions: options,
                account: ctx.account,
                analytics: controller.hasMetrics ? controller.metrics : null,
              );
              final morningReport = PortfolioBriefService.build(
                cadence: PortfolioBriefCadence.morning,
                positions: positions,
                optionPositions: options,
                watchedSymbols: _watchedSymbols,
                filings: _briefFilings,
                filingsAsOf: _briefFilingsAsOf,
                alerts: alerts,
              );
              final weeklyReport = PortfolioBriefService.build(
                cadence: PortfolioBriefCadence.weekly,
                positions: positions,
                optionPositions: options,
                watchedSymbols: _watchedSymbols,
                filings: _briefFilings,
                filingsAsOf: _briefFilingsAsOf,
                alerts: alerts,
              );
              return PortfolioBriefCard(
                morningReport: morningReport,
                weeklyReport: weeklyReport,
                showBalances: showBalances,
                onOpenSymbol: (symbol) =>
                    _openBriefSymbol(context, ctx, stockStore, symbol),
                onAlertTap: (alert) =>
                    PortfolioNavigator.openAlert(context, alert, ctx),
                onGenerateAiSummary: (anonymizedPrompt) =>
                    ctx.generativeService.sendChatMessage(
                  anonymizedPrompt,
                  includeProfile: false,
                  includePortfolio: false,
                ),
              );
            },
          ),
          if (controller.hasMetrics)
            AiInsightsCard(
              data: controller.metrics,
              generativeService: ctx.generativeService,
              appUser: ctx.appUser,
              benchmarkSymbol: controller.selectedBenchmark,
            ),
          if (isAdvancedResearchEnabled)
            OptionsFlowCardWidget(
              brokerageUser: ctx.brokerageUser,
              service: ctx.service,
              analytics: ctx.analytics,
              observer: ctx.observer,
              generativeService: ctx.generativeService,
              user: ctx.appUser,
              userDocRef: ctx.userDocRef,
              includePortfolioSymbols: true,
              outerPadding: EdgeInsets.zero,
            ),
          _entry(
            context,
            icon: Icons.auto_awesome,
            title: 'Ask Market Assistant',
            subtitle: 'Get instant insights on your portfolio & markets',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ChatWidget(
                  generativeService: ctx.generativeService,
                  user: ctx.appUser,
                ),
              ),
            ),
          ),
          _entry(
            context,
            icon: Icons.psychology,
            title: 'AI Trading Coach',
            subtitle: 'Analyze habits, biases & get personalized coaching',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PersonalizedCoachingWidget(
                  service: ctx.service,
                  user: ctx.brokerageUser,
                  userDoc: ctx.userDocRef,
                  firebaseUser: ctx.appUser,
                  analytics: ctx.analytics,
                  observer: ctx.observer,
                  generativeService: ctx.generativeService,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return AnalyticsStyleCard(
      padding: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: theme.colorScheme.tertiaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon,
              size: 24, color: theme.colorScheme.onTertiaryContainer),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(subtitle),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  Future<void> _openBriefSymbol(
    BuildContext context,
    PortfolioSectionContext ctx,
    InstrumentPositionStore? stockStore,
    String symbol,
  ) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    Instrument? instrument;
    if (stockStore != null) {
      for (final pos in stockStore.items) {
        if (pos.instrumentObj?.symbol.toUpperCase() == normalized) {
          instrument = pos.instrumentObj;
          break;
        }
      }
    }
    if (instrument == null) {
      final instrumentStore =
          Provider.of<InstrumentStore?>(context, listen: false);
      if (instrumentStore != null) {
        try {
          instrument = await ctx.service.getInstrumentBySymbol(
            ctx.brokerageUser,
            instrumentStore,
            normalized,
          );
        } catch (_) {}
      }
    }
    if (!context.mounted || instrument == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InstrumentWidget(
          ctx.brokerageUser,
          ctx.service,
          instrument!,
          analytics: ctx.analytics,
          observer: ctx.observer,
          generativeService: ctx.generativeService,
          user: ctx.appUser,
          userDocRef: ctx.userDocRef,
        ),
      ),
    );
  }
}
