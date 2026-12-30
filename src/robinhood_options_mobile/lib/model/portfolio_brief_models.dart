import 'package:robinhood_options_mobile/model/portfolio_alert.dart';

/// Cadence horizon for the portfolio-scoped intelligence brief.
enum PortfolioBriefCadence {
  morning,
  weekly,
}

extension PortfolioBriefCadenceLabel on PortfolioBriefCadence {
  String get label => switch (this) {
        PortfolioBriefCadence.morning => 'Morning',
        PortfolioBriefCadence.weekly => 'Weekly',
      };

  int get catalystHorizonDays => switch (this) {
        PortfolioBriefCadence.morning => 7,
        PortfolioBriefCadence.weekly => 14,
      };

  int get filingLookbackDays => switch (this) {
        PortfolioBriefCadence.morning => 2,
        PortfolioBriefCadence.weekly => 7,
      };
}

/// Freshness tier displayed on every section of the brief.
enum BriefDataFreshness {
  fresh,
  aging,
  stale,
}

extension BriefDataFreshnessLabel on BriefDataFreshness {
  String get label => switch (this) {
        BriefDataFreshness.fresh => 'Fresh',
        BriefDataFreshness.aging => 'Aging',
        BriefDataFreshness.stale => 'Stale',
      };
}

/// Source and timestamp provenance attached to each brief section.
class BriefSectionMeta {
  final String source;
  final DateTime? asOf;
  final BriefDataFreshness freshness;
  final int itemCount;

  const BriefSectionMeta({
    required this.source,
    required this.asOf,
    required this.freshness,
    required this.itemCount,
  });
}

/// Single-day mover scoped to held positions.
class BriefMoverItem {
  final String symbol;
  final double changePercent;
  final double? dollarChange;
  final bool isWatchedOnly;

  const BriefMoverItem({
    required this.symbol,
    required this.changePercent,
    this.dollarChange,
    this.isWatchedOnly = false,
  });
}

/// Upcoming catalyst event (earnings, ex-div, OPEX/pin-cliff, macro) scoped
/// to held/watched tickers or market-wide macro releases.
class BriefCatalystItem {
  final String symbol;
  final String title;
  final String kind;
  final DateTime date;
  final int daysAway;
  final bool isHighPriority;

  const BriefCatalystItem({
    required this.symbol,
    required this.title,
    required this.kind,
    required this.date,
    required this.daysAway,
    this.isHighPriority = false,
  });
}

/// Recent filing or disclosure scoped to held/watched tickers.
class BriefFilingItem {
  final String symbol;
  final String source; // e.g. 'Form 4', '8-K', 'Congress'
  final String summary;
  final DateTime filedAt;

  const BriefFilingItem({
    required this.symbol,
    required this.source,
    required this.summary,
    required this.filedAt,
  });
}

/// Complete on-device, portfolio-scoped intelligence brief.
class PortfolioBriefReport {
  final PortfolioBriefCadence cadence;
  final List<String> heldSymbols;
  final List<String> watchedSymbols;
  final List<BriefMoverItem> movers;
  final List<BriefCatalystItem> catalysts;
  final List<BriefFilingItem> filings;
  final List<PortfolioAlert> alerts;
  final BriefSectionMeta moversMeta;
  final BriefSectionMeta catalystsMeta;
  final BriefSectionMeta filingsMeta;
  final BriefSectionMeta alertsMeta;
  final DateTime generatedAt;

  const PortfolioBriefReport({
    required this.cadence,
    required this.heldSymbols,
    required this.watchedSymbols,
    required this.movers,
    required this.catalysts,
    required this.filings,
    required this.alerts,
    required this.moversMeta,
    required this.catalystsMeta,
    required this.filingsMeta,
    required this.alertsMeta,
    required this.generatedAt,
  });

  bool get isEmpty =>
      movers.isEmpty && catalysts.isEmpty && filings.isEmpty && alerts.isEmpty;

  int get totalHighlights =>
      movers.length + catalysts.length + filings.length + alerts.length;

  /// Worst freshness tier across all populated sections.
  BriefDataFreshness get overallFreshness {
    final metas = [moversMeta, catalystsMeta, filingsMeta, alertsMeta];
    var worst = BriefDataFreshness.fresh;
    for (final m in metas) {
      if (m.itemCount == 0) continue;
      if (m.freshness == BriefDataFreshness.stale) {
        return BriefDataFreshness.stale;
      }
      if (m.freshness == BriefDataFreshness.aging) {
        worst = BriefDataFreshness.aging;
      }
    }
    return worst;
  }
}
