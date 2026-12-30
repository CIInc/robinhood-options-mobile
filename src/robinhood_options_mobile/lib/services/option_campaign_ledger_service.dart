import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/dividend_payment_event.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/option_campaign_ledger_models.dart';
import 'package:robinhood_options_mobile/model/option_event.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';

/// Deterministic, on-device ledger that chains filled stock lots, CSPs,
/// covered calls, multi-leg rolls, option assignments, and paid dividends
/// into analytical wheel campaigns per underlying ticker.
///
/// NOTE: Never mutates brokerage records or IRS Form 8949 tax cost basis.
class OptionCampaignLedgerService {
  const OptionCampaignLedgerService._();

  static const String taxBasisDisclaimer =
      'Analytical adjusted breakeven includes cumulative option credits/debits '
      'and dividends for tracking purposes only. It is not IRS Form 8949 tax '
      'cost basis and does not modify brokerage records.';

  /// Builds open and closed [OptionCampaign]s sorted with open campaigns first,
  /// then most recent activity descending.
  ///
  /// When [wheelOnly] is `true` (default), pure buy-and-hold stock lots and
  /// standalone directional long options are excluded so only CSP, covered
  /// call, assignment, and roll campaigns appear.
  ///
  /// When [openOptionSymbols] / [heldStockSymbols] are provided from live
  /// brokerage position stores, any campaign whose symbol is no longer held in
  /// live positions is closed cleanly (handling missing `expirationDate` or
  /// unrecorded close/exercise history).
  /// When [accountNumber] is provided, records whose non-empty account differs
  /// are ignored as defense-in-depth against cross-account bleed.
  ///
  /// When [openingStockLots] is provided, open covered-call campaigns with no
  /// tracked share buys seed an estimated opening lot from the live holding.
  static List<OptionCampaign> buildCampaigns({
    required List<InstrumentOrder> stockOrders,
    required List<OptionOrder> optionOrders,
    List<dynamic> dividendItems = const [],
    List<OptionEvent> optionEvents = const [],
    Map<String, String> instrumentSymbols = const {},
    Set<String>? openOptionSymbols,
    Set<String>? heldStockSymbols,
    Map<String, OptionCampaignOpeningLot>? openingStockLots,
    String? accountNumber,
    bool wheelOnly = true,
    DateTime? now,
  }) {
    final referenceDate = now ?? DateTime.now();
    final normalizedAccount = accountNumber?.trim();
    bool matchesAccount(String? recordAccount) {
      if (normalizedAccount == null || normalizedAccount.isEmpty) return true;
      final acct = recordAccount?.trim() ?? '';
      if (acct.isEmpty) return true;
      return acct == normalizedAccount ||
          acct.endsWith('/$normalizedAccount/') ||
          acct.endsWith('/$normalizedAccount');
    }

    final normalizedOpenOptions = openOptionSymbols
        ?.map(_normalizeSymbol)
        .where((s) => s.isNotEmpty)
        .toSet();
    final normalizedHeldStocks = heldStockSymbols
        ?.map(_normalizeSymbol)
        .where((s) => s.isNotEmpty)
        .toSet();
    final normalizedOpeningLots = openingStockLots?.map(
      (k, v) => MapEntry(_normalizeSymbol(k), v),
    );
    final rawBySymbol = <String, List<_RawLedgerEntry>>{};

    // 1. Ingest filled stock orders (deduplicated by id).
    final seenStockOrderIds = <String>{};
    for (final order in stockOrders) {
      if (order.id.isNotEmpty && !seenStockOrderIds.add(order.id)) continue;
      if (!matchesAccount(order.account)) continue;
      final qty = _filledStockQuantity(order);
      if (qty <= 0) continue;
      final price = order.averagePrice ?? order.price ?? 0.0;
      if (price <= 0 || !price.isFinite) continue;
      final symbol = _resolveStockSymbol(order, instrumentSymbols);
      if (symbol.isEmpty) continue;
      final side = order.side.toLowerCase().trim();
      if (side != 'buy' && side != 'sell') continue;
      // In wheel-only mode, ignore DRIP reinvestments (via broker metadata
      // when present, falling back to tiny fractional buys).
      final isFractionalFallback = order.placedAgent == null &&
          order.dripDividendId == null &&
          qty < 100 &&
          (qty - qty.roundToDouble()).abs() > 0.0001;
      if (wheelOnly &&
          side == 'buy' &&
          (order.isDrip || isFractionalFallback)) {
        continue;
      }
      final ts = order.updatedAt ?? order.createdAt ?? referenceDate;

      rawBySymbol.putIfAbsent(symbol, () => []).add(
            _RawLedgerEntry(
              timestamp: ts,
              sortPriority: side == 'buy' ? 10 : 30,
              stockOrder: order,
              quantity: qty,
              price: price,
            ),
          );
    }

    // 2. Ingest filled option orders (deduplicated by id).
    final seenOptionOrderIds = <String>{};
    final optionUrlToSymbol = <String, String>{};
    for (final order in optionOrders) {
      if (order.id.isNotEmpty && !seenOptionOrderIds.add(order.id)) continue;
      if (!matchesAccount(order.account)) continue;
      final qty = _filledOptionQuantity(order);
      if (qty <= 0) continue;
      final symbol = _normalizeSymbol(order.chainSymbol);
      if (symbol.isEmpty) continue;
      for (final leg in order.legs) {
        if (leg.option.isNotEmpty) {
          optionUrlToSymbol[leg.option] = symbol;
        }
      }
      final ts = order.updatedAt ?? order.createdAt ?? referenceDate;

      rawBySymbol.putIfAbsent(symbol, () => []).add(
            _RawLedgerEntry(
              timestamp: ts,
              sortPriority: 20,
              optionOrder: order,
              quantity: qty,
              price: order.price ?? 0.0,
            ),
          );
    }

    // 3. Ingest explicit option assignment events (deduplicated by id).
    final seenOptionEventIds = <String>{};
    for (final event in optionEvents) {
      if (event.id.isNotEmpty && !seenOptionEventIds.add(event.id)) continue;
      if (!matchesAccount(event.account)) continue;
      final type = event.type.toLowerCase().trim();
      final state = event.state.toLowerCase().trim();
      if (type != 'assignment' && type != 'exercise') continue;
      if (state == 'cancelled' || state == 'canceled' || state == 'rejected') {
        continue;
      }
      final symbol = _resolveOptionEventSymbol(
        event,
        optionUrlToSymbol,
        instrumentSymbols,
      );
      if (symbol.isEmpty) continue;
      final ts = event.eventDate ?? event.updatedAt ?? event.createdAt;
      if (ts == null) continue;

      rawBySymbol.putIfAbsent(symbol, () => []).add(
            _RawLedgerEntry(
              timestamp: ts,
              sortPriority: 15,
              optionEvent: event,
              quantity: event.quantity ?? 0.0,
              price: event.underlyingPrice ?? 0.0,
            ),
          );
    }

    // 4. Ingest paid/reinvested dividends (deduplicated).
    final seenDividendKeys = <String>{};
    int dividendCounter = 0;
    for (final raw in dividendItems) {
      if (raw is! Map) continue;
      try {
        final parsed = DividendPaymentEvent.fromDividendMap(raw);
        if (!parsed.isPaid) continue;
        final amount = parsed.amount ?? 0.0;
        if (amount <= 0 || !amount.isFinite) continue;
        final symbol = _normalizeSymbol(parsed.symbol);
        if (symbol.isEmpty) continue;
        final ts = parsed.payableDate ??
            parsed.recordDate ??
            parsed.exDividendDate ??
            referenceDate;
        final rawId = raw['id']?.toString() ?? '';
        final dedupKey = rawId.isNotEmpty
            ? 'id:$rawId'
            : '$symbol|${ts.toIso8601String()}|${amount.toStringAsFixed(4)}';
        if (!seenDividendKeys.add(dedupKey)) continue;
        dividendCounter++;
        rawBySymbol.putIfAbsent(symbol, () => []).add(
              _RawLedgerEntry(
                timestamp: ts,
                sortPriority: 40,
                dividend: parsed,
                dividendKey: 'div_${symbol}_$dividendCounter',
                quantity: parsed.sharesHeld ?? 0.0,
                price: amount,
              ),
            );
      } catch (_) {
        // Ignore malformed dividend entries.
      }
    }

    // 5. Chain events chronologically per ticker into campaigns.
    final campaigns = <OptionCampaign>[];
    for (final entry in rawBySymbol.entries) {
      final symbol = entry.key;
      final items = entry.value
        ..sort((a, b) {
          final cmp = a.timestamp.compareTo(b.timestamp);
          return cmp != 0 ? cmp : a.sortPriority.compareTo(b.sortPriority);
        });
      campaigns.addAll(
        _chainSymbolEntries(
          symbol,
          items,
          referenceDate,
          wheelOnly: wheelOnly,
          isOptionOpenLive: normalizedOpenOptions?.contains(symbol),
          isStockHeldLive: normalizedHeldStocks?.contains(symbol),
          openingLot: normalizedOpeningLots?[symbol],
        ),
      );
    }

    // Exclude pure buy-and-hold stocks and standalone directional long options
    // when wheelOnly is enabled.
    if (wheelOnly) {
      campaigns.removeWhere((c) => !c.isWheelCampaign);
    }

    // Sort open campaigns first, then by most recent event descending.
    campaigns.sort((a, b) {
      if (a.isOpen != b.isOpen) {
        return a.isOpen ? -1 : 1;
      }
      final aDate = a.events.isNotEmpty ? a.events.last.timestamp : a.startedAt;
      final bDate = b.events.isNotEmpty ? b.events.last.timestamp : b.startedAt;
      final cmp = bDate.compareTo(aDate);
      return cmp != 0 ? cmp : a.symbol.compareTo(b.symbol);
    });

    return campaigns;
  }

