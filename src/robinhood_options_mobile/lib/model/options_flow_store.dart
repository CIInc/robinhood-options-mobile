import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'dart:math';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/option_flow_alert.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';

enum FlowSortOption { time, premium, strike, expiration, volOi, score }

class OptionsFlowStore extends ChangeNotifier {
  static const Map<String, String> flagDocumentation = {
    'SWEEP':
        'Orders executed across multiple exchanges to fill a large order quickly. Indicates urgency and stealth. Often a sign of institutional buying.',
    'BLOCK':
        'Large privately negotiated orders. Often institutional rebalancing or hedging. Less urgent than sweeps.',
    'DARK POOL':
        'Off-exchange trading. Used by institutions to hide intent and avoid market impact. Can indicate accumulation.',
    'BULLISH':
        'Positive sentiment. Calls bought at Ask or Puts sold at Bid. Expecting price to rise.',
    'BEARISH':
        'Negative sentiment. Puts bought at Ask or Calls sold at Bid. Expecting price to fall.',
    'NEUTRAL':
        'Neutral sentiment. Trade executed between bid and ask, or straddle/strangle strategy.',
    'ITM':
        'In The Money. Strike price is favorable (e.g. Call Strike < Stock Price). Higher probability, more expensive. Often used for stock replacement.',
    'OTM':
        'Out The Money. Strike price is not yet favorable. Lower probability, cheaper, higher leverage. Pure directional speculation.',
    'WHALE':
        'Massive institutional order >\$1M premium. Represents highest conviction from major players.',
    'Super Whale':
        'Ultra-large institutional order >\$5M premium. Extremely rare, highest conviction.',
    'Institutional':
        'Large block trade (>\$2M) suggesting institutional accumulation or hedging.',
    'Golden Sweep':
        'Large sweep order >\$1M premium executed at/above ask. Strong directional betting.',
    'Steamroller':
        'Massive size (>\$500k), short term (<30 days), aggressive OTM sweep.',
    'Mega Vol':
        'Volume is >10x Open Interest. Extreme unusual activity indicating major new positioning.',
    'Vol Explosion':
        'Volume is >5x Open Interest. Significant unusual activity.',
    'High Vol/OI': 'Volume is >1.5x Open Interest. Indicates unusual interest.',
    'New Position':
        'Volume exceeds Open Interest, confirming new contracts are being opened.',
    'Aggressive':
        'Order executed at or above the ask price, showing urgency to enter the position.',
    'Tight Spread':
        'Bid-Ask spread < 5%. Indicates high liquidity and potential institutional algo execution.',
    'Wide Spread':
        'Bid-Ask spread > 20%. Warning: Low liquidity or poor execution prices.',
    'Bullish Divergence':
        'Call buying while stock is down. Smart money betting on a reversal.',
    'Bearish Divergence':
        'Put buying while stock is up. Smart money betting on a reversal.',
    'Panic Hedge':
        'Short-dated (<7 days), OTM puts with high volume (>5k) and OI (>1k). Fear/hedging against crash.',
    'Gamma Squeeze':
        'Short-dated (<7 days), OTM calls with high volume (>5k) and OI (>1k). Can force dealer buying.',
    'Contrarian':
        'Trade direction opposes current stock trend (>2% move). Betting on reversal.',
    'Earnings Play':
        'Options expiring shortly after earnings (2-14 days). Betting on volatility event.',
    'IV Crush Risk':
        'High IV ahead of earnings (0-2 days). Elevated risk of volatility crush.',
    'Floor Protection':
        'Deep OTM put volume indicating institutional downside protection.',
    'Extreme IV':
        'Implied Volatility > 250%. Extreme fear/greed or binary event.',
    'High IV': 'Implied Volatility > 100%. Market pricing in a massive move.',
    'Low IV': 'Implied Volatility < 20%. Options are cheap. Good for buying.',
    'Cheap Vol':
        'High volume (>2000) on low-priced options (<\$0.50). Speculative activity on cheap contracts.',
    'High Premium':
        'Significant volume (>100) on expensive options (>\$20.00). High capital commitment per contract.',
    '0DTE': 'Expires today. Maximum gamma risk/reward. Pure speculation.',
    'Weekly OTM':
        'Expires < 1 week and Out-of-the-Money with volume > 500. Short-term speculative bet.',
    'LEAPS': 'Expires > 1 year. Long-term investment substitute for stock.',
    'Lotto':
        'Cheap OTM (>15%) options (< \$1.00). High risk, potential 10x+ return.',
    'ATM Flow':
        'At-The-Money options (strike within 1% of spot). High Gamma potential, often used by market makers.',
    'Deep ITM':
        'Deep In-The-Money contracts (>10% ITM). Often used as a stock replacement strategy.',
    'Deep OTM':
        'Deep Out-Of-The-Money contracts (>15% OTM). Aggressive speculative bets.',
    'UNUSUAL':
        'Volume > Open Interest. Indicates new positioning and potential institutional interest.',
    'Above Ask':
        'Trade executed at a price higher than the ask price. Indicates extreme urgency to buy.',
    'Below Bid':
        'Trade executed at a price lower than the bid price. Indicates extreme urgency to sell.',
    'Mid Market':
        'Trade executed between the bid and ask prices. Often indicates a negotiated block trade or less urgency.',
    'Ask Side': 'Trade executed at the ask price. Indicates buying pressure.',
    'Bid Side': 'Trade executed at the bid price. Indicates selling pressure.',
    'Large Block / Dark Pool':
        'Large block trade, possibly executed off-exchange (Dark Pool). Institutional accumulation or distribution.',
  };

