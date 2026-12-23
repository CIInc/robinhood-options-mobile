import 'dart:async';
import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/gamma_exposure_model.dart';
import 'package:robinhood_options_mobile/services/gamma_exposure_repository.dart';

/// Callback signature for fetching intraday GEX data in tests or custom hosts.
typedef ZeroDteGexFetcher = Future<GammaExposureData?> Function(
  String symbol,
  String expirationFilter,
);

/// Intraday 0DTE/1DTE Volatility, Net Dealer GEX & Pin Magnetism Radar.
class ZeroDteGexRadarWidget extends StatefulWidget {
  final String symbol;
  final double? spotPrice;
  final GammaExposureData? initialData;
  final Stream<double>? spotPriceStream;
  final ZeroDteGexFetcher? onFetchData;
  final VoidCallback? onOpenFullGex;
  final ValueChanged<GammaExposureData>? onDataLoaded;

  const ZeroDteGexRadarWidget({
    super.key,
    required this.symbol,
    this.spotPrice,
    this.initialData,
    this.spotPriceStream,
    this.onFetchData,
    this.onOpenFullGex,
    this.onDataLoaded,
  });

  @override
  State<ZeroDteGexRadarWidget> createState() => _ZeroDteGexRadarWidgetState();
}

class _ZeroDteGexRadarWidgetState extends State<ZeroDteGexRadarWidget> {
  static const Duration _streamThrottle = Duration(milliseconds: 250);

  GammaExposureData? _data;
  bool _loading = false;
  bool _isSimulated = false;
  String _expirationFilter = '0dte';
  double? _liveSpot;
  GexStrikeLevel? _selectedStrike;
  StreamSubscription<double>? _spotSub;
  DateTime _lastStreamEmit = DateTime.fromMillisecondsSinceEpoch(0);
  double? _pendingSpot;
  Timer? _throttleTimer;

  @override
  void initState() {
    super.initState();
    _data = widget.initialData;
    _liveSpot = widget.spotPrice ?? widget.initialData?.spotPrice;
    if (_data == null) {
      _loadData();
    }
    _bindSpotStream();
  }