  /// Computes portfolio-level summary statistics across [campaigns].
  static OptionCampaignSummary buildSummary(List<OptionCampaign> campaigns) {
    int openCount = 0;
    int closedCount = 0;
    double totalNetPremium = 0.0;
    double totalDividendCredits = 0.0;
    double totalOpenCycleRisk = 0.0;
    double totalRealizedPnl = 0.0;
    double weightedYieldNumerator = 0.0;
    double weightedYieldDenominator = 0.0;

    for (final c in campaigns) {
      if (c.isOpen) {
        openCount++;
      } else {
        closedCount++;
        totalRealizedPnl += c.realizedCampaignPnl;
      }
      totalNetPremium += c.netOptionPremium;
      totalDividendCredits += c.netDividendCredits;
      totalOpenCycleRisk += c.openCycleRisk;

      final yieldPct = c.safeAnnualizedYield;
      if (yieldPct != null && c.capitalAtRisk > 0) {
        weightedYieldNumerator += yieldPct * c.capitalAtRisk;
        weightedYieldDenominator += c.capitalAtRisk;
      }
    }

    return OptionCampaignSummary(
      openCount: openCount,
      closedCount: closedCount,
      totalNetPremium: totalNetPremium,
      totalDividendCredits: totalDividendCredits,
      totalOpenCycleRisk: totalOpenCycleRisk,
      totalRealizedPnl: totalRealizedPnl,
      weightedAnnualizedYield: weightedYieldDenominator > 0
          ? weightedYieldNumerator / weightedYieldDenominator
          : null,
    );
  }