  static const Map<String, String> flagRecommendations = {
    'SWEEP':
        'Confirm the trade side, premium, and repeated same-direction sweeps before treating urgency as directional conviction.',
    'BLOCK':
        'Treat as context rather than a standalone entry; blocks may be negotiated hedges or portfolio transfers.',
    'DARK POOL':
        'Wait for price and volume confirmation because off-exchange activity does not reveal whether the position is directional.',
    'BULLISH':
        'Confirm with the underlying trend and support levels, then define downside risk before considering bullish exposure.',
    'BEARISH':
        'Confirm with the underlying trend and resistance levels, then define upside risk before considering bearish exposure.',
    'NEUTRAL':
        'Avoid assigning direction without related legs or follow-up flow that clarifies the strategy.',
    'ITM':
        'Compare break-even, liquidity, and capital at risk with owning or shorting the underlying.',
    'OTM':
        'Require a clear catalyst and keep position size small because time decay and low probability of profit can dominate.',
    'WHALE':
        'Look for repeated flow, execution at the ask or bid, and price confirmation; large premium alone may represent a hedge.',
    'Super Whale':
        'Validate whether the order is opening and directional before following; unusually large trades often hedge broader portfolios.',
    'Institutional':
        'Use as supporting evidence only after checking execution side, open interest, and related trades.',
    'Golden Sweep':
        'Prioritize repeated same-direction sweeps with liquid contracts and confirm the underlying breaks a relevant level.',
    'Steamroller':
        'Treat as a short-term, high-risk signal; verify liquidity and use predefined loss limits.',
    'Mega Vol':
        'Check whether volume creates new open interest after settlement and seek price confirmation before acting.',
    'Vol Explosion':
        'Investigate the catalyst and execution side, then confirm the activity is not closing volume.',
    'High Vol/OI':
        'Use the ratio as an unusual-activity filter, not proof of a new directional position.',
    'New Position':
        'Recheck next-session open interest when available; intraday volume above prior open interest does not guarantee opening trades.',
    'Aggressive':
        'Confirm the quote was current and look for repeated aggressive fills before inferring sustained demand.',
    'Tight Spread':
        'Prefer limit orders near the midpoint and compare displayed size before execution.',
    'Wide Spread':
        'Avoid market orders; reduce size or skip the trade when a reasonable limit price cannot fill.',
    'Bullish Divergence':
        'Wait for the underlying to stabilize or reclaim support; divergence can persist while price continues lower.',
    'Bearish Divergence':
        'Wait for rejection at resistance or a trend break; divergence can persist while price continues higher.',
    'Panic Hedge':
        'Do not assume outright bearish speculation; compare with existing put interest and broader market stress.',
    'Gamma Squeeze':
        'Require rising underlying price and concentrated near-dated call activity; cap risk because squeeze conditions can reverse quickly.',
    'Contrarian':
        'Wait for reversal confirmation and use smaller size because trading against momentum carries elevated timing risk.',
    'Earnings Play':
        'Compare the option-implied move with your expected move and plan for post-earnings volatility contraction.',
    'IV Crush Risk':
        'Avoid buying elevated volatility without a move large enough to offset likely post-event IV contraction.',
    'Floor Protection':
        'Interpret as insurance unless other evidence shows speculative put buying; avoid using it alone as a bearish entry.',
    'Extreme IV':
        'Identify the event driving volatility and use defined-risk structures; avoid uncovered short-volatility exposure.',
    'High IV':
        'Compare IV rank and expected move before paying premium, and account for volatility contraction.',
    'Low IV':
        'Confirm a catalyst or directional thesis; low implied volatility can remain low and does not make an option inexpensive by itself.',
    'Cheap Vol':
        'Verify liquidity and probability of reaching the strike; low contract price can still imply a near-total-loss outcome.',
    'High Premium':
        'Compare contract price with intrinsic value and spread quality; expensive contracts are not automatically high conviction.',
    '0DTE':
        'Use only defined risk and an amount you can lose entirely; gamma and time decay can change exposure within minutes.',
    'Weekly OTM':
        'Require a near-term catalyst and defined risk, with enough expected movement to overcome rapid time decay.',
    'LEAPS':
        'Check liquidity, break-even, and implied volatility, then size for long-duration drawdowns.',
    'Lotto':
        'Treat as speculation with a high probability of total loss and keep exposure minimal.',
    'ATM Flow':
        'Monitor the underlying around the strike and expiration; gamma exposure can amplify moves in either direction.',
    'Deep ITM':
        'Compare delta, spread, and remaining extrinsic value with a stock position before using it as a substitute.',
    'Deep OTM':
        'Require a specific catalyst and minimal sizing because the contract has a low probability of finishing in the money.',
    'UNUSUAL':
        'Confirm execution side, catalyst, and next-session open interest before interpreting unusual volume as directional.',
    'Above Ask':
        'Check quote timing and repeated fills; a single print above the ask can be stale or part of a multi-leg order.',
    'Below Bid':
        'Check quote timing and repeated fills; a single print below the bid can be stale or part of a multi-leg order.',
    'Mid Market':
        'Treat direction as unknown unless related legs, open-interest changes, or subsequent flow clarify intent.',
    'Ask Side':
        'Look for repeated ask-side fills and underlying confirmation before interpreting the trade as buying pressure.',
    'Bid Side':
        'Look for repeated bid-side fills and underlying confirmation before interpreting the trade as selling pressure.',
    'Large Block / Dark Pool':
        'Treat direction as uncertain and wait for related flow or price confirmation before considering a trade.',
  };

  static const Map<String, List<String>> flagCategories = {
    'Volume & Institutional': [
      'Super Whale',
      'WHALE',
      'Institutional',
      'Golden Sweep',
      'Steamroller',
      'Mega Vol',
      'Vol Explosion',
      'High Vol/OI',
      'New Position',
      'Aggressive',
      'High Premium',
      'Tight Spread',
      'Wide Spread',
    ],
    'Strategy & Sentiment': [
      'Bullish Divergence',
      'Bearish Divergence',
      'Panic Hedge',
      'Gamma Squeeze',
      'Floor Protection',
      'Contrarian',
      'Earnings Play',
    ],
    'Volatility': [
      'Extreme IV',
      'High IV',
      'Low IV',
      'IV Crush Risk',
      'Cheap Vol',
    ],
    'Moneyness & Time': [
      '0DTE',
      'Weekly OTM',
      'LEAPS',
      'Lotto',
      'ATM Flow',
      'Deep ITM',
      'Deep OTM',
    ],
  };

  final List<OptionFlowItem> _allItems = [];
  List<OptionFlowItem> _items = [];
  List<OptionFlowAlert> _alerts = [];
  bool _isLoading = false;
  String? _filterSymbol;
  List<String>? _filterSymbols;
  Sentiment? _filterSentiment;
  bool _filterUnusual = false;
  bool _filterHighConviction = false;
  String? _filterMoneyness; // 'ITM', 'OTM'
  FlowType? _filterFlowType;
  String? _filterExpiration; // '0-7', '8-30', '30+'
  String? _filterSector;
  double? _filterMinCap; // in billions
  double? _filterMinPremium;
  List<String>? _filterFlags;
  FlowSortOption _sortOption = FlowSortOption.score;

  List<OptionFlowItem> get items => _items;
  List<OptionFlowItem> get allItems => _allItems;
  List<OptionFlowAlert> get alerts => _alerts;
  bool get isLoading => _isLoading;
  String? get filterSymbol => _filterSymbol;
  List<String>? get filterSymbols => _filterSymbols;
  Sentiment? get filterSentiment => _filterSentiment;
  bool get filterUnusual => _filterUnusual;
  bool get filterHighConviction => _filterHighConviction;
  String? get filterMoneyness => _filterMoneyness;
  FlowType? get filterFlowType => _filterFlowType;
  String? get filterExpiration => _filterExpiration;
  String? get filterSector => _filterSector;
  double? get filterMinCap => _filterMinCap;
  double? get filterMinPremium => _filterMinPremium;
  List<String>? get filterFlags => _filterFlags;
  FlowSortOption get sortOption => _sortOption;

  List<DateTime> get expirationDates {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dates = _allItems
        .map((i) => i.expirationDate)
        .where((d) {
          final exp = DateTime(d.year, d.month, d.day);
          return !exp.isBefore(today);
        })
        .toSet()
        .toList();
    dates.sort();
    return dates;
  }

  double get totalBullishPremium => _items
      .where((i) => i.sentiment == Sentiment.bullish)
      .fold(0.0, (total, item) => total + item.premium);

  double get totalBearishPremium => _items
      .where((i) => i.sentiment == Sentiment.bearish)
      .fold(0.0, (total, item) => total + item.premium);

  OptionsFlowStore() {
    // Load initial data
    // refresh();
    loadAlerts();
  }