  @override
  void didUpdateWidget(covariant ZeroDteGexRadarWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol) {
      _selectedStrike = null;
      _loadData();
    } else if (oldWidget.spotPrice != widget.spotPrice &&
        widget.spotPrice != null) {
      _liveSpot = widget.spotPrice;
    }
    if (oldWidget.spotPriceStream != widget.spotPriceStream) {
      _spotSub?.cancel();
      _bindSpotStream();
    }
  }

  @override
  void dispose() {
    _spotSub?.cancel();
    _throttleTimer?.cancel();
    super.dispose();
  }

  void _bindSpotStream() {
    final stream = widget.spotPriceStream;
    if (stream == null) return;
    _spotSub = stream.listen((price) {
      final now = DateTime.now();
      final elapsed = now.difference(_lastStreamEmit);
      if (elapsed >= _streamThrottle) {
        _lastStreamEmit = now;
        if (mounted) {
          setState(() => _liveSpot = price);
        }
      } else {
        _pendingSpot = price;
        _throttleTimer ??= Timer(_streamThrottle - elapsed, () {
          _throttleTimer = null;
          _lastStreamEmit = DateTime.now();
          if (mounted && _pendingSpot != null) {
            setState(() => _liveSpot = _pendingSpot);
          }
        });
      }
    });
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    if (!mounted) return;
    if (!forceRefresh && widget.onFetchData == null) {
      final memCached = GammaExposureRepository.getCachedMemory(
        widget.symbol,
        expirationFilter: _expirationFilter,
      );
      if (memCached != null) {
        setState(() {
          _data = memCached;
          _liveSpot ??= memCached.spotPrice;
          _loading = false;
          _isSimulated = false;
        });
        widget.onDataLoaded?.call(memCached);
        return;
      }
    }

    setState(() {
      _loading = true;
      _isSimulated = false;
    });

    if (!forceRefresh && widget.onFetchData == null) {
      final fsCached = await GammaExposureRepository.readFirestoreSnapshot(
        widget.symbol,
        expirationFilter: _expirationFilter,
      );
      if (fsCached != null && mounted) {
        setState(() {
          _data = fsCached;
          _liveSpot ??= fsCached.spotPrice;
          _loading = false;
          _isSimulated = false;
        });
        widget.onDataLoaded?.call(fsCached);
        if (!fsCached.isIntradayStale()) return;
      }
    }

    GammaExposureData? fetched;
    try {
      if (widget.onFetchData != null) {
        fetched = await widget.onFetchData!(widget.symbol, _expirationFilter);
      } else {
        fetched = await GammaExposureRepository.fetchRemote(
          widget.symbol,
          spotPrice: _liveSpot,
          expirationFilter: _expirationFilter,
          forceRefresh: forceRefresh,
        );
      }
    } catch (_) {
      fetched = null;
    }

    if (!mounted) return;
    if (fetched != null && fetched.gexByStrike.isNotEmpty) {
      setState(() {
        _data = fetched;
        _liveSpot ??= fetched!.spotPrice;
        _loading = false;
        _isSimulated = false;
      });
      widget.onDataLoaded?.call(fetched);
    } else if (_data == null || forceRefresh) {
      final fallback = _buildSyntheticIntradayData(
        widget.symbol,
        _liveSpot ?? 595.0,
        _expirationFilter,
      );
      setState(() {
        _data = fallback;
        _liveSpot ??= fallback.spotPrice;
        _loading = false;
        _isSimulated = true;
      });
      widget.onDataLoaded?.call(fallback);
    } else {
      setState(() => _loading = false);
    }
  }

  GammaExposureData _buildSyntheticIntradayData(
    String symbol,
    double spot,
    String filter,
  ) {
    final center = spot.roundToDouble();
    final step = spot >= 200 ? 5.0 : 1.0;
    final strikes = <GexStrikeLevel>[];
    for (var i = -5; i <= 5; i++) {
      final strike = center + i * step;
      final dist = (strike - spot).abs();
      final callOi = (4200 / (1 + dist * 0.25)).roundToDouble();
      final putOi = (3800 / (1 + dist * 0.22)).roundToDouble();
      final callGex = callOi * 100 * (i >= 0 ? 1.8 : 0.4) * 1000;
      final putGex = putOi * 100 * (i < 0 ? 1.9 : 0.35) * 1000;
      strikes.add(GexStrikeLevel(
        strike: strike,
        callGamma: 0.04,
        putGamma: 0.04,
        callOI: callOi,
        putOI: putOi,
        callGEX: callGex,
        putGEX: putGex,
        netGEX: callGex - putGex,
      ));
    }
    final pinStrike = center + step;
    return GammaExposureData(
      symbol: symbol,
      spotPrice: spot,
      totalCallGEX: strikes.fold(0.0, (s, e) => s + e.callGEX),
      totalPutGEX: strikes.fold(0.0, (s, e) => s + e.putGEX),
      totalNetGEX: strikes.fold(0.0, (s, e) => s + e.netGEX),
      gammaFlip: center - step * 0.5,
      maxGammaStrike: pinStrike,
      callWall: pinStrike,
      putWall: center - step,
      gexByStrike: strikes,
      dealerPositioning: DealerPositioning.longGamma,
      signalStrength: 74,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      expirationFilter: filter,
      pinMagnetStrike: pinStrike,
      pinMagnetStrength: 68,
      charmDecay1h: -14500,
      charmDecay3h: -43500,
      estimatedRehedgeShares: 14500,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final data = _data;
    final currency = NumberFormat.simpleCurrency();
    final compact = NumberFormat.compact();
    final spot = _liveSpot ?? data?.spotPrice ?? 0.0;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.track_changes_rounded,
                    size: 20, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${widget.symbol} 0DTE Radar',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.onOpenFullGex != null)
                  TextButton(
                    onPressed: widget.onOpenFullGex,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Full GEX'),
                  ),
                IconButton(
                  tooltip: 'Refresh 0DTE GEX',
                  onPressed:
                      _loading ? null : () => _loadData(forceRefresh: true),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final entry in const [
                  ('0dte', '0DTE'),
                  ('1dte', '1DTE'),
                  ('all', 'All'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                    selected: _expirationFilter == entry.$1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (selected) {
                      if (!selected || _expirationFilter == entry.$1) return;
                      setState(() => _expirationFilter = entry.$1);
                      _loadData();
                    },
                  ),
                if (data != null) _buildFreshnessPill(data, colorScheme),
                if (_isSimulated)
                  Chip(
                    label: const Text('Simulated 0DTE',
                        style: TextStyle(fontSize: 11)),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colorScheme.secondaryContainer,
                  ),
              ],
            ),
            if (_loading && data == null) ...[
              const SizedBox(height: 24),
              const Center(child: CircularProgressIndicator()),
              const SizedBox(height: 24),
            ] else if (data != null) ...[
              const SizedBox(height: 12),
              _buildKeyLevelsRow(data, spot, currency, colorScheme),
              const SizedBox(height: 12),
              _buildCharmMeter(data, compact, colorScheme, theme),
              const SizedBox(height: 12),
              _buildStrikeBars(data, spot, currency, compact, theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFreshnessPill(GammaExposureData data, ColorScheme colorScheme) {
    final isStale = data.isIntradayStale();
    final updatedDt = DateTime.fromMillisecondsSinceEpoch(data.updatedAt);
    final timeStr = DateFormat.jm().format(updatedDt);
    final label = isStale ? 'Stale · $timeStr' : 'Fresh · $timeStr';
    final color = isStale ? Colors.orange : Colors.green;
    return Semantics(
      label: 'Intraday data status: $label',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isStale ? Icons.schedule_rounded : Icons.bolt_rounded,
              size: 13,
              color: color,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyLevelsRow(
    GammaExposureData data,
    double spot,
    NumberFormat currency,
    ColorScheme colorScheme,
  ) {
    final pinStrike = data.pinMagnetStrike ?? data.maxGammaStrike;
    final flipStrike = data.gammaFlip;

    Widget metricTile(String title, String value, String sub, Color accent) {
      return Semantics(
        label: '$title $value $sub',
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                sub,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 360;
        final tiles = [
          metricTile(
            'Spot Price',
            currency.format(spot),
            data.dealerPositioning.displayLabel,
            colorScheme.onSurface,
          ),
          metricTile(
            'Zero Gamma Flip',
            flipStrike != null ? currency.format(flipStrike) : 'N/A',
            flipStrike != null
                ? (spot >= flipStrike ? 'Above Flip' : 'Below Flip')
                : 'No flip',
            Colors.amber.shade700,
          ),
          metricTile(
            '4PM Pin Magnet',
            pinStrike != null ? currency.format(pinStrike) : 'N/A',
            '${data.pinMagnetStrength}% pin power',
            colorScheme.primary,
          ),
        ];

        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tiles[0],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: tiles[1]),
                  const SizedBox(width: 8),
                  Expanded(child: tiles[2]),
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: tiles[0]),
            const SizedBox(width: 8),
            Expanded(child: tiles[1]),
            const SizedBox(width: 8),
            Expanded(child: tiles[2]),
          ],
        );
      },
    );
  }

  Widget _buildCharmMeter(
    GammaExposureData data,
    NumberFormat compact,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    final rehedge = data.estimatedRehedgeShares;
    final direction = rehedge >= 0 ? 'Buy Pressure' : 'Sell Pressure';
    final rehedgeColor = rehedge >= 0 ? Colors.green : Colors.redAccent;

    return Semantics(
      label:
          'Intraday Charm Decay: 1 hour ${compact.format(data.charmDecay1h)} '
          'shares, 3 hours ${compact.format(data.charmDecay3h)} shares. '
          'Estimated market maker re-hedging: $direction '
          '${compact.format(rehedge.abs())} shares per hour.',
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.timelapse_rounded,
                    size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Intraday Charm Decay & Re-Hedge Flow',
                    style: theme.textTheme.labelLarge,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  '1h Δ Decay: ${compact.format(data.charmDecay1h)} sh',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  '3h Δ Decay: ${compact.format(data.charmDecay3h)} sh',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  'MM Re-Hedge: $direction (${compact.format(rehedge.abs())}/hr)',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: rehedgeColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStrikeBars(
    GammaExposureData data,
    double spot,
    NumberFormat currency,
    NumberFormat compact,
    ThemeData theme,
  ) {
    final strikes = data.nearMoneyStrikes.take(12).toList();
    if (strikes.isEmpty) {
      return Text(
        'No intraday strike levels available for $_expirationFilter.',
        style: theme.textTheme.bodySmall,
      );
    }

    final maxAbs = strikes.fold<double>(
      1.0,
      (prev, s) => max(prev, s.netGEX.abs()),
    );
    final pinStrike = data.pinMagnetStrike ?? data.maxGammaStrike;
    final flipStrike = data.gammaFlip;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Strike-by-Strike Net GEX',
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        ...strikes.map((level) {
          final isPin =
              pinStrike != null && (level.strike - pinStrike).abs() < 0.01;
          final isFlip =
              flipStrike != null && (level.strike - flipStrike).abs() < 0.5;
          final isSpot = (level.strike - spot).abs() < 1.0;
          final ratio = (level.netGEX.abs() / maxAbs).clamp(0.04, 1.0);
          final barColor =
              level.netGEX >= 0 ? Colors.teal.shade500 : Colors.redAccent;

          return InkWell(
            onTap: () => setState(() => _selectedStrike = level),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    child: Text(
                      currency.format(level.strike),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSpot || isPin
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 10,
                        backgroundColor: theme
                            .colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.4),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 56,
                    child: Text(
                      level.netGEX.abs() < 0.005
                          ? '\$0'
                          : '${level.netGEX > 0 ? '+\$' : '-\$'}${compact.format(level.netGEX.abs())}',
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                  if (isPin) ...[
                    const SizedBox(width: 4),
                    _badge('PIN', theme.colorScheme.primary),
                  ] else if (isFlip) ...[
                    const SizedBox(width: 4),
                    _badge('FLIP', Colors.amber.shade700),
                  ],
                ],
              ),
            ),
          );
        }),
        if (_selectedStrike != null) ...[
          const SizedBox(height: 8),
          Text(
            'Selected ${currency.format(_selectedStrike!.strike)}: '
            'Net GEX ${_selectedStrike!.netGEX.abs() < 0.005 ? '\$0' : '${_selectedStrike!.netGEX > 0 ? '+\$' : '-\$'}${compact.format(_selectedStrike!.netGEX.abs())}'} · '
            'Call OI ${NumberFormat.decimalPattern().format(_selectedStrike!.callOI.toInt())} · '
            'Put OI ${NumberFormat.decimalPattern().format(_selectedStrike!.putOI.toInt())}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}