  /// Exports [campaigns] as a CSV string explicitly watermarked as analytical
  /// adjusted basis (not IRS Form 8949 tax cost basis).
  static String exportToCsv(
    List<OptionCampaign> campaigns, {
    bool includeDisclaimer = true,
  }) {
    final buf = StringBuffer();
    if (includeDisclaimer) {
      buf.writeln('# $taxBasisDisclaimer');
    }
    buf.writeln(
      'Symbol,Status,Phase,Started,Closed,Days,Shares,GrossBasis,'
      'NetOptionPremium,DividendCredits,AdjustedBreakeven,OpenCycleRisk,'
      'RollCount,CumulativeReturnPct,AnnualizedYieldPct,SeededOpeningLot',
    );
    for (final c in campaigns) {
      String numOrEmpty(double? v) => v == null ? '' : v.toStringAsFixed(2);
      buf.writeln([
        c.symbol,
        c.status.name,
        c.phase.label,
        c.startedAt.toIso8601String().split('T').first,
        c.closedAt?.toIso8601String().split('T').first ?? '',
        c.durationDays,
        c.shareCount.toStringAsFixed(2),
        c.grossStockBasis.toStringAsFixed(2),
        c.netOptionPremium.toStringAsFixed(2),
        c.netDividendCredits.toStringAsFixed(2),
        numOrEmpty(c.effectiveAdjustedBreakeven),
        c.openCycleRisk.toStringAsFixed(2),
        c.rollCount,
        numOrEmpty(c.cumulativeReturnPct),
        numOrEmpty(c.safeAnnualizedYield),
        c.hasSeededOpeningLot,
      ].join(','));
    }
    return buf.toString();
  }