  Future<void> loadAlerts() async {
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('getOptionAlerts')
          .call();
      final data = Map<String, dynamic>.from(result.data);
      _alerts = (data['alerts'] as List).map((e) {
        final map = Map<String, dynamic>.from(e as Map);
        return OptionFlowAlert.fromMap(map['id'] as String, map);
      }).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('Error loading alerts: $e');
    }
  }

  Future<void> createAlert({
    required String symbol,
    double? minPremium,
    int? minVolume,
    String? sentiment,
    String? condition,
    String? expirationRange,
    List<String>? flags,
    String priority = 'high',
    String sound = 'default',
    List<String> channels = const ['push', 'in_app'],
  }) async {
    try {
      await FirebaseFunctions.instance.httpsCallable('createOptionAlert').call({
        'symbol': symbol,
        'minPremium': minPremium,
        'minVolume': minVolume,
        'sentiment': sentiment,
        'condition': condition,
        'expirationRange': expirationRange,
        'flags': flags,
        'priority': priority,
        'sound': sound,
        'channels': channels,
      });
      await loadAlerts();
    } catch (e) {
      debugPrint('Error creating alert: $e');
      rethrow;
    }
  }

  Future<void> deleteAlert(String alertId) async {
    try {
      await FirebaseFunctions.instance.httpsCallable('deleteOptionAlert').call({
        'alertId': alertId,
      });
      await loadAlerts();
    } catch (e) {
      debugPrint('Error deleting alert: $e');
      rethrow;
    }
  }

  Future<void> toggleAlert(String alertId, bool isActive) async {
    try {
      await FirebaseFunctions.instance.httpsCallable('toggleOptionAlert').call({
        'alertId': alertId,
        'isActive': isActive,
      });
      await loadAlerts();
    } catch (e) {
      debugPrint('Error toggling alert: $e');
      rethrow;
    }
  }

  void setFilters({
    String? symbol,
    Sentiment? sentiment,
    bool? highConviction,
    bool? unusual,
    String? moneyness,
    FlowType? flowType,
    String? expiration,
    String? sector,
    double? minCap,
    List<String>? flags,
  }) {
    _filterSymbol = symbol;
    _filterSentiment = sentiment;
    _filterHighConviction = highConviction ?? false;
    _filterUnusual = unusual ?? false;
    _filterMoneyness = moneyness;
    _filterFlowType = flowType;
    _filterExpiration = expiration;
    _filterSector = sector;
    _filterMinCap = minCap;
    _filterFlags = flags;
    refresh();
  }

  void setFilterSymbol(String? symbol) {
    final sameFilter =
        _filterSymbol == symbol && _filterSymbols == null && items.isNotEmpty;
    _filterSymbol = symbol;
    _filterSymbols = null;
    if (!sameFilter) {
      refresh();
    }
  }

  void setFilterSymbols(List<String>? symbols) {
    final prev = _filterSymbols?.map((s) => s.toUpperCase()).toSet();
    final next = symbols?.map((s) => s.toUpperCase()).toSet();
    final sameSet = prev != null &&
        next != null &&
        prev.length == next.length &&
        prev.containsAll(next);
    final sameFilter = sameSet && _filterSymbol == null && items.isNotEmpty;
    _filterSymbols = symbols;
    _filterSymbol = null;
    if (!sameFilter) {
      refresh();
    }
  }

  void setFilterSentiment(Sentiment? sentiment) {
    _filterSentiment = sentiment;
    _applyFilters();
    notifyListeners();
  }

  void setFilterUnusual(bool unusual) {
    _filterUnusual = unusual;
    _applyFilters();
    notifyListeners();
  }

  void setFilterHighConviction(bool highConviction) {
    _filterHighConviction = highConviction;
    _applyFilters();
    notifyListeners();
  }

  void setFilterMoneyness(String? moneyness) {
    _filterMoneyness = moneyness;
    _applyFilters();
    notifyListeners();
  }

  void setFilterFlowType(FlowType? flowType) {
    _filterFlowType = flowType;
    _applyFilters();
    notifyListeners();
  }

  void setFilterExpiration(String? expiration) {
    _filterExpiration = expiration;
    refresh();
  }

  void setFilterSector(String? sector) {
    _filterSector = sector;
    _applyFilters();
    notifyListeners();
  }

  void setFilterMinCap(double? minCap) {
    _filterMinCap = minCap;
    _applyFilters();
    notifyListeners();
  }

  void setFilterMinPremium(double? minPremium) {
    _filterMinPremium = minPremium;
    _applyFilters();
    notifyListeners();
  }

  void setFilterFlags(List<String>? flags) {
    _filterFlags = flags;
    _applyFilters();
    notifyListeners();
  }

  void setSortOption(FlowSortOption option) {
    _sortOption = option;
    _applyFilters();
    notifyListeners();
  }

  int _getDaysDifference(DateTime date1, DateTime date2) {
    final d1 = DateTime(date1.year, date1.month, date1.day);
    final d2 = DateTime(date2.year, date2.month, date2.day);
    return d2.difference(d1).inDays;
  }

  List<DateTime> _filterExpirationDates(List<DateTime> dates, String? filter) {
    if (filter == null) return dates;
    final now = DateTime.now();
    return dates.where((date) {
      final days = _getDaysDifference(now, date);
      if (filter == '0-7') return days >= -1 && days <= 7;
      if (filter == '8-30') return days > 7 && days <= 30;
      if (filter == '30+') return days > 30;
      return true;
    }).toList();
  }

  bool _isDateInOptions(DateTime date, List<dynamic> options) {
    return options.any((opt) {
      final calls = opt['calls'] as List?;
      final puts = opt['puts'] as List?;
      final c = calls?.isNotEmpty == true ? calls![0] : null;
      final p = puts?.isNotEmpty == true ? puts![0] : null;
      if (c == null && p == null) return false;

      dynamic val;
      if (c != null && c['expiration'] != null) {
        val = c['expiration'];
      } else if (p != null && p['expiration'] != null) {
        val = p['expiration'];
      }

      DateTime? expDate;
      if (val is DateTime) {
        expDate = val.isUtc ? val : val.toUtc();
      } else if (val is Timestamp) {
        // TODO: Should not occur, to remove
        expDate = val.toDate().toUtc();
      } else {
        debugPrint('Unexpected expiration date type: ${val.runtimeType}');
      }
      // else if (val is DateTime) {
      //   expDate = val;
      // } else if (val is int) {
      //   expDate = DateTime.fromMillisecondsSinceEpoch(val * 1000);
      // } else if (val is Map && val['raw'] is int) {
      //   expDate = DateTime.fromMillisecondsSinceEpoch(val['raw'] * 1000);
      // }

      if (expDate == null) return false;
      return _getDaysDifference(expDate, date) == 0;
    });
  }

  Future<List<OptionFlowItem>> fetchYahooFlowItems(
      String symbol, String? expiration,
      {Function(List<OptionFlowItem>)? onChunkLoaded}) async {
    try {
      final db = FirebaseFirestore.instance;
      final docRef = db.collection('yahoo_options_results').doc(symbol);

      Map<String, dynamic>? cachedResult;
      final doc = await docRef.get();

      if (doc.exists) {
        final data = doc.data();
        if (data != null) {
          // final lastUpdated = data['lastUpdated'] as int? ?? 0;
          // // 30 days TTL
          // if (DateTime.now().millisecondsSinceEpoch - lastUpdated <
          //     30 * 24 * 60 * 60 * 1000) {
          cachedResult = data;
          // }

          // Fetch expirations from subcollection
          final expirationsSnapshot =
              await docRef.collection('expirations').get();
          if (expirationsSnapshot.docs.isNotEmpty) {
            final options =
                expirationsSnapshot.docs.map((d) => d.data()).toList();
            cachedResult['options'] = options;
          }
        }
      }

      final yahooService = YahooService();
      if (cachedResult == null) {
        final result = await yahooService.getOptionChain(symbol);

        if (result.isEmpty) {
          return [];
        }

        // Initial processing to match Firestore structure
        cachedResult = Map<String, dynamic>.from(result);
        // cachedResult['lastUpdated'] = DateTime.now().millisecondsSinceEpoch;

        // Fetch sector if missing
        if (cachedResult['quote'] != null &&
            cachedResult['quote']['sector'] == null) {
          try {
            final profileData = await yahooService.getAssetProfile(symbol);
            if (profileData['quoteSummary'] != null &&
                profileData['quoteSummary']['result'] != null &&
                (profileData['quoteSummary']['result'] as List).isNotEmpty) {
              final profile =
                  profileData['quoteSummary']['result'][0]['assetProfile'];
              if (profile != null) {
                if (cachedResult['quote'] is Map) {
                  cachedResult['quote']['sector'] = profile['sector'];
                  cachedResult['quote']['industry'] = profile['industry'];
                }
              }
            }
          } catch (e) {
            debugPrint('Error fetching asset profile: $e');
          }
        }

        // Persist initial cache (fire and forget)
        _saveYahooOptionsResult(docRef, cachedResult).catchError((e) {
          debugPrint('Error persisting yahoo options result: $e');
        });
        // await docRef.set(_sanitizeForFirestore(cachedResult));
      }

      // Now we have cachedResult (either from DB or fresh fetch)
      final expirationDatesRaw = cachedResult['expirationDates'] as List?;
      final List<DateTime> expirationDates = expirationDatesRaw
              ?.map((e) {
                if (e is Timestamp) return e.toDate().toUtc();
                if (e is int) {
                  return DateTime.fromMillisecondsSinceEpoch(e * 1000,
                      isUtc: true);
                }
                if (e is DateTime) return e.isUtc ? e : e.toUtc();
                return DateTime.now().toUtc(); // Should not happen
              })
              // Ensure past dates don't attempt to be fetched
              .where((e) =>
                  e.isAfter(DateTime.now().subtract(const Duration(days: 1))))
              .toList() ??
          [];

      final targetDates = _filterExpirationDates(expirationDates, expiration);

      var existingOptions = (cachedResult['options'] as List?) ?? [];

      // Remove expired options
      final now = DateTime.now();
      existingOptions = existingOptions.where((opt) {
        final exp = opt['expirationDate'];
        if (exp is DateTime) {
          return exp.isAfter(now.subtract(const Duration(days: 1)));
        } else if (exp is Timestamp) {
          final expDate = exp.toDate();
          return expDate.isAfter(now.subtract(const Duration(days: 1)));
        } else if (exp is int) {
          // TODO: Should not occur, to remove
          final expDate =
              DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true);
          return expDate.isAfter(now.subtract(const Duration(days: 1)));
        }
        return false;
      }).toList();
      cachedResult['options'] = existingOptions;

      final quote = cachedResult['quote'];
      final double spotPrice = quote != null
          ? (quote['regularMarketPrice']?.toDouble() ?? 0.0)
          : 0.0;
      final double? marketCap =
          quote != null ? quote['marketCap']?.toDouble() : null;
      final int? earningsTimestamp =
          quote != null ? quote['earningsTimestamp'] : null;

      final List<OptionFlowItem> allResultItems = [];

      // Process existing cached options
      if (existingOptions.isNotEmpty) {
        final cachedItems = _convertOptionsToItems(existingOptions, symbol,
            spotPrice, marketCap, earningsTimestamp, expiration);
        allResultItems.addAll(cachedItems);
        onChunkLoaded?.call(cachedItems);
      }

      // Find missing dates
      final missingDates = targetDates
          .where((date) => !_isDateInOptions(date, existingOptions))
          .toList();

      if (missingDates.isNotEmpty) {
        // Fetch missing dates (limit to 4)
        final datesToFetch = missingDates.take(4).toList();

        if (datesToFetch.isNotEmpty) {
          // Process sequentially to stream results
          for (var i = 0; i < datesToFetch.length; i++) {
            final date = datesToFetch[i];

            // Delay start (staggered)
            if (i > 0) {
              await Future.delayed(const Duration(milliseconds: 1500));
            }

            try {
              final result = await yahooService.getOptionChain(symbol,
                  date: date.millisecondsSinceEpoch ~/ 1000);

              final newOptionsRaw = (result['options'] as List? ?? []);
              if (newOptionsRaw.isNotEmpty) {
                // Process new chunk
                final newItems = _convertOptionsToItems(newOptionsRaw, symbol,
                    spotPrice, marketCap, earningsTimestamp, expiration);

                allResultItems.addAll(newItems);
                onChunkLoaded?.call(newItems);

                // Add to cache list
                existingOptions.addAll(newOptionsRaw);
              }
            } catch (e) {
              debugPrint('Error fetching missing date $date: $e');
            }
          }

          // Update cache with all merged options
          cachedResult['options'] = existingOptions;
          cachedResult['lastUpdated'] = DateTime.now().millisecondsSinceEpoch;

          // Persist updated cache (fire and forget)
          _saveYahooOptionsResult(docRef, cachedResult).catchError((e) {
            debugPrint('Error persisting yahoo options result: $e');
          });
        }
      }

      // Final sort of all items
      allResultItems.sort((a, b) => b.premium.compareTo(a.premium));
      return allResultItems;
    } catch (e) {
      debugPrint('Error fetching client side flow: $e');
      return [];
    }
  }

  List<OptionFlowItem> _convertOptionsToItems(
      List<dynamic> options,
      String symbol,
      double spotPrice,
      double? marketCap,
      int? earningsTimestamp,
      String? filterExpiration) {
    List<OptionFlowItem> items = [];

    for (var optionDate in options) {
      final expirationDate = optionDate['expirationDate'] is DateTime
          ? (optionDate['expirationDate'] as DateTime).toUtc()
          : optionDate['expirationDate'] is Timestamp
              ? (optionDate['expirationDate'] as Timestamp).toDate().toUtc()
              : DateTime.fromMillisecondsSinceEpoch(
                  optionDate['expirationDate'] * 1000,
                  isUtc: true);

      // Process Calls
      if (optionDate['calls'] != null) {
        for (var call in optionDate['calls']) {
          _processOptionContract(
              call, 'Call', symbol, expirationDate, spotPrice, items,
              marketCap: marketCap, earningsTimestamp: earningsTimestamp);
        }
      }

      // Process Puts
      if (optionDate['puts'] != null) {
        for (var put in optionDate['puts']) {
          _processOptionContract(
              put, 'Put', symbol, expirationDate, spotPrice, items,
              marketCap: marketCap, earningsTimestamp: earningsTimestamp);
        }
      }
    }

    // Apply expiration filter to items
    if (filterExpiration != null) {
      final now = DateTime.now();
      items = items.where((item) {
        final days = _getDaysDifference(now, item.expirationDate);
        if (filterExpiration == '0-7') return days >= -1 && days <= 7;
        if (filterExpiration == '8-30') return days > 7 && days <= 30;
        if (filterExpiration == '30+') return days > 30;
        return true;
      }).toList();
    }

    // Sort by premium descending
    items.sort((a, b) => b.premium.compareTo(a.premium));
    return items;
  }

  Future<void> _saveYahooOptionsResult(
      DocumentReference docRef, Map<String, dynamic> data) async {
    final options = data['options'] as List?;
    final metadata = Map<String, dynamic>.from(data);
    metadata.remove('options');

    await docRef.set(metadata);

    if (options != null && options.isNotEmpty) {
      final batch = FirebaseFirestore.instance.batch();
      final expirationsRef = docRef.collection('expirations');

      for (var opt in options) {
        if (opt is Map<String, dynamic>) {
          dynamic expDate = opt['expirationDate'];
          String? dateId;

          if (expDate is int) {
            dateId = expDate.toString();
          } else if (expDate is Timestamp) {
            dateId = (expDate.seconds).toString();
          } else if (expDate is DateTime) {
            dateId = (expDate.millisecondsSinceEpoch ~/ 1000).toString();
          }

          if (dateId != null) {
            batch.set(expirationsRef.doc(dateId), opt);
          }
        }
      }
      await batch.commit();
    }
  }

  static dynamic _extractValue(dynamic val) {
    if (val is Map) {
      return val['raw'];
    }
    return val;
  }

  static ({Sentiment sentiment, String details, FlowType flowType})
      _analyzeTradeExecution(bool isCall, double lastPrice, double bid,
          double ask, int volume, int openInterest, double premium) {
    Sentiment sentiment = isCall ? Sentiment.bullish : Sentiment.bearish;
    String details = isCall ? 'Ask Side' : 'Bid Side';

    if (bid > 0 && ask > 0) {
      if (lastPrice >= ask) {
        details = 'Above Ask';
        sentiment = isCall ? Sentiment.bullish : Sentiment.bearish;
      } else if (lastPrice <= bid) {
        details = 'Below Bid';
        sentiment = isCall ? Sentiment.bearish : Sentiment.bullish;
      } else {
        final mid = (bid + ask) / 2;
        details = 'Mid Market';
        if (lastPrice > mid) {
          sentiment = isCall ? Sentiment.bullish : Sentiment.bearish;
        } else {
          sentiment = isCall ? Sentiment.bearish : Sentiment.bullish;
        }
      }
    } else {
      details = 'Mid Market';
    }

    FlowType flowType = FlowType.block;
    if (openInterest > 0 && volume > openInterest) {
      flowType = FlowType.sweep;
    } else if (premium > 100000) {
      flowType = FlowType.block;
    }

    if (bid > 0 && ask > 0 && volume > 5000) {
      if (lastPrice == bid || lastPrice == ask) {
        // flowType = FlowType.cross; // Assuming FlowType has cross, if not use block
        details = 'Cross Trade';
        sentiment = Sentiment.neutral;
      }
    }

    return (sentiment: sentiment, details: details, flowType: flowType);
  }

  static ({List<String> flags, List<String> reasons, bool isUnusual})
      _detectFlags({
    required double premium,
    required FlowType flowType,
    required bool isOTM,
    required String details,
    required int openInterest,
    required int volume,
    required int daysToExpiration,
    required bool isCall,
    required double? changePercent,
    required int? earningsTimestamp,
    required DateTime expirationDate,
    required DateTime now,
    required double iv,
    required double spotPrice,
    required double strike,
    required double bid,
    required double ask,
    required double? marketCap,
    required double lastPrice,
    double? delta,
    double? gamma,
  }) {
    final flags = <String>[];
    final reasons = <String>[];
    bool isUnusual = false;

    // Super Whale
    if (premium > 5000000) {
      if (delta != null && delta.abs() > 0.4) {
        flags.add('Delta Whale');
        reasons.add(
            'Massive premium with high delta exposure (${delta.toStringAsFixed(2)})');
      } else {
        flags.add('Super Whale');
        reasons.add('Massive premium > \$5M');
      }
      isUnusual = true;
    }

    // Whale
    final isSmallCap = marketCap != null && marketCap < 2000000000;
    final whaleThreshold = isSmallCap ? 200000 : 1000000;
    if (premium > whaleThreshold && premium <= 5000000) {
      flags.add('WHALE');
      reasons.add('Large premium > \$${whaleThreshold ~/ 1000}k');
      isUnusual = true;
    }

    // Institutional
    if (premium > 2000000 && flowType == FlowType.block) {
      flags.add('Institutional');
      reasons.add('Large block trade > \$2M premium');
      isUnusual = true;
    }

    // Golden Sweep
    if (flowType == FlowType.sweep &&
        premium > 1000000 &&
        isOTM &&
        details == 'Above Ask' &&
        volume > openInterest) {
      flags.add('Golden Sweep');
      reasons.add(
          'High-conviction sweep: Premium > \$1M, OTM, Above Ask, Vol > OI');
      isUnusual = true;
    }

    // Steamroller
    if (((isCall && spotPrice > strike * 1.1) ||
            (!isCall && spotPrice < strike * 0.9)) &&
        volume > 500 &&
        volume > openInterest) {
      flags.add('Steamroller');
      reasons.add('Deep ITM position with heavy volume exceeding OI');
      isUnusual = true;
    }

    // New Position
    if (openInterest > 0 && volume > openInterest) {
      flags.add('New Position');
      reasons.add('Volume exceeds Open Interest');
      isUnusual = true;
    }

    // Gamma Squeeze - enhanced with gamma if avail
    bool isPotentialGammaSqueeze = daysToExpiration <= 2 &&
        isCall &&
        isOTM &&
        volume > openInterest &&
        (changePercent ?? 0) > 1.0;

    if (isPotentialGammaSqueeze) {
      if (gamma != null) {
        if (gamma > 0.1) {
          flags.add('High Gamma Squeeze');
          reasons.add('Short-dated OTM calls with extreme Gamma sensitivity');
          isUnusual = true;
        } else if (gamma > 0.05) {
          flags.add('Gamma Squeeze');
          reasons.add(
              'Short-dated OTM calls with high volume and Gamma sensitivity');
          isUnusual = true;
        } else {
          // Standard gamma squeeze logic
          flags.add('Gamma Squeeze');
          reasons
              .add('Short-dated OTM calls with high volume and rising price');
          isUnusual = true;
        }
      } else {
        flags.add('Gamma Squeeze');
        reasons.add('Short-dated OTM calls with high volume and rising price');
        isUnusual = true;
      }
    } else if (gamma != null && gamma > 0.1 && volume > 1000 && isOTM) {
      // Gamma exposure detection even if not full squeeze conditions
      flags.add('Gamma Exposure');
      reasons.add('High Gamma sensitivity position');
      isUnusual = true;
    }

    // Panic Hedge
    if (!isCall &&
        (changePercent ?? 0) < -2.0 &&
        isOTM &&
        details == 'Above Ask') {
      flags.add('Panic Hedge');
      reasons.add('Aggressive OTM puts bought while stock is down');
      isUnusual = true;
    }

    // Floor Protection
    if (!isCall && spotPrice > strike * 1.2 && volume > 1000) {
      flags.add('Floor Protection');
      reasons.add('High volume deep OTM puts');
    }

    // Earnings Play
    if (earningsTimestamp != null) {
      final earningsDate =
          DateTime.fromMillisecondsSinceEpoch(earningsTimestamp * 1000);
      final daysToEarnings = earningsDate.difference(now).inDays;
      if (daysToEarnings >= 0 &&
          daysToEarnings <= 14 &&
          expirationDate.isAfter(earningsDate)) {
        flags.add('Earnings Play');
        reasons.add('Options expire shortly after earnings');
        isUnusual = true;
      }

      if (daysToEarnings >= 0 && daysToEarnings <= 2 && iv > 1.0) {
        flags.add('IV Crush Risk');
        reasons.add('High IV just before earnings');
      }
    }

    // Contrarian / Divergence
    if (changePercent != null) {
      if (isCall && changePercent < -1.0) {
        flags.add('Bullish Divergence');
        reasons.add('Calls bought despite stock dropping');
        isUnusual = true;
      } else if (!isCall && changePercent > 1.0) {
        flags.add('Bearish Divergence');
        reasons.add('Puts bought despite stock rising');
        isUnusual = true;
      } else if (isCall && changePercent < -2.0) {
        flags.add('Contrarian');
        reasons.add('Calls bought opposing strong downtrend');
        isUnusual = true;
      } else if (!isCall && changePercent > 2.0) {
        flags.add('Contrarian');
        reasons.add('Puts bought opposing strong uptrend');
        isUnusual = true;
      }
    }

    // Unusual Activity
    if (openInterest > 0) {
      final volToOiRatio = volume / openInterest;
      if (volToOiRatio > 10) {
        isUnusual = true;
        flags.add('Mega Vol');
        reasons.add('Volume is ${volToOiRatio.toStringAsFixed(1)}x OI');
      } else if (volToOiRatio > 5) {
        isUnusual = true;
        flags.add('Vol Explosion');
        reasons.add('Volume is ${volToOiRatio.toStringAsFixed(1)}x OI');
      } else if (volToOiRatio > 1.5) {
        isUnusual = true;
        flags.add('High Vol/OI');
        reasons.add('Volume is ${volToOiRatio.toStringAsFixed(1)}x OI');
      }
    }

    if (iv > 2.5) {
      isUnusual = true;
      flags.add('Extreme IV');
      reasons.add('Implied Volatility at ${iv.toStringAsFixed(2)}');
    } else if (iv > 1.0) {
      isUnusual = true;
      flags.add('High IV');
      reasons.add('Implied Volatility at ${iv.toStringAsFixed(2)}');
    } else if (iv < 0.2 && daysToExpiration > 30) {
      flags.add('Low IV');
      reasons.add('Low IV for long-dated option');
    }

    // Spread
    if (bid > 0 && ask > 0) {
      final spread = (ask - bid) / ask;
      if (spread < 0.01 && volume > 500) {
        flags.add('Tight Spread');
        reasons.add(
            'Liquid market with ${(spread * 100).toStringAsFixed(2)}% spread');
      } else if (spread > 0.1) {
        flags.add('Wide Spread');
        reasons.add(
            'Illiquid market with ${(spread * 100).toStringAsFixed(2)}% spread');
      }
    }

    // ATM
    final percentDiff = (strike - spotPrice).abs() / spotPrice;
    if (percentDiff < 0.01 && volume > 500) {
      flags.add('ATM Flow');
      reasons.add('Strike near Spot with significant volume');
    }

    // Deep ITM
    if (isCall && spotPrice > strike * 1.1) {
      flags.add('Deep ITM');
      reasons.add('Call Strike significantly below Spot');
    } else if (!isCall && spotPrice < strike * 0.9) {
      flags.add('Deep ITM');
      reasons.add('Put Strike significantly above Spot');
    }

    // Deep OTM
    if (isCall && spotPrice < strike * 0.8) {
      flags.add('Deep OTM');
      reasons.add('Call Strike significantly above Spot');
    } else if (!isCall && spotPrice > strike * 1.2) {
      flags.add('Deep OTM');
      reasons.add('Put Strike significantly below Spot');
    }

    return (flags: flags, reasons: reasons, isUnusual: isUnusual);
  }

  static int _calculateConvictionScore({
    required double premium,
    required FlowType flowType,
    required bool isOTM,
    required int daysToExpiration,
    required int volume,
    required int openInterest,
    required List<String> flags,
  }) {
    double score = 0;

    // Premium
    if (premium > 5000000) {
      score += 40;
    } else if (premium > 1000000) {
      score += 30;
    } else if (premium > 500000) {
      score += 20;
    } else if (premium > 100000) {
      score += 10;
    }

    // Flow Type
    if (flowType == FlowType.sweep) {
      score += 20;
    } else if (flowType == FlowType.block) {
      score += 10;
    }

    // Urgency
    if (isOTM) score += 10;
    if (daysToExpiration <= 1) {
      score += 10;
    } else if (daysToExpiration < 14) {
      score += 5;
    }

    if (flags.contains('Aggressive')) score += 5;
    if (flags.contains('Tight Spread')) score += 5;
    if (flags.contains('ATM Flow')) score += 5;
    if (flags.contains('Gamma Squeeze')) score += 5;
    if (flags.contains('Steamroller')) score += 5;
    if (flags.contains('Earnings Play')) score += 5;

    // Unusual
    if (openInterest > 0) {
      if (volume > openInterest * 10) {
        score += 25;
      } else if (volume > openInterest * 5) {
        score += 20;
      } else if (volume > openInterest * 2) {
        score += 10;
      } else if (volume > openInterest) {
        score += 5;
      }
    }

    // Bonus
    if (flags.contains('Golden Sweep')) score *= 1.2;
    if (flags.contains('WHALE')) score *= 1.1;
    if (flags.contains('Bullish Divergence') ||
        flags.contains('Bearish Divergence')) {
      score *= 1.1;
    }
    if (flags.contains('Lotto')) score *= 1.05;

    return min(score.round(), 100);
  }

  void _processOptionContract(dynamic contract, String type, String symbol,
      DateTime expirationDate, double spotPrice, List<OptionFlowItem> items,
      {double? marketCap, int? earningsTimestamp}) {
    final item = processOptionContract(
        contract, type, symbol, expirationDate, spotPrice,
        marketCap: marketCap, earningsTimestamp: earningsTimestamp);
    if (item != null) items.add(item);
  }

  static OptionFlowItem? processOptionContract(dynamic contract, String type,
      String symbol, DateTime expirationDate, double spotPrice,
      {double? marketCap,
      String? sector,
      int? earningsTimestamp,
      bool skipFilters = false,
      double? delta,
      double? gamma}) {
    final int volume = _extractValue(contract['volume'])?.toInt() ?? 0;
    final int openInterest =
        _extractValue(contract['openInterest'])?.toInt() ?? 0;
    final double strike = _extractValue(contract['strike'])?.toDouble() ?? 0.0;
    final double lastPrice =
        _extractValue(contract['lastPrice'])?.toDouble() ?? 0.0;
    final double bid = _extractValue(contract['bid'])?.toDouble() ?? 0.0;
    final double ask = _extractValue(contract['ask'])?.toDouble() ?? 0.0;
    final double impliedVolatility =
        _extractValue(contract['impliedVolatility'])?.toDouble() ?? 0.0;
    final double? changePercent =
        _extractValue(contract['percentChange'])?.toDouble();

    dynamic lastTradeDateVal = _extractValue(contract['lastTradeDate']);
    DateTime? time;
    if (lastTradeDateVal is Timestamp) {
      time = lastTradeDateVal.toDate();
    } else if (lastTradeDateVal is DateTime) {
      time = lastTradeDateVal;
    } else if (lastTradeDateVal is int) {
      time = DateTime.fromMillisecondsSinceEpoch(lastTradeDateVal * 1000);
    } else {
      time = null;
    }

    // Filter for significant activity
    if (!skipFilters) {
      if (volume < 50) return null; // Basic filter

      double premium = volume * lastPrice * 100;
      if (premium < 5000) return null; // Minimum premium filter
    }

    double premium = volume * lastPrice * 100;

    final isCall = type == 'Call';
    final now = DateTime.now();
    final daysToExpiration = expirationDate.difference(now).inDays;
    final isOTM = isCall ? strike > spotPrice : strike < spotPrice;

    final analysis = _analyzeTradeExecution(
        isCall, lastPrice, bid, ask, volume, openInterest, premium);

    final flagResult = _detectFlags(
        premium: premium,
        flowType: analysis.flowType,
        isOTM: isOTM,
        details: analysis.details,
        openInterest: openInterest,
        volume: volume,
        daysToExpiration: daysToExpiration,
        isCall: isCall,
        changePercent: changePercent,
        earningsTimestamp: earningsTimestamp,
        expirationDate: expirationDate,
        now: now,
        iv: impliedVolatility,
        spotPrice: spotPrice,
        strike: strike,
        bid: bid,
        ask: ask,
        marketCap: marketCap,
        lastPrice: lastPrice,
        delta: delta,
        gamma: gamma);

    final score = _calculateConvictionScore(
      premium: premium,
      flowType: analysis.flowType,
      isOTM: isOTM,
      daysToExpiration: daysToExpiration,
      volume: volume,
      openInterest: openInterest,
      flags: flagResult.flags,
    );

    return OptionFlowItem(
      symbol: symbol,
      lastTradeDate: time,
      strike: strike,
      expirationDate: expirationDate,
      type: type,
      spotPrice: spotPrice,
      premium: premium,
      volume: volume,
      openInterest: openInterest,
      impliedVolatility: impliedVolatility,
      flowType: analysis.flowType,
      sentiment: analysis.sentiment,
      details: analysis.details,
      flags: flagResult.flags,
      reasons: flagResult.reasons,
      isUnusual: flagResult.isUnusual,
      score: score,
      bid: bid,
      ask: ask,
      changePercent: changePercent,
      lastPrice: lastPrice,
      marketCap: marketCap,
      sector: sector,
    );
  }

  Future<void> refresh() async {
    _isLoading = true;
    _allItems.clear();
    notifyListeners();

    try {
      // final Map<String, dynamic> params = {};
      // if (_filterSymbol != null && _filterSymbol!.isNotEmpty) {
      //   params['symbol'] = _filterSymbol;
      // } else if (_filterSymbols != null && _filterSymbols!.isNotEmpty) {
      //   params['symbols'] = _filterSymbols;
      // } else {
      //   _isLoading = false;
      //   notifyListeners();
      //   return; // No symbol filter, do not fetch
      // }
      // if (_filterExpiration != null) {
      //   params['expiration'] = _filterExpiration;
      // }

      // try {
      //   final result = await FirebaseFunctions.instance
      //       .httpsCallable('getOptionsFlow')
      //       .call(params);

      //   final data = Map<String, dynamic>.from(result.data);
      //   final itemsData = data['items'] as List<dynamic>;

      //   _allItems = itemsData.map((item) {
      //     return OptionFlowItem(
      //       symbol: item['symbol'],
      //       lastTradeDate: DateTime.parse(item['time']),
      //       strike: (item['strike'] as num).toDouble(),
      //       expirationDate: DateTime.parse(item['expirationDate']),
      //       type: item['type'],
      //       spotPrice: (item['spotPrice'] as num).toDouble(),
      //       premium: (item['premium'] as num).toDouble(),
      //       volume: item['volume'] as int,
      //       openInterest: item['openInterest'] as int,
      //       impliedVolatility: (item['impliedVolatility'] as num).toDouble(),
      //       flowType: FlowType.values.firstWhere(
      //         (e) => e.name == item['flowType'],
      //         orElse: () => FlowType.block,
      //       ),
      //       sentiment: Sentiment.values.firstWhere(
      //         (e) => e.name == item['sentiment'],
      //         orElse: () => Sentiment.neutral,
      //       ),
      //       details: item['details'],
      //       flags: (item['flags'] as List<dynamic>?)?.cast<String>() ?? [],
      //       reasons: (item['reasons'] as List<dynamic>?)?.cast<String>() ?? [],
      //       isUnusual: item['isUnusual'] ?? false,
      //       sector: item['sector'],
      //       marketCap: item['marketCap'] != null
      //           ? (item['marketCap'] as num).toDouble()
      //           : null,
      //       score: item['score'] as int? ?? 0,
      //       bid: item['bid'] != null ? (item['bid'] as num).toDouble() : null,
      //       ask: item['ask'] != null ? (item['ask'] as num).toDouble() : null,
      //       changePercent: item['changePercent'] != null
      //           ? (item['changePercent'] as num).toDouble()
      //           : null,
      //       lastPrice: item['lastPrice'] != null
      //           ? (item['lastPrice'] as num).toDouble()
      //           : null,
      //     );
      //   }).toList();
      // } catch (e) {
      //   debugPrint('Error fetching cloud options flow: $e');
      //   _allItems = [];
      // }

      // Fetch from Yahoo if a single symbol is selected
      if (_filterSymbol != null && _filterSymbol!.isNotEmpty
          // && _allItems.isEmpty
          ) {
        await fetchYahooFlowItems(_filterSymbol!, _filterExpiration,
            onChunkLoaded: (items) {
          _allItems.addAll(items);
          _applyFilters();
          notifyListeners();
        });
      }

      // Fetch from Yahoo if multiple symbols are selected
      if (_filterSymbols != null && _filterSymbols!.isNotEmpty
          //  && _allItems.isEmpty
          ) {
        for (var symbol in _filterSymbols!) {
          await fetchYahooFlowItems(symbol, _filterExpiration,
              onChunkLoaded: (items) {
            _allItems.addAll(items);
            _applyFilters();
            notifyListeners();
          });
        }
        // final futures = _filterSymbols!
        //     .map((symbol) => fetchYahooFlowItems(symbol, _filterExpiration));
        // final results = await Future.wait(futures);
        // for (var items in results) {
        //   _allItems.addAll(items);
        // }
      }

      if (_allItems.isEmpty) {
        _allItems.addAll(_generateMockFlowItems());
      }
      _applyFilters();
    } catch (e) {
      debugPrint('Error refreshing options flow: $e');
      if (_allItems.isEmpty) {
        _allItems.addAll(_generateMockFlowItems());
      }
      _applyFilters();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  List<OptionFlowItem> _generateMockFlowItems() {
    final now = DateTime.now();
    final nextFriday = now.add(Duration(
        days: (DateTime.friday - now.weekday + 7) % 7 == 0
            ? 7
            : (DateTime.friday - now.weekday + 7) % 7));
    final twoWeeks = nextFriday.add(const Duration(days: 7));
    final monthOut = nextFriday.add(const Duration(days: 28));

    return [
      OptionFlowItem(
        symbol: 'SPY',
        lastTradeDate: now.subtract(const Duration(minutes: 3)),
        strike: 595.0,
        expirationDate: nextFriday,
        type: 'call',
        spotPrice: 591.20,
        premium: 2450000.0,
        volume: 4850,
        openInterest: 620,
        impliedVolatility: 0.165,
        flowType: FlowType.sweep,
        sentiment: Sentiment.bullish,
        details: 'Aggressive Out-of-The-Money Call Sweep',
        flags: ['SWEEP', 'BULLISH', 'WHALE', 'Aggressive', 'New Position'],
        reasons: [
          'Volume > 7.8x Open Interest',
          'Premium > \$2M',
          'Executed at Ask'
        ],
        isUnusual: true,
        score: 95,
        bid: 4.90,
        ask: 5.05,
        changePercent: 32.4,
        lastPrice: 5.05,
        marketCap: 560000000000,
        sector: 'ETF',
      ),
      OptionFlowItem(
        symbol: 'NVDA',
        lastTradeDate: now.subtract(const Duration(minutes: 8)),
        strike: 145.0,
        expirationDate: twoWeeks,
        type: 'call',
        spotPrice: 141.50,
        premium: 3820000.0,
        volume: 6200,
        openInterest: 1100,
        impliedVolatility: 0.44,
        flowType: FlowType.block,
        sentiment: Sentiment.bullish,
        details: 'Institutional Block Call Buy',
        flags: ['BLOCK', 'BULLISH', 'WHALE', 'Super Whale', 'High Vol/OI'],
        reasons: ['Premium > \$3.5M', 'Volume > 5.5x Open Interest'],
        isUnusual: true,
        score: 98,
        bid: 6.10,
        ask: 6.20,
        changePercent: 18.2,
        lastPrice: 6.15,
        marketCap: 3450000000000,
        sector: 'Technology',
      ),
      OptionFlowItem(
        symbol: 'QQQ',
        lastTradeDate: now.subtract(const Duration(minutes: 15)),
        strike: 505.0,
        expirationDate: nextFriday,
        type: 'put',
        spotPrice: 512.40,
        premium: 1650000.0,
        volume: 3100,
        openInterest: 850,
        impliedVolatility: 0.21,
        flowType: FlowType.sweep,
        sentiment: Sentiment.bearish,
        details: 'OTM Put Sweep Hedge',
        flags: ['SWEEP', 'BEARISH', 'WHALE', 'Aggressive'],
        reasons: ['Aggressive Bid Sweep', 'Premium > \$1.5M'],
        isUnusual: true,
        score: 88,
        bid: 5.25,
        ask: 5.35,
        changePercent: -12.5,
        lastPrice: 5.30,
        marketCap: 280000000000,
        sector: 'ETF',
      ),
      OptionFlowItem(
        symbol: 'AAPL',
        lastTradeDate: now.subtract(const Duration(minutes: 24)),
        strike: 235.0,
        expirationDate: monthOut,
        type: 'call',
        spotPrice: 228.60,
        premium: 1200000.0,
        volume: 2400,
        openInterest: 900,
        impliedVolatility: 0.26,
        flowType: FlowType.sweep,
        sentiment: Sentiment.bullish,
        details: 'Golden Sweep 30D Call',
        flags: ['SWEEP', 'BULLISH', 'WHALE', 'Golden Sweep'],
        reasons: ['Executed at Ask', 'Unusual Vol/OI ratio'],
        isUnusual: true,
        score: 91,
        bid: 4.95,
        ask: 5.05,
        changePercent: 14.8,
        lastPrice: 5.00,
        marketCap: 3500000000000,
        sector: 'Technology',
      ),
      OptionFlowItem(
        symbol: 'TSLA',
        lastTradeDate: now.subtract(const Duration(minutes: 32)),
        strike: 260.0,
        expirationDate: nextFriday,
        type: 'call',
        spotPrice: 254.10,
        premium: 2100000.0,
        volume: 5300,
        openInterest: 1400,
        impliedVolatility: 0.58,
        flowType: FlowType.sweep,
        sentiment: Sentiment.bullish,
        details: 'Short-dated Gamma Squeeze Sweep',
        flags: ['SWEEP', 'BULLISH', 'WHALE', 'Gamma Squeeze'],
        reasons: ['Short-dated aggressive OTM calls', 'Volume > 3.7x OI'],
        isUnusual: true,
        score: 94,
        bid: 3.90,
        ask: 4.00,
        changePercent: 42.1,
        lastPrice: 3.95,
        marketCap: 810000000000,
        sector: 'Consumer Cyclical',
      ),
      OptionFlowItem(
        symbol: 'SPY',
        lastTradeDate: now.subtract(const Duration(minutes: 45)),
        strike: 585.0,
        expirationDate: nextFriday,
        type: 'put',
        spotPrice: 591.20,
        premium: 980000.0,
        volume: 1950,
        openInterest: 800,
        impliedVolatility: 0.17,
        flowType: FlowType.block,
        sentiment: Sentiment.bearish,
        details: 'Institutional Put Hedge Block',
        flags: ['BLOCK', 'BEARISH', 'Institutional'],
        reasons: ['Large institutional block trade'],
        isUnusual: false,
        score: 76,
        bid: 4.95,
        ask: 5.10,
        changePercent: -5.4,
        lastPrice: 5.02,
        marketCap: 560000000000,
        sector: 'ETF',
      ),
    ];
  }

  void _applyFilters() {
    _items = List.from(_allItems);

    // Filter out expired options (keep 0DTE)
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _items = _items.where((i) {
      final exp = DateTime(
          i.expirationDate.year, i.expirationDate.month, i.expirationDate.day);
      return !exp.isBefore(today);
    }).toList();

    if (_filterSymbol != null && _filterSymbol!.isNotEmpty) {
      _items = _items
          .where((i) =>
              i.symbol.toUpperCase().contains(_filterSymbol!.toUpperCase()))
          .toList();
    } else if (_filterSymbols != null && _filterSymbols!.isNotEmpty) {
      _items = _items
          .where((i) => _filterSymbols!.contains(i.symbol.toUpperCase()))
          .toList();
    }
    if (_filterHighConviction) {
      _items = _items.where((i) => i.score >= 70).toList();
    }
    if (_filterSentiment != null) {
      _items = _items.where((i) => i.sentiment == _filterSentiment).toList();
    }
    if (_filterUnusual) {
      _items = _items.where((i) => i.isUnusual).toList();
    }
    if (_filterMoneyness != null) {
      _items = _items.where((i) {
        final isCall = i.type == 'Call';
        final isITM = isCall ? i.spotPrice > i.strike : i.spotPrice < i.strike;
        if (_filterMoneyness == 'ITM') return isITM;
        if (_filterMoneyness == 'OTM') return !isITM;
        return true;
      }).toList();
    }
    if (_filterFlowType != null) {
      _items = _items.where((i) => i.flowType == _filterFlowType).toList();
    }
    if (_filterExpiration != null) {
      final now = DateTime.now();
      _items = _items.where((i) {
        final diff = i.expirationDate.difference(now);
        final days = (diff.inHours / 24).ceil();
        if (_filterExpiration == '0-7') return days <= 7;
        if (_filterExpiration == '8-30') return days > 7 && days <= 30;
        if (_filterExpiration == '30+') return days > 30;

        // Exact date match
        try {
          // Assume format yyyy-MM-dd
          final parts = _filterExpiration!.split('-');
          if (parts.length == 3) {
            final filterDate = DateTime(
                int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
            return i.expirationDate.year == filterDate.year &&
                i.expirationDate.month == filterDate.month &&
                i.expirationDate.day == filterDate.day;
          }
        } catch (e) {
          // Ignore parse errors
        }
        return true;
      }).toList();
    }
    if (_filterSector != null) {
      _items = _items.where((i) => i.sector == _filterSector).toList();
    }
    if (_filterMinCap != null) {
      _items = _items.where((i) {
        if (i.marketCap == null) return false;
        // marketCap is in raw value, filter is in billions
        return i.marketCap! >= _filterMinCap! * 1000000000;
      }).toList();
    }
    if (_filterMinPremium != null) {
      _items = _items.where((i) => i.premium >= _filterMinPremium!).toList();
    }
    if (_filterFlags != null && _filterFlags!.isNotEmpty) {
      _items = _items.where((i) {
        // Check if item has ANY of the selected flags (OR logic)
        // Or ALL? Usually filters are AND logic across categories, but OR within category.
        // Let's assume OR logic for flags (e.g. show me WHALES or GOLDEN SWEEPS)
        return _filterFlags!
            .any((flag) => i.flags.any((f) => f.contains(flag)));
      }).toList();
    }

    // Sort
    switch (_sortOption) {
      case FlowSortOption.time:
        _items.sort((a, b) =>
            (b.lastTradeDate ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                    a.lastTradeDate ?? DateTime.fromMillisecondsSinceEpoch(0)));
        break;
      case FlowSortOption.premium:
        _items.sort((a, b) => b.premium.compareTo(a.premium));
        break;
      case FlowSortOption.strike:
        _items.sort((a, b) => b.strike.compareTo(a.strike));
        break;
      case FlowSortOption.expiration:
        _items.sort((a, b) => a.expirationDate.compareTo(b.expirationDate));
        break;
      case FlowSortOption.volOi:
        _items.sort((a, b) {
          final ratioA = a.openInterest > 0 ? a.volume / a.openInterest : 0.0;
          final ratioB = b.openInterest > 0 ? b.volume / b.openInterest : 0.0;
          return ratioB.compareTo(ratioA);
        });
        break;
      case FlowSortOption.score:
        _items.sort((a, b) => b.score.compareTo(a.score));
        break;
    }
  }

  // List<OptionFlowItem> _generateMockData() {
  //   final random = Random();
  //   final symbols = [
  //     'AAPL',
  //     'TSLA',
  //     'NVDA',
  //     'AMD',
  //     'MSFT',
  //     'AMZN',
  //     'GOOGL',
  //     'META',
  //     'SPY',
  //     'QQQ'
  //   ];
  //   final details = [
  //     'Ask Side',
  //     'Bid Side',
  //     'Mid Market',
  //     'Above Ask',
  //     'Below Bid',
  //     'Ask Side - Weekly OTM',
  //     'Bid Side - LEAPS'
  //   ];
  //   final sectors = [
  //     'Technology',
  //     'Finance',
  //     'Healthcare',
  //     'Consumer Cyclical',
  //     'Energy'
  //   ];

  //   return List.generate(20, (index) {
  //     final symbol = symbols[random.nextInt(symbols.length)];
  //     final isCall = random.nextBool();
  //     final spotPrice = 100.0 + random.nextInt(900);
  //     final strike = spotPrice + (random.nextInt(50) - 25);
  //     final sentiment =
  //         isCall ? Sentiment.bullish : Sentiment.bearish; // Simplified logic

  //     final flowType = FlowType.values[random.nextInt(FlowType.values.length)];
  //     final isDarkPool = flowType == FlowType.darkPool;

  //     return OptionFlowItem(
  //       symbol: symbol,
  //       time: DateTime.now().subtract(Duration(minutes: random.nextInt(60))),
  //       strike: strike,
  //       expirationDate:
  //           DateTime.now().add(Duration(days: random.nextInt(30) + 1)),
  //       type: isCall ? 'Call' : 'Put',
  //       spotPrice: spotPrice,
  //       premium: random.nextInt(1000000).toDouble(),
  //       volume: random.nextInt(5000),
  //       openInterest: random.nextInt(10000),
  //       impliedVolatility: random.nextDouble(),
  //       flowType: flowType,
  //       sentiment: isDarkPool ? Sentiment.neutral : sentiment,
  //       details: isDarkPool
  //           ? 'Dark Pool Print'
  //           : details[random.nextInt(details.length)],
  //       isUnusual: random.nextBool(),
  //       sector: sectors[random.nextInt(sectors.length)],
  //       marketCap: (random.nextInt(2000) + 10) * 1000000000.0, // 10B to 2T
  //     );
  //   });
  // }
}
