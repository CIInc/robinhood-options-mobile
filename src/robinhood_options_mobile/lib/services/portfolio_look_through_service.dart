import 'dart:convert';

import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/portfolio_look_through_models.dart';

/// Pure Dart, on-device cross-account ETF look-through and concentration X-Ray.
///
/// Aggregates:
/// - Direct equity positions (signed market value)
/// - Cached ETF constituent weight decomposition (with explicit residual bucket
///   and unmapped ETF fallback)
/// - Delta-adjusted option exposure (`delta * signedQty * multiplier * spot`)
///
/// Zero network or Firestore writes occur here; all multi-account aggregation
/// runs locally over hydrated stores.
class PortfolioLookThroughService {
  const PortfolioLookThroughService._();

  static const String residualLabel = 'Other / Unmapped';
  static const String unknownSector = 'Other';
  static const String disclaimer =
      'Descriptive look-through estimate based on cached top-constituent ETF '
      'snapshots. Not real-time fund holdings or investment advice.';

  /// Default cached release timestamp for the bundled snapshot manifest.
  static final DateTime _manifestAsOf = DateTime.utc(2026, 11, 15);
  static const String _manifestSource = 'Bundled v2026.11';

  /// Cached sector mapping shared across major US constituents.
  static const Map<String, String> _knownConstituentSectors = {
    'AAPL': 'Technology',
    'MSFT': 'Technology',
    'NVDA': 'Technology',
    'AVGO': 'Technology',
    'AMD': 'Technology',
    'TSM': 'Technology',
    'ORCL': 'Technology',
    'ADBE': 'Technology',
    'CRM': 'Technology',
    'CSCO': 'Technology',
    'INTC': 'Technology',
    'QCOM': 'Technology',
    'TXN': 'Technology',
    'AMAT': 'Technology',
    'MU': 'Technology',
    'LRCX': 'Technology',
    'KLAC': 'Technology',
    'ASML': 'Technology',
    'PLTR': 'Technology',
    'MRVL': 'Technology',
    'ARM': 'Technology',
    'AMZN': 'Consumer Discretionary',
    'TSLA': 'Consumer Discretionary',
    'HD': 'Consumer Discretionary',
    'MCD': 'Consumer Discretionary',
    'NKE': 'Consumer Discretionary',
    'COST': 'Consumer Staples',
    'WMT': 'Consumer Staples',
    'PG': 'Consumer Staples',
    'KO': 'Consumer Staples',
    'PEP': 'Consumer Staples',
    'GOOGL': 'Communication Services',
    'GOOG': 'Communication Services',
    'META': 'Communication Services',
    'NFLX': 'Communication Services',
    'DIS': 'Communication Services',
    'TMUS': 'Communication Services',
    'ROKU': 'Communication Services',
    'BRK.B': 'Financials',
    'JPM': 'Financials',
    'V': 'Financials',
    'MA': 'Financials',
    'BAC': 'Financials',
    'WFC': 'Financials',
    'GS': 'Financials',
    'MS': 'Financials',
    'AXP': 'Financials',
    'COIN': 'Financials',
    'HOOD': 'Financials',
    'LLY': 'Healthcare',
    'UNH': 'Healthcare',
    'JNJ': 'Healthcare',
    'ABBV': 'Healthcare',
    'MRK': 'Healthcare',
    'TMO': 'Healthcare',
    'ABT': 'Healthcare',
    'ISRG': 'Healthcare',
    'CRSP': 'Healthcare',
    'XOM': 'Energy',
    'CVX': 'Energy',
    'COP': 'Energy',
    'SLB': 'Energy',
    'EOG': 'Energy',
    'CAT': 'Industrials',
    'HON': 'Industrials',
    'GE': 'Industrials',
    'UNP': 'Industrials',
    'BA': 'Industrials',
    'LIN': 'Materials',
    'NEE': 'Utilities',
    'AMT': 'Real Estate',
    'US-TREASURY': 'Fixed Income',
  };

  /// Approximate GICS sector weights for broad S&P 500 funds so uncovered
  /// residuals attribute cleanly in the Sectors tab instead of collapsing into
  /// a single "Broad Market" bucket.
  static const Map<String, double> _sp500ResidualSectors = {
    'Technology': 0.24,
    'Financials': 0.16,
    'Healthcare': 0.14,
    'Industrials': 0.11,
    'Consumer Discretionary': 0.09,
    'Consumer Staples': 0.07,
    'Communication Services': 0.06,
    'Energy': 0.05,
    'Utilities': 0.03,
    'Real Estate': 0.03,
    'Materials': 0.02,
  };