  static List<OptionCampaign> _chainSymbolEntries(
    String symbol,
    List<_RawLedgerEntry> items,
    DateTime referenceDate, {
    required bool wheelOnly,
    bool? isOptionOpenLive,
    bool? isStockHeldLive,
    OptionCampaignOpeningLot? openingLot,
  }) {
    final results = <OptionCampaign>[];
    _CampaignAccumulator? current;
    int campaignIndex = 1;

    _CampaignAccumulator ensureAccumulator(DateTime ts) {
      return current ??= _CampaignAccumulator(
        id: '${symbol}_$campaignIndex',
        symbol: symbol,
        startedAt: ts,
      );
    }

    void closeCurrent(DateTime closedAt) {
      if (current == null) return;
      results.add(
        current!.toCampaign(
          status: OptionCampaignStatus.closed,
          closedAt: closedAt,
          referenceDate: referenceDate,
        ),
      );
      current = null;
      campaignIndex++;
    }

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      // Settle any short option legs whose expiration date passed before this
      // event so dead/expired cycles never stay open across years.
      if (current != null) {
        final lastExpiredAt = current!.expireLegsAsOf(item.timestamp);
        if (lastExpiredAt != null && current!.isFlat && current!.hasActivity) {
          closeCurrent(lastExpiredAt);
        }
      }

      // Dividends only attach when a campaign is already open for the ticker.
      if (item.dividend != null) {
        if (current == null) continue;
        final div = item.dividend!;
        final amt = div.amount ?? 0.0;
        current!.addDividend(
          OptionCampaignEvent(
            id: item.dividendKey ??
                'div_${symbol}_${item.timestamp.millisecondsSinceEpoch}',
            timestamp: item.timestamp,
            type: OptionCampaignEventType.dividend,
            label: 'Dividend paid',
            cashFlow: amt,
            quantity: div.sharesHeld ?? 0.0,
          ),
          amt,
        );
        continue;
      }

      if (item.stockOrder != null) {
        final order = item.stockOrder!;
        final side = order.side.toLowerCase().trim();
        final qty = item.quantity;
        final price = item.price;
        final fees = (order.fees ?? 0.0).abs();

        if (side == 'buy') {
          final acc = ensureAccumulator(item.timestamp);
          final cost = qty * price + fees;
          acc.addStockBuy(
            event: OptionCampaignEvent(
              id: 'stk_${order.id}',
              timestamp: item.timestamp,
              type: OptionCampaignEventType.stockBuy,
              label: 'Buy ${_fmtQty(qty)} sh @ \$${price.toStringAsFixed(2)}',
              cashFlow: -cost,
              shareDelta: qty,
              quantity: qty,
            ),
            shares: qty,
            cost: cost,
          );
        } else if (side == 'sell') {
          if (current == null) {
            // Standalone stock sale with no prior open campaign.
            continue;
          }
          final proceeds = qty * price - fees;
          final closesPosition = current!.shareCount - qty <= 0.0001;
          current!.addStockSell(
            event: OptionCampaignEvent(
              id: 'stk_${order.id}',
              timestamp: item.timestamp,
              type: OptionCampaignEventType.stockSell,
              label: 'Sell ${_fmtQty(qty)} sh @ \$${price.toStringAsFixed(2)}',
              cashFlow: proceeds,
              shareDelta: -qty,
              quantity: qty,
            ),
            shares: qty,
            proceeds: proceeds,
          );
          if (closesPosition && current!.isFlat) {
            closeCurrent(item.timestamp);
          }
        }
        continue;
      }

      if (item.optionEvent != null) {
        final ev = item.optionEvent!;
        final cashAmt = ev.totalCashAmount ?? 0.0;
        final acc = ensureAccumulator(item.timestamp);
        final isPutAssignment = acc.openShortPutContracts > 0 ||
            (ev.direction.toLowerCase().contains('debit') &&
                ev.equityComponents.isNotEmpty) ||
            cashAmt < 0;
        final evQty = ev.quantity ?? 0.0;
        final eventType = isPutAssignment
            ? OptionCampaignEventType.cspAssignment
            : OptionCampaignEventType.ccAssignment;
        final label = isPutAssignment
            ? 'CSP assignment (${_fmtQty(evQty)} contract)'
            : 'CC assignment (${_fmtQty(evQty)} contract)';
        // Keep cashFlow 0.0 on the marker event so the linked stock buy/sell
        // order is the sole cash-flow line in the timeline.
        acc.addAssignmentEvent(
          OptionCampaignEvent(
            id: 'oe_${ev.id}',
            timestamp: item.timestamp,
            type: eventType,
            label: label,
            cashFlow: 0.0,
            quantity: evQty,
          ),
          isPutAssignment: isPutAssignment,
          contracts: evQty,
        );
        // Do not close a campaign on a put assignment marker before its linked
        // stock lot is ingested.
        if (!isPutAssignment && acc.isFlat && acc.events.length > 1) {
          closeCurrent(item.timestamp);
        }
        continue;
      }

      if (item.optionOrder != null) {
        final order = item.optionOrder!;
        final qty = item.quantity;
        final signedPremium = _signedOptionPremium(order, qty);
        final isRoll = _isRollOrder(order);

        if (isRoll) {
          final acc = ensureAccumulator(item.timestamp);
          final closingLeg = _findLegByEffect(order.legs, 'close');
          final openingLeg = _findLegByEffect(order.legs, 'open');
          final strike = openingLeg?.strikePrice ?? closingLeg?.strikePrice;
          final exp = openingLeg?.expirationDate ?? closingLeg?.expirationDate;
          final dirLabel = signedPremium >= 0 ? 'credit' : 'debit';
          acc.addRoll(
            event: OptionCampaignEvent(
              id: 'opt_${order.id}',
              timestamp: item.timestamp,
              type: OptionCampaignEventType.optionRoll,
              label:
                  'Roll ${_fmtQty(qty)}x ${openingLeg?.optionType.toUpperCase() ?? 'OPT'} '
                  '($dirLabel)',
              cashFlow: signedPremium,
              optionStrike: strike,
              expirationDate: exp,
              quantity: qty,
              isRoll: true,
            ),
            signedPremium: signedPremium,
            closingLeg: closingLeg,
            openingLeg: openingLeg,
            contracts: qty,
          );
          if (acc.isFlat && acc.hasActivity) {
            closeCurrent(item.timestamp);
          }
        } else {
          final leg = order.legs.isNotEmpty ? order.legs.first : null;
          final optType = leg?.optionType.toLowerCase() ?? '';
          final effect = leg?.positionEffect?.toLowerCase() ?? '';
          final side = leg?.side?.toLowerCase() ?? '';
          final isOpenShort = (effect == 'open' ||
                  (effect.isEmpty && order.openingStrategy != null)) &&
              side == 'sell';
          final isCloseShort = (effect == 'close' ||
                  (effect.isEmpty && order.closingStrategy != null)) &&
              side == 'buy';

          OptionCampaignEventType type;
          String label;
          if (optType == 'put' && isOpenShort) {
            type = OptionCampaignEventType.cspOpen;
            label = 'STO ${_fmtQty(qty)}x ${_strikeLabel(leg)} Put';
          } else if (optType == 'put' && isCloseShort) {
            type = OptionCampaignEventType.cspClose;
            label = 'BTC ${_fmtQty(qty)}x ${_strikeLabel(leg)} Put';
          } else if (optType == 'call' && isOpenShort) {
            type = OptionCampaignEventType.ccOpen;
            label = 'STO ${_fmtQty(qty)}x ${_strikeLabel(leg)} Call';
          } else if (optType == 'call' && isCloseShort) {
            type = OptionCampaignEventType.ccClose;
            label = 'BTC ${_fmtQty(qty)}x ${_strikeLabel(leg)} Call';
          } else if (wheelOnly) {
            // Skip unrelated directional long options inside wheel campaigns
            // so their credits/debits never distort adjusted breakeven.
            continue;
          } else if (signedPremium >= 0) {
            type = OptionCampaignEventType.otherOptionCredit;
            label = 'Option credit (${_fmtQty(qty)}x)';
          } else {
            type = OptionCampaignEventType.otherOptionDebit;
            label = 'Option debit (${_fmtQty(qty)}x)';
          }

          final acc = ensureAccumulator(item.timestamp);
          acc.addSingleOption(
            event: OptionCampaignEvent(
              id: 'opt_${order.id}',
              timestamp: item.timestamp,
              type: type,
              label: label,
              cashFlow: signedPremium,
              optionStrike: leg?.strikePrice,
              expirationDate: leg?.expirationDate,
              quantity: qty,
            ),
            signedPremium: signedPremium,
            leg: leg,
            contracts: qty,
          );
          if (acc.isFlat && acc.hasActivity) {
            final isPendingSyntheticRoll = _isFollowedBySyntheticRollOpen(
              items: items,
              currentIndex: i,
              currentOrder: order,
              currentQty: qty,
            );
            if (!isPendingSyntheticRoll) {
              closeCurrent(item.timestamp);
            }
          }
        }
      }
    }

