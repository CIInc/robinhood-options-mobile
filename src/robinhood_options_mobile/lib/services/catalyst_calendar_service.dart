import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/dividend_payment_event.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/pin_cliff_models.dart';
import 'package:robinhood_options_mobile/services/earnings_blackout_service.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/services/pin_cliff_simulator_service.dart';

/// Category of catalyst shown on the Unified Catalyst Calendar.
enum CatalystEventKind {
  exDividend,
  dividendPayable,
  earningsBlackout,
  shortOptionAssignment,
  pinCliff,
  futuresExpiration,
  macroCatalyst,
}

/// Risk urgency of a catalyst calendar entry.
enum CatalystSeverity {
  info,
  warning,
  critical,
}

/// Immutable timeline entry representing an upcoming ex-dividend date,
/// earnings blackout window, `<= 3 DTE` short-option expiration, or multi-leg
/// pin-cliff assignment risk.
class CatalystCalendarEvent {
  static const String maskedDollarPlaceholder = r'$••••••';

  final String id;
  final String symbol;
  final CatalystEventKind kind;
  final CatalystSeverity severity;
  final DateTime date;
  final int daysUntil;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final double? estimatedImpactDollar;
  final String? impactLabel;
  final OptionAggregatePosition? optionPosition;
  final Map<String, dynamic>? futuresPosition;
  final PinCliffSimulationResult? pinCliffResult;
  final DateTime? exDividendDate;
  final double? upcomingDividendAmount;

  const CatalystCalendarEvent({
    required this.id,
    required this.symbol,
    required this.kind,
    required this.severity,
    required this.date,
    required this.daysUntil,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.estimatedImpactDollar,
    this.impactLabel,
    this.optionPosition,
    this.futuresPosition,
    this.pinCliffResult,
    this.exDividendDate,
    this.upcomingDividendAmount,
  });

  bool get isUrgent =>
      severity == CatalystSeverity.critical ||
      (daysUntil >= 0 && daysUntil <= 1);

  String get kindLabel {
    switch (kind) {
      case CatalystEventKind.exDividend:
        return 'Ex-Div';
      case CatalystEventKind.dividendPayable:
        return 'Div Pay';
      case CatalystEventKind.earningsBlackout:
        return 'Earnings';
      case CatalystEventKind.shortOptionAssignment:
        return id.startsWith('long_') ? 'Expiration' : 'Assignment';
      case CatalystEventKind.pinCliff:
        return 'Pin Cliff';
      case CatalystEventKind.futuresExpiration:
        return 'Futures';
      case CatalystEventKind.macroCatalyst:
        return 'Macro';
    }
  }

  String get countdownLabel {
    if (daysUntil <= 0) return 'Today';
    if (daysUntil == 1) return 'Tomorrow';
    return 'In ${daysUntil}d';
  }

  /// Returns a balance-masking-safe dollar impact readout, or `null` if none.
  String? formattedImpact({required bool showBalances}) {
    if (estimatedImpactDollar == null) return null;
    if (!showBalances) {
      return impactLabel != null
          ? '$impactLabel: $maskedDollarPlaceholder'
          : maskedDollarPlaceholder;
    }
    final fmt = NumberFormat.currency(symbol: r'$', decimalDigits: 2);
    final value = fmt.format(estimatedImpactDollar!.abs());
    final signed = estimatedImpactDollar! < 0 ? '-$value' : value;
    return impactLabel != null ? '$impactLabel: $signed' : signed;
  }

  /// Consolidated spoken screen-reader announcement honoring [showBalances].
  String semanticsLabel({required bool showBalances}) {
    final dateStr = DateFormat.MMMd().format(date);
    final impact = formattedImpact(showBalances: showBalances);
    final impactPart =
        impact != null ? (showBalances ? ', $impact' : ', amount hidden') : '';
    final actionPart =
        actionLabel != null ? ', action available: $actionLabel' : '';
    return '$kindLabel for $symbol on $dateStr ($countdownLabel). '
        '$title. $subtitle$impactPart$actionPart.';
  }
}

