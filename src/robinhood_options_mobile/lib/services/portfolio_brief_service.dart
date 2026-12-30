import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/portfolio_alert.dart';
import 'package:robinhood_options_mobile/model/portfolio_brief_models.dart';
import 'package:robinhood_options_mobile/services/catalyst_calendar_service.dart';

/// Pure Dart, on-device aggregator for the Portfolio-Scoped Morning & Weekly
/// Intelligence Brief.
///
/// Zero Firestore uploads occur here. Optional Gemini narrative summaries use
/// [buildAnonymizedPrompt], which strips all dollar balances, share quantities,
/// account numbers, and brokerage identifiers.
class PortfolioBriefService {
  const PortfolioBriefService._();

  static const String disclaimer =
      'Descriptive, portfolio-scoped summary compiled on-device. '
      'Informational only — not investment advice.';

  /// Builds a scoped [PortfolioBriefReport] from already hydrated stores.
  static PortfolioBriefReport build({
    required PortfolioBriefCadence cadence,
    required List<InstrumentPosition> positions,
    List<OptionAggregatePosition> optionPositions = const [],
    Set<String> watchedSymbols = const {},
    List<BriefFilingItem> filings = const [],
    List<PortfolioAlert> alerts = const [],
    Map<String, List<dynamic>> rawEarningsBySymbol = const {},
    DateTime? filingsAsOf,
    DateTime? alertsAsOf,
    DateTime? now,
  }) {
    final effectiveNow = (now ?? DateTime.now()).toUtc();

    // 1. Collect scoped tickers (held + watched).
    final heldSet = <String>{};
    for (final p in positions) {
      final sym = p.instrumentObj?.symbol.trim().toUpperCase() ?? '';
      if (sym.isNotEmpty) heldSet.add(sym);
    }
    for (final opt in optionPositions) {
      final sym = opt.symbol.trim().toUpperCase();
      if (sym.isNotEmpty) heldSet.add(sym);
    }
    final watchedSet = watchedSymbols
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toSet();
    final scopedSet = <String>{...heldSet, ...watchedSet};

    // 2. Movers from held equity positions.
    final movers = <BriefMoverItem>[];
    DateTime? moversAsOf;
    for (final pos in positions) {
      final sym = pos.instrumentObj?.symbol.trim().toUpperCase() ?? '';
      final quote = pos.instrumentObj?.quoteObj;
      final qty = pos.quantity ?? 0.0;
      if (sym.isEmpty || quote == null || qty.abs() <= 0.0001) continue;

      final last = quote.lastExtendedHoursTradePrice ?? quote.lastTradePrice;
      final prev = quote.adjustedPreviousClose ?? quote.previousClose;
      if (last == null ||
          prev == null ||
          !last.isFinite ||
          !prev.isFinite ||
          prev <= 0) {
        continue;
      }

      final pct = ((last - prev) / prev) * 100.0;
      final dollarDelta = (last - prev) * qty;
      movers.add(
        BriefMoverItem(
          symbol: sym,
          changePercent: pct,
          dollarChange: dollarDelta,
        ),
      );
      final updated = quote.updatedAt?.toUtc();
      if (updated != null &&
          (moversAsOf == null || updated.isAfter(moversAsOf))) {
        moversAsOf = updated;
      }
    }
    movers.sort(
      (a, b) => b.changePercent.abs().compareTo(a.changePercent.abs()),
    );

    // 3. Upcoming catalysts scoped strictly to held + watched (plus macro).
    final rawCatalysts = CatalystCalendarService.buildTimeline(
      rawEarningsBySymbol: rawEarningsBySymbol,
      optionPositions: optionPositions,
      horizonDays: cadence.catalystHorizonDays,
      includeMacroCatalysts: true,
      now: effectiveNow,
    );
    final catalysts = <BriefCatalystItem>[];
    for (final e in rawCatalysts) {
      final sym = e.symbol.trim().toUpperCase();
      final isMacro = sym == 'MACRO' || sym == 'FOMC' || sym == 'CPI';
      if (isMacro || scopedSet.contains(sym)) {
        catalysts.add(
          BriefCatalystItem(
            symbol: sym,
            title: e.title,
            kind: e.kindLabel,
            date: e.date,
            daysAway: e.daysUntil,
            isHighPriority: e.isUrgent,
          ),
        );
      }
    }
    catalysts.sort((a, b) => a.daysAway.compareTo(b.daysAway));

    // 4. Filings & disclosures scoped strictly to held + watched tickers and
    // cadence lookback window.
    final cutoff =
        effectiveNow.subtract(Duration(days: cadence.filingLookbackDays));
    final scopedFilings = filings.where((f) {
      final sym = f.symbol.trim().toUpperCase();
      return scopedSet.contains(sym) && !f.filedAt.toUtc().isBefore(cutoff);
    }).toList()
      ..sort((a, b) => b.filedAt.compareTo(a.filedAt));

    final effectiveFilingsAsOf = filingsAsOf?.toUtc() ??
        (scopedFilings.isNotEmpty ? scopedFilings.first.filedAt.toUtc() : null);

    // 5. Action Center alerts scoped to portfolio (global alerts without a
    // symbol are retained; symbol-tagged alerts must match held/watched).
    final scopedAlerts = alerts.where((a) {
      final sym = a.symbol?.trim().toUpperCase();
      if (sym == null || sym.isEmpty) return true;
      return scopedSet.contains(sym);
    }).toList()
      ..sort((a, b) => a.severity.index.compareTo(b.severity.index));

    return PortfolioBriefReport(
      cadence: cadence,
      heldSymbols: heldSet.toList()..sort(),
      watchedSymbols: watchedSet.toList()..sort(),
      movers: movers.take(8).toList(),
      catalysts: catalysts.take(10).toList(),
      filings: scopedFilings.take(8).toList(),
      alerts: scopedAlerts.take(8).toList(),
      moversMeta: BriefSectionMeta(
        source: 'On-device quotes',
        asOf: moversAsOf ?? (movers.isNotEmpty ? effectiveNow : null),
        freshness: _freshness(moversAsOf, effectiveNow),
        itemCount: movers.length,
      ),
      catalystsMeta: BriefSectionMeta(
        source: 'Catalyst calendar',
        asOf: effectiveNow,
        freshness: BriefDataFreshness.fresh,
        itemCount: catalysts.length,
      ),
      filingsMeta: BriefSectionMeta(
        source: 'Form 4 / 8-K / Congress',
        asOf: effectiveFilingsAsOf,
        freshness: _freshness(effectiveFilingsAsOf, effectiveNow),
        itemCount: scopedFilings.length,
      ),
      alertsMeta: BriefSectionMeta(
        source: 'Action Center',
        asOf: alertsAsOf?.toUtc() ??
            (scopedAlerts.isNotEmpty ? effectiveNow : null),
        freshness: _freshness(alertsAsOf?.toUtc(), effectiveNow),
        itemCount: scopedAlerts.length,
      ),
      generatedAt: effectiveNow,
    );
  }