    if (current != null) {
      final lastExpiredAt = current!.expireLegsAsOf(referenceDate);
      final noLiveOption = isOptionOpenLive == false;
      final noLiveStock = isStockHeldLive == false;
      final missingLiveHolding =
          (noLiveOption && current!.shareCount.abs() <= 0.0001) ||
              (noLiveOption && noLiveStock);
      if (lastExpiredAt != null && current!.isFlat && current!.hasActivity) {
        closeCurrent(lastExpiredAt);
      } else if (missingLiveHolding && current!.hasActivity) {
        final fallbackClose = current!.events.isNotEmpty
            ? current!.events.last.timestamp
            : current!.startedAt;
        closeCurrent(lastExpiredAt ?? fallbackClose);
      } else {
        if (openingLot != null &&
            openingLot.shares > 0 &&
            openingLot.averageCost > 0 &&
            current!.shareCount <= 0.0001 &&
            current!.openShortCallContracts > 0) {
          current!.seedOpeningLot(openingLot);
        }
        results.add(
          current!.toCampaign(
            status: OptionCampaignStatus.open,
            closedAt: null,
            referenceDate: referenceDate,
          ),
        );
      }
    }

    return results;
  }

  static bool _isFollowedBySyntheticRollOpen({
    required List<_RawLedgerEntry> items,
    required int currentIndex,
    required OptionOrder currentOrder,
    required double currentQty,
  }) {
    final nextIndex = currentIndex + 1;
    if (nextIndex >= items.length) return false;
    final next = items[nextIndex];
    final nextOrder = next.optionOrder;
    if (nextOrder == null || _isRollOrder(nextOrder)) return false;
    final curLeg =
        currentOrder.legs.isNotEmpty ? currentOrder.legs.first : null;
    final nextLeg = nextOrder.legs.isNotEmpty ? nextOrder.legs.first : null;
    if (curLeg == null || nextLeg == null) return false;
    final curType = curLeg.optionType.toLowerCase();
    final nextType = nextLeg.optionType.toLowerCase();
    if (curType != nextType || (curType != 'put' && curType != 'call')) {
      return false;
    }
    final curEffect = curLeg.positionEffect?.toLowerCase() ?? '';
    final curSide = curLeg.side?.toLowerCase() ?? '';
    final nextEffect = nextLeg.positionEffect?.toLowerCase() ?? '';
    final nextSide = nextLeg.side?.toLowerCase() ?? '';
    final isCloseShort = (curEffect == 'close' ||
            (curEffect.isEmpty && currentOrder.closingStrategy != null)) &&
        curSide == 'buy';
    final isOpenShort = (nextEffect == 'open' ||
            (nextEffect.isEmpty && nextOrder.openingStrategy != null)) &&
        nextSide == 'sell';
    if (!isCloseShort || !isOpenShort) return false;
    if ((next.quantity - currentQty).abs() > 0.0001) return false;
    final gap = next.timestamp.difference(items[currentIndex].timestamp).abs();
    return gap <= const Duration(hours: 2);
  }

  static double _filledStockQuantity(InstrumentOrder order) {
    final state = order.state.toLowerCase().trim();
    if (_isInactiveState(state)) return 0.0;
    final cum = order.cumulativeQuantity ?? 0.0;
    if (cum > 0) return cum;
    if (state == 'filled' || state == 'executed') {
      return order.quantity ?? 0.0;
    }
    return 0.0;
  }

  static double _filledOptionQuantity(OptionOrder order) {
    final state = order.state.toLowerCase().trim();
    if (_isInactiveState(state)) return 0.0;
    final processed = order.processedQuantity ?? 0.0;
    if (processed > 0) return processed;
    if (state == 'filled' || state == 'executed') {
      return order.quantity ?? 0.0;
    }
    return 0.0;
  }

  static bool _isInactiveState(String state) {
    return state == 'cancelled' ||
        state == 'canceled' ||
        state == 'rejected' ||
        state == 'failed' ||
        state == 'queued' ||
        state == 'confirmed' ||
        state == 'unconfirmed' ||
        state == 'pending';
  }

  /// Returns positive cash flow for credits, negative for debits.
  static double _signedOptionPremium(OptionOrder order, double filledQty) {
    final rawTotal = order.processedPremium?.abs() ??
        order.premium?.abs() ??
        ((order.price ?? 0.0).abs() * 100.0 * filledQty);
    final dir = order.direction.toLowerCase().trim();
    if (dir == 'debit') return -rawTotal;
    if (dir == 'credit') return rawTotal;
    // Fallback to single-leg side if direction is missing.
    if (order.legs.isNotEmpty) {
      final side = order.legs.first.side?.toLowerCase() ?? '';
      return side == 'buy' ? -rawTotal : rawTotal;
    }
    return rawTotal;
  }

  static bool _isRollOrder(OptionOrder order) {
    final opening = order.openingStrategy?.toLowerCase() ?? '';
    final closing = order.closingStrategy?.toLowerCase() ?? '';
    if (opening.contains('roll') || closing.contains('roll')) return true;
    if (order.legs.length == 2) {
      final effects = order.legs
          .map((l) => (l.positionEffect ?? '').toLowerCase().trim())
          .toSet();
      final types =
          order.legs.map((l) => l.optionType.toLowerCase().trim()).toSet();
      if (effects.contains('open') &&
          effects.contains('close') &&
          types.length == 1) {
        return true;
      }
    }
    return false;
  }

  static OptionLeg? _findLegByEffect(List<OptionLeg> legs, String effect) {
    for (final leg in legs) {
      if ((leg.positionEffect ?? '').toLowerCase().trim() == effect) {
        return leg;
      }
    }
    return null;
  }

  static String _resolveStockSymbol(
    InstrumentOrder order,
    Map<String, String> instrumentSymbols,
  ) {
    final fromObj = order.instrumentObj?.symbol;
    if (fromObj != null && fromObj.trim().isNotEmpty) {
      return _normalizeSymbol(fromObj);
    }
    final fromUrl = instrumentSymbols[order.instrument];
    if (fromUrl != null && fromUrl.trim().isNotEmpty) {
      return _normalizeSymbol(fromUrl);
    }
    final fromId = instrumentSymbols[order.instrumentId];
    if (fromId != null && fromId.trim().isNotEmpty) {
      return _normalizeSymbol(fromId);
    }
    return '';
  }

  static String _resolveOptionEventSymbol(
    OptionEvent event,
    Map<String, String> optionUrlToSymbol,
    Map<String, String> instrumentSymbols,
  ) {
    final fromOpt = optionUrlToSymbol[event.option];
    if (fromOpt != null && fromOpt.isNotEmpty) return fromOpt;
    for (final comp in event.equityComponents) {
      final mapped = instrumentSymbols[comp];
      if (mapped != null && mapped.isNotEmpty) return _normalizeSymbol(mapped);
    }
    return '';
  }

  static String _normalizeSymbol(String raw) {
    return raw.trim().toUpperCase();
  }

  static String _fmtQty(double qty) {
    return qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(2);
  }

  static String _strikeLabel(OptionLeg? leg) {
    if (leg?.strikePrice == null) return '';
    final s = leg!.strikePrice!;
    return s == s.roundToDouble()
        ? '\$${s.toInt()}'
        : '\$${s.toStringAsFixed(2)}';
  }
}