  /// Approximate sector weights for Nasdaq-100 / tech-tilted funds.
  static const Map<String, double> _nasdaq100ResidualSectors = {
    'Technology': 0.42,
    'Communication Services': 0.15,
    'Consumer Discretionary': 0.14,
    'Healthcare': 0.09,
    'Consumer Staples': 0.08,
    'Industrials': 0.07,
    'Utilities': 0.03,
    'Energy': 0.02,
  };

  /// Bundled snapshot manifest of widely held ETFs with explicit provenance.
  static final Map<String, EtfConstituentSnapshot> etfSnapshotManifest = {
    'SPY': EtfConstituentSnapshot(
      symbol: 'SPY',
      name: 'SPDR S&P 500 ETF Trust',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.071,
        'MSFT': 0.064,
        'NVDA': 0.066,
        'AMZN': 0.039,
        'META': 0.025,
        'GOOGL': 0.022,
        'GOOG': 0.018,
        'AVGO': 0.021,
        'BRK.B': 0.017,
        'TSLA': 0.016,
        'LLY': 0.015,
        'JPM': 0.014,
        'UNH': 0.012,
        'XOM': 0.012,
        'V': 0.011,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _sp500ResidualSectors,
    ),
    'VOO': EtfConstituentSnapshot(
      symbol: 'VOO',
      name: 'Vanguard S&P 500 ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.071,
        'MSFT': 0.064,
        'NVDA': 0.066,
        'AMZN': 0.039,
        'META': 0.025,
        'GOOGL': 0.022,
        'GOOG': 0.018,
        'AVGO': 0.021,
        'BRK.B': 0.017,
        'TSLA': 0.016,
        'LLY': 0.015,
        'JPM': 0.014,
        'UNH': 0.012,
        'XOM': 0.012,
        'V': 0.011,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _sp500ResidualSectors,
    ),
    'IVV': EtfConstituentSnapshot(
      symbol: 'IVV',
      name: 'iShares Core S&P 500 ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.071,
        'MSFT': 0.064,
        'NVDA': 0.066,
        'AMZN': 0.039,
        'META': 0.025,
        'GOOGL': 0.022,
        'AVGO': 0.021,
        'BRK.B': 0.017,
        'TSLA': 0.016,
        'LLY': 0.015,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'VTI': EtfConstituentSnapshot(
      symbol: 'VTI',
      name: 'Vanguard Total Stock Market ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.062,
        'MSFT': 0.056,
        'NVDA': 0.058,
        'AMZN': 0.034,
        'META': 0.022,
        'GOOGL': 0.019,
        'AVGO': 0.018,
        'BRK.B': 0.015,
        'TSLA': 0.014,
        'LLY': 0.013,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'QQQ': EtfConstituentSnapshot(
      symbol: 'QQQ',
      name: 'Invesco QQQ Trust',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.089,
        'MSFT': 0.081,
        'NVDA': 0.084,
        'AMZN': 0.054,
        'AVGO': 0.049,
        'META': 0.047,
        'TSLA': 0.035,
        'COST': 0.028,
        'GOOGL': 0.027,
        'GOOG': 0.026,
        'NFLX': 0.022,
        'AMD': 0.019,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _nasdaq100ResidualSectors,
    ),
    'JEPQ': EtfConstituentSnapshot(
      symbol: 'JEPQ',
      name: 'JPMorgan Nasdaq Equity Premium Income ETF',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'NVDA': 0.078,
        'AAPL': 0.076,
        'MSFT': 0.072,
        'AMZN': 0.051,
        'AVGO': 0.046,
        'META': 0.042,
        'GOOGL': 0.029,
        'TSLA': 0.028,
        'NFLX': 0.024,
        'COST': 0.021,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _nasdaq100ResidualSectors,
    ),
    'XLK': EtfConstituentSnapshot(
      symbol: 'XLK',
      name: 'Technology Select Sector SPDR Fund',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.145,
        'MSFT': 0.138,
        'NVDA': 0.152,
        'AVGO': 0.062,
        'ORCL': 0.036,
        'CRM': 0.032,
        'AMD': 0.028,
        'ADBE': 0.027,
        'CSCO': 0.024,
        'ACN': 0.024,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'SMH': EtfConstituentSnapshot(
      symbol: 'SMH',
      name: 'VanEck Semiconductor ETF',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'NVDA': 0.205,
        'TSM': 0.128,
        'AVGO': 0.082,
        'AMD': 0.052,
        'ASML': 0.049,
        'TXN': 0.045,
        'QCOM': 0.044,
        'AMAT': 0.043,
        'MU': 0.041,
        'LRCX': 0.039,
        'KLAC': 0.038,
        'MRVL': 0.035,
        'INTC': 0.028,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'SOXX': EtfConstituentSnapshot(
      symbol: 'SOXX',
      name: 'iShares Semiconductor ETF',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'NVDA': 0.095,
        'AVGO': 0.088,
        'AMD': 0.072,
        'QCOM': 0.058,
        'TXN': 0.055,
        'AMAT': 0.050,
        'MU': 0.048,
        'LRCX': 0.044,
        'KLAC': 0.043,
        'TSM': 0.042,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'ARKK': EtfConstituentSnapshot(
      symbol: 'ARKK',
      name: 'ARK Innovation ETF',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'TSLA': 0.125,
        'COIN': 0.088,
        'ROKU': 0.082,
        'PLTR': 0.068,
        'CRSP': 0.062,
        'HOOD': 0.055,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'XLF': EtfConstituentSnapshot(
      symbol: 'XLF',
      name: 'Financial Select Sector SPDR Fund',
      sector: 'Financials',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'BRK.B': 0.132,
        'JPM': 0.105,
        'V': 0.078,
        'MA': 0.064,
        'BAC': 0.044,
        'WFC': 0.036,
        'GS': 0.032,
        'MS': 0.025,
        'AXP': 0.023,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'XLE': EtfConstituentSnapshot(
      symbol: 'XLE',
      name: 'Energy Select Sector SPDR Fund',
      sector: 'Energy',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'XOM': 0.228,
        'CVX': 0.162,
        'COP': 0.075,
        'EOG': 0.048,
        'SLB': 0.044,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'XLV': EtfConstituentSnapshot(
      symbol: 'XLV',
      name: 'Health Care Select Sector SPDR Fund',
      sector: 'Healthcare',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'LLY': 0.134,
        'UNH': 0.098,
        'JNJ': 0.076,
        'ABBV': 0.064,
        'MRK': 0.052,
        'TMO': 0.044,
        'ABT': 0.038,
        'ISRG': 0.036,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'VUG': EtfConstituentSnapshot(
      symbol: 'VUG',
      name: 'Vanguard Growth ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.118,
        'MSFT': 0.109,
        'NVDA': 0.112,
        'AMZN': 0.065,
        'META': 0.042,
        'GOOGL': 0.037,
        'AVGO': 0.036,
        'TSLA': 0.028,
        'LLY': 0.027,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'VTV': EtfConstituentSnapshot(
      symbol: 'VTV',
      name: 'Vanguard Value ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'BRK.B': 0.038,
        'JPM': 0.034,
        'XOM': 0.029,
        'UNH': 0.028,
        'WMT': 0.024,
        'PG': 0.023,
        'JNJ': 0.021,
        'ABBV': 0.020,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'SCHD': EtfConstituentSnapshot(
      symbol: 'SCHD',
      name: 'Schwab U.S. Dividend Equity ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'ABBV': 0.044,
        'HD': 0.042,
        'TXN': 0.041,
        'KO': 0.041,
        'PEP': 0.040,
        'CSCO': 0.039,
        'CVX': 0.038,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'DIA': EtfConstituentSnapshot(
      symbol: 'DIA',
      name: 'SPDR Dow Jones Industrial Average ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'GS': 0.084,
        'UNH': 0.079,
        'MSFT': 0.068,
        'HD': 0.061,
        'CAT': 0.058,
        'AMZN': 0.034,
        'AAPL': 0.033,
        'V': 0.045,
        'JPM': 0.036,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'IWM': EtfConstituentSnapshot(
      symbol: 'IWM',
      name: 'iShares Russell 2000 ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {},
      constituentSectors: _knownConstituentSectors,
    ),
    'BND': EtfConstituentSnapshot(
      symbol: 'BND',
      name: 'Vanguard Total Bond Market ETF',
      sector: 'Fixed Income',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'US-TREASURY': 0.48,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'JEPI': EtfConstituentSnapshot(
      symbol: 'JEPI',
      name: 'JPMorgan Equity Premium Income ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'PG': 0.019,
        'MA': 0.018,
        'V': 0.018,
        'MSFT': 0.017,
        'AMZN': 0.017,
        'NVDA': 0.017,
        'META': 0.016,
        'ABBV': 0.016,
        'UNH': 0.016,
        'HD': 0.015,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _sp500ResidualSectors,
    ),
    'VYM': EtfConstituentSnapshot(
      symbol: 'VYM',
      name: 'Vanguard High Dividend Yield ETF',
      sector: 'Broad Market',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AVGO': 0.041,
        'JPM': 0.036,
        'XOM': 0.032,
        'PG': 0.026,
        'JNJ': 0.025,
        'HD': 0.024,
        'ABBV': 0.023,
        'CVX': 0.021,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _sp500ResidualSectors,
    ),
    'QQQM': EtfConstituentSnapshot(
      symbol: 'QQQM',
      name: 'Invesco NASDAQ 100 ETF',
      sector: 'Technology',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'AAPL': 0.089,
        'MSFT': 0.081,
        'NVDA': 0.084,
        'AMZN': 0.054,
        'AVGO': 0.049,
        'META': 0.047,
        'TSLA': 0.035,
        'COST': 0.028,
        'GOOGL': 0.027,
        'GOOG': 0.026,
        'NFLX': 0.022,
        'AMD': 0.019,
      },
      constituentSectors: _knownConstituentSectors,
      sectorWeights: _nasdaq100ResidualSectors,
    ),
    'TLT': EtfConstituentSnapshot(
      symbol: 'TLT',
      name: 'iShares 20+ Year Treasury Bond ETF',
      sector: 'Fixed Income',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'US-TREASURY': 0.99,
      },
      constituentSectors: _knownConstituentSectors,
    ),
    'GLD': EtfConstituentSnapshot(
      symbol: 'GLD',
      name: 'SPDR Gold Shares',
      sector: 'Commodities',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'GOLD': 1.0,
      },
      constituentSectors: const {'GOLD': 'Commodities'},
    ),
    'VXUS': EtfConstituentSnapshot(
      symbol: 'VXUS',
      name: 'Vanguard Total International Stock ETF',
      sector: 'International',
      asOfDate: _manifestAsOf,
      source: _manifestSource,
      weights: const {
        'TSM': 0.022,
        'ASML': 0.012,
      },
      constituentSectors: _knownConstituentSectors,
    ),
  };

  /// Safely parses a Remote Config / cached JSON ETF snapshot override payload.
  ///
  /// Expected shape:
  /// `{ "SPY": { "name": "...", "sector": "...", "asOfDate": "2026-12-01",
  ///   "source": "Remote v2026.12", "weights": { "AAPL": 0.071 },
  ///   "sectorWeights": { "Technology": 0.24 } } }`
  ///
  /// Returns an empty map if [rawJson] is blank or malformed so callers always
  /// fall back cleanly to [etfSnapshotManifest].
  static Map<String, EtfConstituentSnapshot> parseManifestJson(String rawJson) {
    if (rawJson.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return const {};
      final parsed = <String, EtfConstituentSnapshot>{};
      for (final entry in decoded.entries) {
        final sym = entry.key.trim().toUpperCase();
        final data = entry.value;
        if (sym.isEmpty || data is! Map<String, dynamic>) continue;
        final rawWeights = data['weights'];
        if (rawWeights is! Map<String, dynamic>) continue;
        final weights = <String, double>{};
        for (final w in rawWeights.entries) {
          final k = w.key.trim().toUpperCase();
          final v = (w.value is num) ? (w.value as num).toDouble() : null;
          if (k.isNotEmpty && v != null && v.isFinite && v > 0 && v <= 1.0) {
            weights[k] = v;
          }
        }
        if (weights.isEmpty) continue;
        final sectorWeights = <String, double>{};
        final rawSectorWeights = data['sectorWeights'];
        if (rawSectorWeights is Map<String, dynamic>) {
          for (final sw in rawSectorWeights.entries) {
            final v = (sw.value is num) ? (sw.value as num).toDouble() : null;
            if (sw.key.trim().isNotEmpty && v != null && v.isFinite && v > 0) {
              sectorWeights[sw.key.trim()] = v;
            }
          }
        }
        final asOf = DateTime.tryParse(data['asOfDate']?.toString() ?? '') ??
            _manifestAsOf;
        parsed[sym] = EtfConstituentSnapshot(
          symbol: sym,
          name: (data['name']?.toString().trim().isNotEmpty == true)
              ? data['name'].toString().trim()
              : sym,
          sector: (data['sector']?.toString().trim().isNotEmpty == true)
              ? data['sector'].toString().trim()
              : unknownSector,
          asOfDate: asOf.toUtc(),
          source: (data['source']?.toString().trim().isNotEmpty == true)
              ? data['source'].toString().trim()
              : 'Remote snapshot',
          weights: weights,
          constituentSectors: _knownConstituentSectors,
          sectorWeights: sectorWeights,
        );
      }
      return parsed;
    } catch (_) {
      return const {};
    }
  }

  /// Merges remote/cached snapshot overrides on top of [etfSnapshotManifest].
  static Map<String, EtfConstituentSnapshot> mergeManifestOverrides(
    Map<String, EtfConstituentSnapshot> overrides,
  ) {
    if (overrides.isEmpty) return etfSnapshotManifest;
    return {
      ...etfSnapshotManifest,
      ...overrides,
    };
  }

  /// Computes a complete on-device look-through report from hydrated stores.
  static PortfolioLookThroughReport analyze({
    required List<InstrumentPosition> positions,
    List<OptionAggregatePosition> optionPositions = const [],
    Map<String, EtfConstituentSnapshot>? manifest,
    DateTime? now,
    Set<String> knownUnmappedEtfSymbols = const {},
    Map<String, String> accountLabels = const {},
    Map<String, double> spotPriceOverrides = const {},
    bool includeOptionExposure = true,
    bool lookThroughEtfOptions = false,
  }) {
    final effectiveNow = (now ?? DateTime.now()).toUtc();
    final snapshots = manifest ?? etfSnapshotManifest;

    final accounts = <String>{};
    final heldMappedEtfSet = <String>{};
    final unmappedEtfSet = <String>{};
    final usedSnapshotMap = <String, EtfConstituentSnapshot>{};

    final directByTicker = <String, double>{};
    final etfByTicker = <String, double>{};
    final optionByTicker = <String, double>{};
    final sectorByTicker = <String, String>{};
    final sourcesByTicker = <String, List<ExposureSourceBreakdown>>{};
    final sectorDollars = <String, double>{};
    final spotBySymbol = <String, double>{
      for (final e in spotPriceOverrides.entries)
        if (e.key.trim().isNotEmpty && e.value.isFinite && e.value > 0)
          e.key.trim().toUpperCase(): e.value,
    };
    final missingSpotSet = <String>{};

    double totalGross = 0.0;
    double totalNet = 0.0;
    int optionsIncluded = 0;
    int optionsSkipped = 0;
    int optionsSkippedMissingDelta = 0;
    int optionsSkippedMissingSpot = 0;
    int optionsPriceBackfilledCount = 0;

    String? resolveAccountLabel(String rawUrl) {
      final trimmed = rawUrl.trim();
      if (trimmed.isEmpty) return null;
      final explicit = accountLabels[trimmed];
      if (explicit != null && explicit.trim().isNotEmpty) {
        return explicit.trim();
      }
      return _shortAccountLabel(trimmed);
    }

    void addSource(String ticker, ExposureSourceBreakdown source) {
      (sourcesByTicker[ticker] ??= []).add(source);
    }

    void addSector(String sector, double dollars) {
      final normalized = sector.trim().isEmpty ? unknownSector : sector.trim();
      sectorDollars[normalized] = (sectorDollars[normalized] ?? 0.0) + dollars;
    }

    void addResidualSectors(
        EtfConstituentSnapshot snapshot, double residualDollars) {
      if (snapshot.sectorWeights.isEmpty) {
        addSector(snapshot.sector, residualDollars);
        return;
      }
      final weightTotal =
          snapshot.sectorWeights.values.fold<double>(0.0, (a, b) => a + b);
      if (weightTotal <= 0) {
        addSector(snapshot.sector, residualDollars);
        return;
      }
      for (final entry in snapshot.sectorWeights.entries) {
        if (entry.value <= 0) continue;
        addSector(entry.key, residualDollars * (entry.value / weightTotal));
      }
    }

    // 1. Direct equity & ETF look-through decomposition.
    for (final pos in positions) {
      final symbol = pos.instrumentObj?.symbol.trim().toUpperCase() ?? '';
      if (symbol.isEmpty) continue;

      final value = pos.marketValue;
      final quotePrice =
          pos.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
              pos.instrumentObj?.quoteObj?.lastTradePrice;
      if (quotePrice != null && quotePrice.isFinite && quotePrice > 0) {
        spotBySymbol[symbol] = quotePrice;
      }
      if (!value.isFinite || value.abs() <= 0.005) continue;

      if (pos.account.trim().isNotEmpty) {
        accounts.add(pos.account.trim());
      }

      totalGross += value.abs();
      totalNet += value;

      final snapshot = snapshots[symbol];
      if (snapshot != null && snapshot.weights.isNotEmpty) {
        heldMappedEtfSet.add(symbol);
        usedSnapshotMap[symbol] = snapshot;

        double allocatedWeight = 0.0;
        for (final entry in snapshot.weights.entries) {
          final underlying = entry.key.trim().toUpperCase();
          final weight = entry.value;
          if (underlying.isEmpty || weight <= 0) continue;

          final slice = value * weight;
          allocatedWeight += weight;

          etfByTicker[underlying] = (etfByTicker[underlying] ?? 0.0) + slice;
          final uSector = snapshot.constituentSectors[underlying] ??
              _knownConstituentSectors[underlying] ??
              snapshot.sector;
          sectorByTicker.putIfAbsent(underlying, () => uSector);
          addSector(uSector, slice);
          addSource(
            underlying,
            ExposureSourceBreakdown(
              sourceSymbol: symbol,
              kind: ExposureSourceKind.etfLookThrough,
              dollarExposure: slice,
              weightPercent: 0.0, // Backfilled once totalGross is known.
              accountLabel: resolveAccountLabel(pos.account),
            ),
          );
        }

        final residualFraction = (1.0 - allocatedWeight).clamp(0.0, 1.0);
        if (residualFraction > 0.001) {
          final residualDollars = value * residualFraction;
          etfByTicker[residualLabel] =
              (etfByTicker[residualLabel] ?? 0.0) + residualDollars;
          sectorByTicker.putIfAbsent(residualLabel, () => snapshot.sector);
          addResidualSectors(snapshot, residualDollars);
          addSource(
            residualLabel,
            ExposureSourceBreakdown(
              sourceSymbol: symbol,
              kind: ExposureSourceKind.etfLookThrough,
              dollarExposure: residualDollars,
              weightPercent: 0.0,
              accountLabel: resolveAccountLabel(pos.account),
            ),
          );
        }
        continue;
      }

      // Check whether this is an ETF with an empty snapshot or explicitly flagged.
      final isKnownUnmapped = (snapshot != null && snapshot.weights.isEmpty) ||
          knownUnmappedEtfSymbols.contains(symbol) ||
          (pos.instrumentObj?.type.toLowerCase() == 'etp');
      if (isKnownUnmapped) {
        unmappedEtfSet.add(symbol);
        if (snapshot != null) {
          usedSnapshotMap[symbol] = snapshot;
        }
      }

      final fallbackSector =
          snapshot?.sector ?? _knownConstituentSectors[symbol] ?? unknownSector;
      directByTicker[symbol] = (directByTicker[symbol] ?? 0.0) + value;
      sectorByTicker.putIfAbsent(symbol, () => fallbackSector);
      addSector(fallbackSector, value);
      addSource(
        symbol,
        ExposureSourceBreakdown(
          sourceSymbol: symbol,
          kind: ExposureSourceKind.directEquity,
          dollarExposure: value,
          weightPercent: 0.0,
          accountLabel: resolveAccountLabel(pos.account),
        ),
      );
    }

    // 2. Delta-adjusted option exposure.
    if (includeOptionExposure) {
      for (final opt in optionPositions) {
        final symbol = opt.symbol.trim().toUpperCase();
        final qty = opt.quantity;
        if (symbol.isEmpty || qty == null || qty.abs() <= 0.0001) {
          continue;
        }

        final delta = opt.optionInstrument?.optionMarketData?.delta;
        if (delta == null || !delta.isFinite) {
          optionsSkipped++;
          optionsSkippedMissingDelta++;
          continue;
        }

        double? spot =
            opt.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
                opt.instrumentObj?.quoteObj?.lastTradePrice;
        if (spot == null || !spot.isFinite || spot <= 0) {
          final fallbackSpot = spotBySymbol[symbol];
          if (fallbackSpot != null &&
              fallbackSpot.isFinite &&
              fallbackSpot > 0) {
            spot = fallbackSpot;
            optionsPriceBackfilledCount++;
          } else {
            optionsSkipped++;
            optionsSkippedMissingSpot++;
            missingSpotSet.add(symbol);
            continue;
          }
        }

        if (opt.account.trim().isNotEmpty) {
          accounts.add(opt.account.trim());
        }

        final multiplier =
            (opt.tradeValueMultiplier != null && opt.tradeValueMultiplier! > 0)
                ? opt.tradeValueMultiplier!
                : 100.0;
        final directionSign =
            opt.direction.toLowerCase() == 'credit' ? -1.0 : 1.0;
        final deltaExposure = delta * qty * directionSign * multiplier * spot;
        if (!deltaExposure.isFinite || deltaExposure.abs() <= 0.005) {
          optionsSkipped++;
          continue;
        }

        optionsIncluded++;
        totalGross += deltaExposure.abs();
        totalNet += deltaExposure;

        final optAccountLabel = resolveAccountLabel(opt.account);
        final snapshot = lookThroughEtfOptions ? snapshots[symbol] : null;
        if (snapshot != null && snapshot.weights.isNotEmpty) {
          heldMappedEtfSet.add(symbol);
          usedSnapshotMap[symbol] = snapshot;

          double allocatedWeight = 0.0;
          for (final entry in snapshot.weights.entries) {
            final underlying = entry.key.trim().toUpperCase();
            final weight = entry.value;
            if (underlying.isEmpty || weight <= 0) continue;

            final slice = deltaExposure * weight;
            allocatedWeight += weight;

            optionByTicker[underlying] =
                (optionByTicker[underlying] ?? 0.0) + slice;
            final uSector = snapshot.constituentSectors[underlying] ??
                _knownConstituentSectors[underlying] ??
                snapshot.sector;
            sectorByTicker.putIfAbsent(underlying, () => uSector);
            addSector(uSector, slice);
            addSource(
              underlying,
              ExposureSourceBreakdown(
                sourceSymbol: '$symbol OPT',
                kind: ExposureSourceKind.optionDeltaAdjusted,
                dollarExposure: slice,
                weightPercent: 0.0,
                accountLabel: optAccountLabel,
              ),
            );
          }

          final residualFraction = (1.0 - allocatedWeight).clamp(0.0, 1.0);
          if (residualFraction > 0.001) {
            final residualDollars = deltaExposure * residualFraction;
            optionByTicker[residualLabel] =
                (optionByTicker[residualLabel] ?? 0.0) + residualDollars;
            sectorByTicker.putIfAbsent(residualLabel, () => snapshot.sector);
            addResidualSectors(snapshot, residualDollars);
            addSource(
              residualLabel,
              ExposureSourceBreakdown(
                sourceSymbol: '$symbol OPT',
                kind: ExposureSourceKind.optionDeltaAdjusted,
                dollarExposure: residualDollars,
                weightPercent: 0.0,
                accountLabel: optAccountLabel,
              ),
            );
          }
          continue;
        }

        final optSector = _knownConstituentSectors[symbol] ??
            snapshots[symbol]?.sector ??
            unknownSector;
        optionByTicker[symbol] =
            (optionByTicker[symbol] ?? 0.0) + deltaExposure;
        sectorByTicker.putIfAbsent(symbol, () => optSector);
        addSector(optSector, deltaExposure);
        addSource(
          symbol,
          ExposureSourceBreakdown(
            sourceSymbol: '$symbol OPT',
            kind: ExposureSourceKind.optionDeltaAdjusted,
            dollarExposure: deltaExposure,
            weightPercent: 0.0,
            accountLabel: optAccountLabel,
          ),
        );
      }
    }

    // 3. Build sorted underlying rows with gross-basis percentages.
    final allTickers = <String>{
      ...directByTicker.keys,
      ...etfByTicker.keys,
      ...optionByTicker.keys,
    };

    final underlyings = <UnderlyingLookThroughRow>[];
    for (final ticker in allTickers) {
      final direct = directByTicker[ticker] ?? 0.0;
      final etf = etfByTicker[ticker] ?? 0.0;
      final opt = optionByTicker[ticker] ?? 0.0;
      final total = direct + etf + opt;
      final pct = totalGross > 0 ? (total / totalGross) * 100.0 : 0.0;
      final rawSources = sourcesByTicker[ticker] ?? const [];
      final resolvedSources = rawSources
          .map(
            (s) => ExposureSourceBreakdown(
              sourceSymbol: s.sourceSymbol,
              kind: s.kind,
              dollarExposure: s.dollarExposure,
              weightPercent:
                  totalGross > 0 ? (s.dollarExposure / totalGross) * 100.0 : 0,
              accountLabel: s.accountLabel,
            ),
          )
          .toList()
        ..sort(
            (a, b) => b.dollarExposure.abs().compareTo(a.dollarExposure.abs()));

      underlyings.add(
        UnderlyingLookThroughRow(
          symbol: ticker,
          sector: sectorByTicker[ticker] ?? unknownSector,
          directDollars: direct,
          etfDollars: etf,
          optionDeltaDollars: opt,
          totalDollarExposure: total,
          effectiveWeightPercent: pct,
          sources: resolvedSources,
          isUnmappedEtf: unmappedEtfSet.contains(ticker),
          isResidualBucket: ticker == residualLabel,
        ),
      );
    }

    underlyings.sort((a, b) {
      if (a.isResidualBucket != b.isResidualBucket) {
        return a.isResidualBucket ? 1 : -1;
      }
      return b.totalDollarExposure.abs().compareTo(a.totalDollarExposure.abs());
    });

    // 4. Build sorted sector rows.
    final sectors = sectorDollars.entries
        .where((e) => e.value.abs() > 0.005)
        .map(
          (e) => SectorLookThroughRow(
            sector: e.key,
            dollarExposure: e.value,
            weightPercent: totalGross > 0 ? (e.value / totalGross) * 100.0 : 0,
          ),
        )
        .toList()
      ..sort(
          (a, b) => b.dollarExposure.abs().compareTo(a.dollarExposure.abs()));

    // 5. Pairwise ETF overlap across held mapped funds.
    final heldMappedEtfs = heldMappedEtfSet.toList()..sort();
    final overlapPairs = <FundOverlapPair>[];
    for (var i = 0; i < heldMappedEtfs.length; i++) {
      for (var j = i + 1; j < heldMappedEtfs.length; j++) {
        final left = snapshots[heldMappedEtfs[i]]!;
        final right = snapshots[heldMappedEtfs[j]]!;
        double overlapSum = 0.0;
        final shared = <String>[];

        for (final entry in left.weights.entries) {
          final rWeight = right.weights[entry.key];
          if (rWeight != null && rWeight > 0 && entry.value > 0) {
            overlapSum += entry.value < rWeight ? entry.value : rWeight;
            shared.add(entry.key);
          }
        }
        if (overlapSum > 0.001) {
          shared.sort((a, b) {
            final aMin = _minWeight(left.weights[a]!, right.weights[a]!);
            final bMin = _minWeight(left.weights[b]!, right.weights[b]!);
            return bMin.compareTo(aMin);
          });
          overlapPairs.add(
            FundOverlapPair(
              leftSymbol: left.symbol,
              rightSymbol: right.symbol,
              weightedOverlapPercent: overlapSum * 100.0,
              sharedHoldings: shared,
            ),
          );
        }
      }
    }
    overlapPairs.sort(
      (a, b) => b.weightedOverlapPercent.compareTo(a.weightedOverlapPercent),
    );

    // 6. Snapshot freshness summary.
    final usedSnapshots = usedSnapshotMap.values.toList()
      ..sort((a, b) => a.symbol.compareTo(b.symbol));
    DateTime? oldest;
    DateTime? newest;
    var worstFreshness = SnapshotFreshness.fresh;

    for (final snap in usedSnapshots) {
      if (oldest == null || snap.asOfDate.isBefore(oldest)) {
        oldest = snap.asOfDate;
      }
      if (newest == null || snap.asOfDate.isAfter(newest)) {
        newest = snap.asOfDate;
      }
      final f = snap.freshness(effectiveNow);
      if (f == SnapshotFreshness.stale) {
        worstFreshness = SnapshotFreshness.stale;
      } else if (f == SnapshotFreshness.aging &&
          worstFreshness == SnapshotFreshness.fresh) {
        worstFreshness = SnapshotFreshness.aging;
      }
    }

    return PortfolioLookThroughReport(
      totalGrossExposure: totalGross,
      totalNetExposure: totalNet,
      underlyings: underlyings,
      sectors: sectors,
      overlapPairs: overlapPairs,
      heldMappedEtfs: heldMappedEtfs,
      unmappedEtfs: unmappedEtfSet.toList()..sort(),
      usedSnapshots: usedSnapshots,
      oldestSnapshotDate: oldest,
      newestSnapshotDate: newest,
      overallFreshness: worstFreshness,
      includedAccountsCount: accounts.length,
      optionsIncludedCount: optionsIncluded,
      optionsSkippedCount: optionsSkipped,
      optionsSkippedMissingDelta: optionsSkippedMissingDelta,
      optionsSkippedMissingSpot: optionsSkippedMissingSpot,
      optionsPriceBackfilledCount: optionsPriceBackfilledCount,
      missingSpotSymbols: missingSpotSet.toList()..sort(),
      hasOptionExposure: optionsIncluded > 0,
      generatedAt: effectiveNow,
    );
  }

  static double _minWeight(double a, double b) => a < b ? a : b;

  static String? _shortAccountLabel(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final parts = rawUrl.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return null;
    final tail = parts.last;
    return tail.length > 4 ? '••${tail.substring(tail.length - 4)}' : tail;
  }
}