  /// Builds a strictly anonymized prompt suitable for opt-in Gemini narrative
  /// summaries.
  ///
  /// Guarantees zero dollar balances, share quantities, account numbers, or
  /// brokerage identifiers are included.
  static String buildAnonymizedPrompt(PortfolioBriefReport report) {
    final buffer = StringBuffer()
      ..writeln(
        'Provide a concise, neutral, non-advisory ${report.cadence.label.toLowerCase()} '
        'brief in 3-4 short bullet points based ONLY on the anonymized portfolio '
        'signals below. Do not invent prices or give buy/sell advice.',
      )
      ..writeln();

    if (report.movers.isNotEmpty) {
      final moverSummary = report.movers
          .take(5)
          .map(
            (m) =>
                '${m.symbol} ${m.changePercent >= 0 ? '+' : ''}${m.changePercent.toStringAsFixed(1)}%',
          )
          .join(', ');
      buffer.writeln('Top movers (% only): $moverSummary');
    }

    if (report.catalysts.isNotEmpty) {
      final catSummary = report.catalysts
          .take(5)
          .map((c) => '${c.symbol} ${c.kind} (${c.daysAway}d)')
          .join(', ');
      buffer.writeln('Upcoming catalysts: $catSummary');
    }

    if (report.filings.isNotEmpty) {
      final filingSummary = report.filings
          .take(5)
          .map((f) => '${f.symbol} ${f.source}')
          .join(', ');
      buffer.writeln('Recent filings/disclosures: $filingSummary');
    }

    if (report.alerts.isNotEmpty) {
      buffer.writeln('Active alert count: ${report.alerts.length}');
    }

    return buffer.toString().trim();
  }

  static BriefDataFreshness _freshness(DateTime? asOf, DateTime now) {
    if (asOf == null) return BriefDataFreshness.fresh;
    final ageHours = now.difference(asOf).inHours;
    if (ageHours <= 24) return BriefDataFreshness.fresh;
    if (ageHours <= 72) return BriefDataFreshness.aging;
    return BriefDataFreshness.stale;
  }
}