class _RawLedgerEntry {
  final DateTime timestamp;
  final int sortPriority;
  final InstrumentOrder? stockOrder;
  final OptionOrder? optionOrder;
  final OptionEvent? optionEvent;
  final DividendPaymentEvent? dividend;
  final String? dividendKey;
  final double quantity;
  final double price;

  const _RawLedgerEntry({
    required this.timestamp,
    required this.sortPriority,
    this.stockOrder,
    this.optionOrder,
    this.optionEvent,
    this.dividend,
    this.dividendKey,
    required this.quantity,
    required this.price,
  });
}

class _OpenShortLeg {
  final String optionType; // 'put' or 'call'
  final double strike;
  final DateTime? expirationDate;
  double contracts;

  _OpenShortLeg({
    required this.optionType,
    required this.strike,
    required this.expirationDate,
    required this.contracts,
  });

  bool isExpiredAsOf(DateTime asOf) {
    final exp = expirationDate;
    if (exp == null) return false;
    final expEnd = DateTime(exp.year, exp.month, exp.day, 23, 59, 59);
    return expEnd.isBefore(asOf);
  }
}

class _CampaignAccumulator {
  final String id;
  final String symbol;
  final DateTime startedAt;
  final List<OptionCampaignEvent> events = [];
  final List<_OpenShortLeg> _openShortLegs = [];

  double shareCount = 0.0;
  double grossStockBasis = 0.0;
  double netOptionPremium = 0.0;
  double netDividendCredits = 0.0;
  double totalRollCreditsDebits = 0.0;
  int rollCount = 0;

