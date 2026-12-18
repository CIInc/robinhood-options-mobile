import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:robinhood_options_mobile/model/gamma_exposure_model.dart';

/// Result returned by [GammaExposureRepository.getSnapshot].
class GammaExposureLoadResult {
  final GammaExposureData data;
  final bool fromCache;

  const GammaExposureLoadResult({
    required this.data,
    required this.fromCache,
  });
}

/// Shared stale-while-revalidate repository for Gamma Exposure snapshots.
///
/// Deduplicates in-flight `getGammaExposure` calls across `GEX Profile`,
/// `0DTE GEX & Pin`, and `0DTE Squeeze` views and serves in-memory / Firestore
/// snapshots immediately when available.
class GammaExposureRepository {
  static const Duration _memoryTtl = Duration(minutes: 2);
  static const Duration _callableTimeout = Duration(seconds: 6);

  static final Map<String, ({GammaExposureData data, DateTime cachedAt})>
      _memoryCache = {};
  static final Map<String, Future<GammaExposureData?>> _inFlight = {};

  static String _cacheKey(String symbol, String expirationFilter) {
    final sym = symbol.trim().toUpperCase();
    return expirationFilter == 'all' ? sym : '${sym}_$expirationFilter';
  }

  /// Returns an immediate in-memory cached snapshot if fresh within [_memoryTtl].
  static GammaExposureData? getCachedMemory(
    String symbol, {
    String expirationFilter = 'all',
  }) {
    final key = _cacheKey(symbol, expirationFilter);
    final entry = _memoryCache[key];
    if (entry == null) return null;
    if (DateTime.now().difference(entry.cachedAt) >= _memoryTtl) return null;
    return entry.data;
  }

  /// Stores a computed or fetched snapshot in the shared in-memory cache.
  static void putMemoryCache(
    String symbol,
    GammaExposureData data, {
    String expirationFilter = 'all',
  }) {
    final key = _cacheKey(symbol, expirationFilter);
    _memoryCache[key] = (data: data, cachedAt: DateTime.now());
  }

  /// Reads the Firestore `gamma_exposure/{cacheKey}` document for fast initial paint.
  static Future<GammaExposureData?> readFirestoreSnapshot(
    String symbol, {
    String expirationFilter = 'all',
    FirebaseFirestore? firestore,
  }) async {
    try {
      final db = firestore ?? FirebaseFirestore.instance;
      final sym = symbol.trim().toUpperCase();
      final docId =
          expirationFilter == 'all' ? sym : '${sym}_$expirationFilter ';
      var doc = await db
          .collection('gamma_exposure')
          .doc(docId)
          .get()
          .timeout(const Duration(seconds: 3));
      if (!doc.exists && expirationFilter != 'all') {
        doc = await db
            .collection('gamma_exposure')
            .doc('${sym}_$expirationFilter')
            .get()
            .timeout(const Duration(seconds: 3));
      }
      if (!doc.exists || doc.data() == null) return null;
      final raw = Map<String, dynamic>.from(doc.data()!);
      final updatedAtRaw = raw['updatedAt'];
      if (updatedAtRaw is Timestamp) {
        raw['updatedAt'] = updatedAtRaw.millisecondsSinceEpoch;
      }
      final parsed = GammaExposureData.fromJson(raw);
      if (parsed.gexByStrike.isEmpty) return null;
      putMemoryCache(symbol, parsed, expirationFilter: expirationFilter);
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// Fetches live/server GEX via `getGammaExposure`, deduplicating concurrent
  /// requests for the same `(symbol, expirationFilter)` key.
  static Future<GammaExposureData?> fetchRemote(
    String symbol, {
    double? spotPrice,
    String expirationFilter = 'all',
    bool forceRefresh = false,
  }) {
    final key = _cacheKey(symbol, expirationFilter);
    if (!forceRefresh) {
      final cached =
          getCachedMemory(symbol, expirationFilter: expirationFilter);
      if (cached != null) return Future.value(cached);
      final existing = _inFlight[key];
      if (existing != null) return existing;
    }

    final future = () async {
      try {
        final callable =
            FirebaseFunctions.instance.httpsCallable('getGammaExposure');
        final res = await callable.call<dynamic>({
          'symbol': symbol.trim().toUpperCase(),
          if (spotPrice != null) 'spotPrice': spotPrice,
          'expirationFilter': expirationFilter,
        }).timeout(_callableTimeout);
        if (res.data is Map) {
          final responseMap = Map<String, dynamic>.from(res.data as Map);
          GammaExposureData? parsed;
          if (responseMap['status'] == 'ok' && responseMap['data'] is Map) {
            parsed = GammaExposureData.fromJson(
              Map<String, dynamic>.from(responseMap['data'] as Map),
            );
          } else if (responseMap['symbol'] != null) {
            parsed = GammaExposureData.fromJson(responseMap);
          }
          if (parsed != null && parsed.gexByStrike.isNotEmpty) {
            putMemoryCache(symbol, parsed, expirationFilter: expirationFilter);
            return parsed;
          }
        }
      } catch (_) {
        // Callers handle fallback cleanly.
      }
      return null;
    }();

    _inFlight[key] = future;
    future.whenComplete(() {
      if (_inFlight[key] == future) {
        _inFlight.remove(key);
      }
    });
    return future;
  }

  /// Clears the in-memory cache (primarily for deterministic unit tests).
  static void clearCache() {
    _memoryCache.clear();
    _inFlight.clear();
  }
}