/// Pure, deterministic on-device aggregator combining upcoming ex-dividend dates,
/// earnings blackouts, and `<= 3 DTE` short-option/pin-cliff expirations into a
/// single chronological catalyst timeline.
class CatalystCalendarService {
  static const int defaultHorizonDays = 30;
  static const int defaultShortOptionMaxDte = 3;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Builds a chronologically sorted list of [CatalystCalendarEvent] items from
  /// already hydrated on-device data sources.
  static List<CatalystCalendarEvent> buildTimeline({
    List<DividendPaymentEvent> dividendEvents = const [],
    Map<String, List<dynamic>> rawEarningsBySymbol = const {},
    List<OptionAggregatePosition> optionPositions = const [],
    List<dynamic> futuresPositions = const [],
    Map<String, double> spotPricesBySymbol = const {},
    double? availableBuyingPower,
    int horizonDays = defaultHorizonDays,
    int shortOptionMaxDte = defaultShortOptionMaxDte,
    int earningsBlackoutDays = 5,
    bool includeLongOptions = false,
    bool includeMacroCatalysts = false,
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final today = _dateOnly(effectiveNow);
    final events = <CatalystCalendarEvent>[];

    // Map short calls by underlying so ex-dividend events can surface
    // "Roll Ahead of Ex-Div" early-assignment warnings.
    final shortCallsBySymbol = <String, OptionAggregatePosition>{};
    for (final pos in optionPositions) {
      final hasShortCall = pos.legs.any(
        (leg) =>
            leg.positionType?.toLowerCase() == 'short' &&
            leg.optionType.toLowerCase() == 'call',
      );
      if (hasShortCall) {
        shortCallsBySymbol.putIfAbsent(pos.symbol.toUpperCase(), () => pos);
      }
    }

    // 1. Ex-dividend events
    final seenExDivKeys = <String>{};
    for (final div in dividendEvents) {
      final exDate = div.exDividendDate;
      if (exDate == null) continue;
      final exDay = _dateOnly(exDate);
      final daysUntil = exDay.difference(today).inDays;
      if (daysUntil < 0 || daysUntil > horizonDays) continue;

      final symbol = div.symbol.trim().toUpperCase();
      if (symbol.isEmpty) continue;
      final dedupeKey = '$symbol-${exDay.toIso8601String()}';
      if (!seenExDivKeys.add(dedupeKey)) continue;

      final shortCallPos = shortCallsBySymbol[symbol];
      final hasShortCall = shortCallPos != null;
      final severity = hasShortCall
          ? (daysUntil <= 2
              ? CatalystSeverity.critical
              : CatalystSeverity.warning)
          : (daysUntil <= 1 ? CatalystSeverity.warning : CatalystSeverity.info);

      final estAmount = div.amount ??
          ((div.rate != null && div.sharesHeld != null)
              ? div.rate! * div.sharesHeld!
              : null);

      events.add(
        CatalystCalendarEvent(
          id: 'exdiv_$dedupeKey',
          symbol: symbol,
          kind: CatalystEventKind.exDividend,
          severity: severity,
          date: exDay,
          daysUntil: daysUntil,
          title: hasShortCall
              ? '$symbol Ex-Div · Short Call Risk'
              : '$symbol Ex-Dividend Date',
          subtitle: hasShortCall
              ? 'Early assignment risk on short call ahead of ex-dividend.'
              : (div.rate != null
                  ? 'Scheduled dividend rate: \$${div.rate!.toStringAsFixed(2)}/sh.'
                  : 'Upcoming ex-dividend date for held shares.'),
          actionLabel: hasShortCall ? 'Roll Ahead of Ex-Div' : null,
          estimatedImpactDollar: estAmount,
          impactLabel: hasShortCall ? 'Est. Dividend' : 'Est. Payout',
          optionPosition: shortCallPos,
          exDividendDate: exDay,
          upcomingDividendAmount: estAmount,
        ),
      );

      if (div.payableDate != null) {
        final payDay = _dateOnly(div.payableDate!);
        final payDaysUntil = payDay.difference(today).inDays;
        if (payDaysUntil >= 0 && payDaysUntil <= horizonDays) {
          events.add(
            CatalystCalendarEvent(
              id: 'divpay_${symbol}_${payDay.toIso8601String()}',
              symbol: symbol,
              kind: CatalystEventKind.dividendPayable,
              severity: CatalystSeverity.info,
              date: payDay,
              daysUntil: payDaysUntil,
              title: '$symbol Dividend Payable',
              subtitle: div.isReinvested
                  ? 'Scheduled dividend reinvestment payout.'
                  : 'Scheduled cash dividend payout date.',
              estimatedImpactDollar: estAmount,
              impactLabel: 'Est. Payout',
            ),
          );
        }
      }
    }

    // 2. Earnings blackouts
    rawEarningsBySymbol.forEach((rawSymbol, rawRecords) {
      final symbol = rawSymbol.trim().toUpperCase();
      if (symbol.isEmpty) return;
      final (nextDate, timing) = EarningsBlackoutService.extractNextEarnings(
        rawRecords,
        now: effectiveNow,
      );
      if (nextDate == null) return;
      final eDay = _dateOnly(nextDate);
      final daysUntil = eDay.difference(today).inDays;
      if (daysUntil < 0 || daysUntil > horizonDays) return;

      final inBlackout = daysUntil <= earningsBlackoutDays;
      final sessionLabel = timing == 'am'
          ? 'Before Open'
          : timing == 'pm'
              ? 'After Close'
              : 'TBD';
      OptionAggregatePosition? matchingOptionPos;
      for (final p in optionPositions) {
        if (p.symbol.toUpperCase() == symbol) {
          matchingOptionPos = p;
          break;
        }
      }

      events.add(
        CatalystCalendarEvent(
          id: 'earn_${symbol}_${eDay.toIso8601String()}',
          symbol: symbol,
          kind: CatalystEventKind.earningsBlackout,
          severity: inBlackout
              ? (daysUntil <= 1
                  ? CatalystSeverity.critical
                  : CatalystSeverity.warning)
              : CatalystSeverity.info,
          date: eDay,
          daysUntil: daysUntil,
          title: inBlackout
              ? '$symbol Earnings Blackout ($sessionLabel)'
              : '$symbol Upcoming Earnings ($sessionLabel)',
          subtitle: inBlackout
              ? 'New automated entries paused to avoid binary gap & IV crush.'
              : 'Binary announcement scheduled inside the $horizonDays-day window.',
          actionLabel: matchingOptionPos != null ? 'Defense Playbook' : null,
          optionPosition: matchingOptionPos,
        ),
      );
    });

    // 3. Multi-leg Pin Cliff simulations (<= shortOptionMaxDte)
    final pinCliffPositionIds = <String>{};
    for (final pos in optionPositions) {
      final sym = pos.symbol.toUpperCase();
      final spot = spotPricesBySymbol[sym] ??
          pos.instrumentObj?.quoteObj?.lastTradePrice ??
          pos.optionInstrument?.strikePrice ??
          (pos.legs.isNotEmpty ? pos.legs.first.strikePrice : null) ??
          0.0;
      final sim = PinCliffSimulatorService.analyzePosition(
        position: pos,
        spotPrice: spot,
        availableBuyingPower: availableBuyingPower,
        maxDte: shortOptionMaxDte,
        now: effectiveNow,
      );
      if (sim == null) continue;
      pinCliffPositionIds.add(pos.id);
      final expDate = sim.expirationDate ??
          pos.optionInstrument?.expirationDate ??
          today.add(Duration(days: sim.dte));
      final expDay = _dateOnly(expDate);
      final daysUntil = expDay.difference(today).inDays;
      final severity =
          sim.isSpotInPinCliff || sim.currentScenario.buyingPowerDeficit > 0
              ? CatalystSeverity.critical
              : CatalystSeverity.warning;

      events.add(
        CatalystCalendarEvent(
          id: 'pin_${pos.id}_${expDay.toIso8601String()}',
          symbol: sim.symbol.toUpperCase(),
          kind: CatalystEventKind.pinCliff,
          severity: severity,
          date: expDay,
          daysUntil: daysUntil < 0 ? 0 : daysUntil,
          title: sim.isSpotInPinCliff
              ? '${sim.symbol.toUpperCase()} Pin-Cliff Zone Active'
              : '${sim.symbol.toUpperCase()} Expiration Pin Risk',
          subtitle:
              'Short leg within ${sim.dte} DTE; review weekend assignment margin shock.',
          actionLabel: 'Defense Playbook',
          estimatedImpactDollar: sim.currentScenario.marginJump,
          impactLabel: 'Est. Margin Jump',
          optionPosition: pos,
          pinCliffResult: sim,
        ),
      );
    }

    // 4. Single-leg / non-pin-cliff option expirations
    for (final pos in optionPositions) {
      if (pinCliffPositionIds.contains(pos.id)) continue;
      final hasShortLeg =
          pos.legs.any((leg) => leg.positionType?.toLowerCase() == 'short') ||
              pos.direction.toLowerCase() == 'credit';
      if (!hasShortLeg && !includeLongOptions) continue;

      DateTime? nearestExp;
      for (final leg in pos.legs) {
        final exp = leg.expirationDate;
        if (exp != null && (nearestExp == null || exp.isBefore(nearestExp))) {
          nearestExp = exp;
        }
      }
      nearestExp ??= pos.optionInstrument?.expirationDate;
      if (nearestExp == null) continue;

      final expDay = _dateOnly(nearestExp);
      final daysUntil = expDay.difference(today).inDays;
      final maxDte = hasShortLeg ? shortOptionMaxDte : horizonDays;
      if (daysUntil < 0 || daysUntil > maxDte) continue;

      final symbol = pos.symbol.toUpperCase();
      final severity = hasShortLeg
          ? (daysUntil <= 1
              ? CatalystSeverity.critical
              : CatalystSeverity.warning)
          : (daysUntil <= 3 ? CatalystSeverity.warning : CatalystSeverity.info);
      final rawStrategy = pos.strategy.isNotEmpty
          ? pos.strategy
              .split('_')
              .map((w) =>
                  w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
              .join(' ')
          : 'Option Contract';
      events.add(
        CatalystCalendarEvent(
          id: '${hasShortLeg ? 'short' : 'long'}_${pos.id}_${expDay.toIso8601String()}',
          symbol: symbol,
          kind: CatalystEventKind.shortOptionAssignment,
          severity: severity,
          date: expDay,
          daysUntil: daysUntil,
          title: hasShortLeg
              ? '$symbol Short Option Expiring (${daysUntil}d)'
              : '$symbol Option Expiring (${daysUntil}d)',
          subtitle: hasShortLeg
              ? 'Review assignment exposure or roll before Friday 4:00 PM ET.'
              : 'Upcoming option expiration on held $rawStrategy.',
          actionLabel: 'Defense Playbook',
          estimatedImpactDollar: hasShortLeg && pos.shortCollateral > 0
              ? pos.shortCollateral
              : (pos.marketValue.abs() > 0 ? pos.marketValue.abs() : null),
          impactLabel: hasShortLeg && pos.shortCollateral > 0
              ? 'Collateral'
              : 'Market Value',
          optionPosition: pos,
        ),
      );
    }

    // 5. Futures contract expirations / First Notice Dates
    final seenFuturesKeys = <String>{};
    for (final rawPos in futuresPositions) {
      if (rawPos is! Map) continue;
      final contract = rawPos['contract'];
      final product = rawPos['product'];
      final contractMap = contract is Map ? contract : const {};
      final productMap = product is Map ? product : const {};
      final rawSymbol = (contractMap['displaySymbol'] ??
              productMap['displaySymbol'] ??
              contractMap['symbol'] ??
              contractMap['rootSymbol'] ??
              productMap['symbol'] ??
              rawPos['contractId'] ??
              '')
          .toString()
          .trim();
      final symbol = rawSymbol.isEmpty ? 'FUTURES' : rawSymbol.toUpperCase();
      final notional = rawPos['notionalValue'] != null
          ? double.tryParse(rawPos['notionalValue'].toString())?.abs()
          : null;

      void addFuturesDate(dynamic rawDate, String label, String keySuffix) {
        if (rawDate == null) return;
        final parsed = DateTime.tryParse(rawDate.toString());
        if (parsed == null) return;
        final fDay = _dateOnly(parsed);
        final daysUntil = fDay.difference(today).inDays;
        if (daysUntil < 0 || daysUntil > horizonDays) return;
        final key = '${symbol}_${keySuffix}_${fDay.toIso8601String()}';
        if (!seenFuturesKeys.add(key)) return;
        events.add(
          CatalystCalendarEvent(
            id: 'fut_$key',
            symbol: symbol,
            kind: CatalystEventKind.futuresExpiration,
            severity: daysUntil <= 3
                ? CatalystSeverity.critical
                : (daysUntil <= 10
                    ? CatalystSeverity.warning
                    : CatalystSeverity.info),
            date: fDay,
            daysUntil: daysUntil,
            title: '$symbol $label (${daysUntil}d)',
            subtitle: 'Review futures roll timing and margin utilization.',
            estimatedImpactDollar: notional,
            impactLabel: 'Notional',
            futuresPosition: rawPos is Map<String, dynamic>
                ? rawPos
                : Map<String, dynamic>.from(rawPos),
          ),
        );
      }

      addFuturesDate(
        contractMap['firstNoticeDate'] ?? contractMap['first_notice_date'],
        'First Notice',
        'fnd',
      );
      addFuturesDate(
        contractMap['expiration'] ??
            contractMap['expirationDate'] ??
            contractMap['expiration_date'] ??
            contractMap['lastTradeDate'] ??
            contractMap['last_trade_date'],
        'Expiration',
        'exp',
      );
    }

    // 6. Tier-1 US Macro Catalysts (CPI, PCE, FOMC, NFP, Triple Witching OPEX)
    if (includeMacroCatalysts) {
      final macroEvents = MacroEventBlackoutService.generateUpcomingCatalysts(
        now: effectiveNow,
        horizonDays: horizonDays,
      );
      for (final m in macroEvents) {
        final mDay = _dateOnly(m.scheduledAtUtc.toLocal());
        final daysUntil = mDay.difference(today).inDays;
        if (daysUntil < 0 || daysUntil > horizonDays) continue;
        events.add(
          CatalystCalendarEvent(
            id: 'macro_${m.type.code}_${mDay.toIso8601String()}',
            symbol: m.type.code.toUpperCase(),
            kind: CatalystEventKind.macroCatalyst,
            severity: daysUntil <= 1
                ? CatalystSeverity.warning
                : CatalystSeverity.info,
            date: mDay,
            daysUntil: daysUntil,
            title: m.label,
            subtitle: '${m.easternTimeLabel} · ${m.source}',
          ),
        );
      }
    }

    events.sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      final sevCmp = b.severity.index.compareTo(a.severity.index);
      if (sevCmp != 0) return sevCmp;
      return a.symbol.compareTo(b.symbol);
    });

    return events;
  }

  /// Filters [events] by optional [kindFilter]. `null` returns all events.
  static List<CatalystCalendarEvent> filterByKind(
    List<CatalystCalendarEvent> events,
    CatalystEventKind? kindFilter,
  ) {
    if (kindFilter == null) return events;
    if (kindFilter == CatalystEventKind.exDividend) {
      return events
          .where((e) =>
              e.kind == CatalystEventKind.exDividend ||
              e.kind == CatalystEventKind.dividendPayable)
          .toList();
    }
    if (kindFilter == CatalystEventKind.shortOptionAssignment) {
      return events
          .where((e) =>
              e.kind == CatalystEventKind.shortOptionAssignment ||
              e.kind == CatalystEventKind.pinCliff ||
              e.kind == CatalystEventKind.futuresExpiration)
          .toList();
    }
    return events.where((e) => e.kind == kindFilter).toList();
  }
}