  double realizedCashPnl = 0.0;
  double peakCapitalAtRisk = 0.0;
  bool hasSeededOpeningLot = false;
  OptionCampaignEvent? _lastShortClose;

  _CampaignAccumulator({
    required this.id,
    required this.symbol,
    required this.startedAt,
  });

  int? nearestOpenShortLegDte(DateTime referenceDate) {
    int? nearest;
    final refDay =
        DateTime(referenceDate.year, referenceDate.month, referenceDate.day);
    for (final leg in _openShortLegs) {
      final exp = leg.expirationDate;
      if (exp == null) continue;
      final expDay = DateTime(exp.year, exp.month, exp.day);
      final dte = expDay.difference(refDay).inDays;
      if (nearest == null || dte < nearest) {
        nearest = dte;
      }
    }
    return nearest;
  }

  void seedOpeningLot(OptionCampaignOpeningLot lot) {
    if (lot.shares <= 0 || lot.averageCost <= 0) return;
    final cost = lot.shares * lot.averageCost;
    shareCount = lot.shares;
    grossStockBasis = cost;
    hasSeededOpeningLot = true;
    events.insert(
      0,
      OptionCampaignEvent(
        id: 'seed_$symbol',
        timestamp: startedAt,
        type: OptionCampaignEventType.stockBuy,
        label:
            'Est. opening lot (${OptionCampaignLedgerService._fmtQty(lot.shares)} sh @ '
            '\$${lot.averageCost.toStringAsFixed(2)})',
        cashFlow: 0.0,
        shareDelta: lot.shares,
        quantity: lot.shares,
      ),
    );
    _recordPeakCapital();
  }

  double get openShortPutContracts => _openShortLegs
      .where((l) => l.optionType == 'put')
      .fold(0.0, (sum, l) => sum + l.contracts);

  double get openShortPutCollateral => _openShortLegs
      .where((l) => l.optionType == 'put')
      .fold(0.0, (sum, l) => sum + l.strike * 100.0 * l.contracts);

  double get openShortCallContracts => _openShortLegs
      .where((l) => l.optionType == 'call')
      .fold(0.0, (sum, l) => sum + l.contracts);

  bool get isFlat =>
      shareCount.abs() <= 0.0001 &&
      openShortPutContracts.abs() <= 0.0001 &&
      openShortCallContracts.abs() <= 0.0001;

  bool get hasActivity => events.isNotEmpty;

  double? get openShortPutStrike {
    final puts = openShortPutContracts;
    if (puts <= 0) return null;
    return openShortPutCollateral / (puts * 100.0);
  }

  /// Removes short option legs whose expiration date is strictly before [asOf].
  /// Returns the latest expired leg's expiration date, or null if none expired.
  DateTime? expireLegsAsOf(DateTime asOf) {
    DateTime? latestExpired;
    _openShortLegs.removeWhere((leg) {
      if (!leg.isExpiredAsOf(asOf)) return false;
      final exp = leg.expirationDate!;
      if (latestExpired == null || exp.isAfter(latestExpired!)) {
        latestExpired = exp;
      }
      return true;
    });
    return latestExpired;
  }

  void _openShortLeg({
    required String optionType,
    required double strike,
    required DateTime? expirationDate,
    required double contracts,
  }) {
    if (contracts <= 0) return;
    _openShortLegs.add(
      _OpenShortLeg(
        optionType: optionType,
        strike: strike,
        expirationDate: expirationDate,
        contracts: contracts,
      ),
    );
  }

  void _closeShortLeg({
    required String optionType,
    required double? strike,
    required double contracts,
  }) {
    var remaining = contracts;
    // Prefer matching strike first, then FIFO.
    if (strike != null) {
      for (final leg in _openShortLegs) {
        if (remaining <= 0.0001) break;
        if (leg.optionType != optionType) continue;
        if ((leg.strike - strike).abs() > 0.01) continue;
        final take = math.min(remaining, leg.contracts);
        leg.contracts -= take;
        remaining -= take;
      }
    }
    for (final leg in _openShortLegs) {
      if (remaining <= 0.0001) break;
      if (leg.optionType != optionType || leg.contracts <= 0.0001) continue;
      final take = math.min(remaining, leg.contracts);
      leg.contracts -= take;
      remaining -= take;
    }
    _openShortLegs.removeWhere((l) => l.contracts <= 0.0001);
  }

  void _recordPeakCapital() {
    final activeCapital =
        math.max(0.0, grossStockBasis) + openShortPutCollateral;
    if (activeCapital > peakCapitalAtRisk) {
      peakCapitalAtRisk = activeCapital;
    }
  }

  void addStockBuy({
    required OptionCampaignEvent event,
    required double shares,
    required double cost,
  }) {
    events.add(event);
    shareCount += shares;
    grossStockBasis += cost;
    realizedCashPnl -= cost;
    _recordPeakCapital();
  }

  void addStockSell({
    required OptionCampaignEvent event,
    required double shares,
    required double proceeds,
  }) {
    events.add(event);
    final sellQty = math.min(shares, shareCount);
    if (shareCount > 0 && sellQty > 0) {
      final avgCost = grossStockBasis / shareCount;
      grossStockBasis = math.max(0.0, grossStockBasis - (avgCost * sellQty));
      shareCount = math.max(0.0, shareCount - sellQty);
      realizedCashPnl += shares > 0 ? proceeds * (sellQty / shares) : 0.0;
    }
  }

  void addDividend(OptionCampaignEvent event, double amount) {
    events.add(event);
    netDividendCredits += amount;
    realizedCashPnl += amount;
  }

  void addAssignmentEvent(
    OptionCampaignEvent event, {
    required bool isPutAssignment,
    required double contracts,
  }) {
    events.add(event);
    _closeShortLeg(
      optionType: isPutAssignment ? 'put' : 'call',
      strike: event.optionStrike,
      contracts: contracts,
    );
  }

  void addRoll({
    required OptionCampaignEvent event,
    required double signedPremium,
    required OptionLeg? closingLeg,
    required OptionLeg? openingLeg,
    required double contracts,
  }) {
    events.add(event);
    netOptionPremium += signedPremium;
    totalRollCreditsDebits += signedPremium;
    realizedCashPnl += signedPremium;
    rollCount++;

    final closeType = closingLeg?.optionType.toLowerCase() ?? '';
    final openType = openingLeg?.optionType.toLowerCase() ?? '';
    if (closeType == 'put' || closeType == 'call') {
      _closeShortLeg(
        optionType: closeType,
        strike: closingLeg?.strikePrice,
        contracts: contracts,
      );
    }

    if (openType == 'put' || openType == 'call') {
      _openShortLeg(
        optionType: openType,
        strike: openingLeg?.strikePrice ?? 0.0,
        expirationDate: openingLeg?.expirationDate,
        contracts: contracts,
      );
    }
    _recordPeakCapital();
  }

  void addSingleOption({
    required OptionCampaignEvent event,
    required double signedPremium,
    required OptionLeg? leg,
    required double contracts,
  }) {
    events.add(event);
    netOptionPremium += signedPremium;
    realizedCashPnl += signedPremium;

    if (event.type == OptionCampaignEventType.cspOpen) {
      _openShortLeg(
        optionType: 'put',
        strike: leg?.strikePrice ?? 0.0,
        expirationDate: leg?.expirationDate,
        contracts: contracts,
      );
      _maybePairSyntheticRoll(
        event: event,
        closeType: OptionCampaignEventType.cspClose,
        signedPremium: signedPremium,
        contracts: contracts,
      );
    } else if (event.type == OptionCampaignEventType.cspClose) {
      _closeShortLeg(
        optionType: 'put',
        strike: leg?.strikePrice,
        contracts: contracts,
      );
      _lastShortClose = event;
    } else if (event.type == OptionCampaignEventType.ccOpen) {
      _openShortLeg(
        optionType: 'call',
        strike: leg?.strikePrice ?? 0.0,
        expirationDate: leg?.expirationDate,
        contracts: contracts,
      );
      _maybePairSyntheticRoll(
        event: event,
        closeType: OptionCampaignEventType.ccClose,
        signedPremium: signedPremium,
        contracts: contracts,
      );
    } else if (event.type == OptionCampaignEventType.ccClose) {
      _closeShortLeg(
        optionType: 'call',
        strike: leg?.strikePrice,
        contracts: contracts,
      );
      _lastShortClose = event;
    }
    _recordPeakCapital();
  }

  /// Pairs a separate BTC followed by a matching STO within 2 hours as a roll.
  void _maybePairSyntheticRoll({
    required OptionCampaignEvent event,
    required OptionCampaignEventType closeType,
    required double signedPremium,
    required double contracts,
  }) {
    final prev = _lastShortClose;
    if (prev == null || prev.type != closeType) return;
    final gap = event.timestamp.difference(prev.timestamp).abs();
    if (gap > const Duration(hours: 2)) return;
    if ((prev.quantity - contracts).abs() > 0.0001) return;
    rollCount++;
    totalRollCreditsDebits += prev.cashFlow + signedPremium;
    _lastShortClose = null;
  }

  OptionCampaign toCampaign({
    required OptionCampaignStatus status,
    required DateTime? closedAt,
    required DateTime referenceDate,
  }) {
    return OptionCampaign(
      id: id,
      symbol: symbol,
      status: status,
      startedAt: startedAt,
      closedAt: closedAt,
      shareCount: shareCount,
      grossStockBasis: grossStockBasis,
      netOptionPremium: netOptionPremium,
      netDividendCredits: netDividendCredits,
      totalRollCreditsDebits: totalRollCreditsDebits,
      rollCount: rollCount,
      openShortPutCollateral: openShortPutCollateral,
      openShortPutContracts: openShortPutContracts,
      openShortCallContracts: openShortCallContracts,
      openShortPutStrike: openShortPutStrike,
      realizedCampaignPnl: realizedCashPnl,
      capitalAtRisk: peakCapitalAtRisk,
      referenceDate: referenceDate,
      nearestOpenShortLegDte: status == OptionCampaignStatus.open
          ? nearestOpenShortLegDte(referenceDate)
          : null,
      hasSeededOpeningLot: hasSeededOpeningLot,
      events: List.unmodifiable(events),
    );
  }
}
