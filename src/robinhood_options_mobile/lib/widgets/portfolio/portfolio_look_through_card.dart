import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/portfolio_look_through_models.dart';
import 'package:robinhood_options_mobile/services/portfolio_look_through_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';

/// Distinct high-contrast channel color for delta-adjusted option exposure.
Color _optionChannelColor(ThemeData theme) =>
    theme.brightness == Brightness.dark
        ? Colors.amber.shade500
        : Colors.amber.shade800;

/// Responsive (320px-safe) X-Ray card surfacing effective single-name, sector,
/// and ETF overlap exposure across linked accounts.
class PortfolioLookThroughCard extends StatefulWidget {
  final PortfolioLookThroughReport report;

  /// Optional precomputed report excluding delta-adjusted option exposure.
  final PortfolioLookThroughReport? exOptionsReport;

  /// Optional precomputed report decomposing mapped-ETF option delta through
  /// constituent snapshots.
  final PortfolioLookThroughReport? etfOptionsLookThroughReport;

  /// Fails closed to `false` so callers must explicitly opt in to showing
  /// unmasked dollar figures.
  final bool showBalances;
  final VoidCallback? onTap;

  /// Optional callback fired when the user taps an underlying row inside the
  /// detail sheet (e.g. to open `InstrumentWidget`).
  final ValueChanged<String>? onOpenSymbol;

  /// Optional lazy quote fetcher invoked when the sheet opens and option
  /// underlyings are missing spot prices.
  final Future<void> Function(List<String> symbols)? onFetchMissingSpots;

  const PortfolioLookThroughCard({
    super.key,
    required this.report,
    this.exOptionsReport,
    this.etfOptionsLookThroughReport,
    this.showBalances = false,
    this.onTap,
    this.onOpenSymbol,
    this.onFetchMissingSpots,
  });

  @override
  State<PortfolioLookThroughCard> createState() =>
      _PortfolioLookThroughCardState();
}

class _PortfolioLookThroughCardState extends State<PortfolioLookThroughCard> {
  bool _includeOptions = true;
  bool _lookThroughEtfOptions = false;

  PortfolioLookThroughReport get _activeReport {
    if (!_includeOptions && widget.exOptionsReport != null) {
      return widget.exOptionsReport!;
    }
    if (_includeOptions &&
        _lookThroughEtfOptions &&
        widget.etfOptionsLookThroughReport != null) {
      return widget.etfOptionsLookThroughReport!;
    }
    return widget.report;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = NumberFormat.simpleCurrency(decimalDigits: 0);
    final report = _activeReport;
    final showBalances = widget.showBalances;
    final hasFilterToggles = widget.exOptionsReport != null ||
        widget.etfOptionsLookThroughReport != null;

    if (report.isEmpty && !hasFilterToggles) {
      return AnalyticsStyleCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(theme, colors, report, showBadge: false),
            const SizedBox(height: 10),
            Text(
              'No equity, ETF, or option delta positions available to '
              'decompose yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final topRows =
        report.underlyings.where((r) => !r.isResidualBucket).take(4).toList();
    final top = report.topUnderlying;
    final overlap = report.topOverlapPair;

    final topSummary = top != null
        ? '${top.symbol} ${top.effectiveWeightPercent.toStringAsFixed(1)}%'
        : '—';
    final freshnessLabel = _freshnessLabel(report.overallFreshness);
    final semanticsBuffer = StringBuffer()
      ..write('ETF Look-Through X-Ray. ')
      ..write('Top underlying $topSummary. ');
    if (showBalances) {
      semanticsBuffer.write(
        'Gross analyzed exposure ${currency.format(report.totalGrossExposure)}. ',
      );
    } else {
      semanticsBuffer.write('Dollar exposures hidden. ');
    }
    if (overlap != null) {
      semanticsBuffer.write(
        'Top ETF overlap ${overlap.leftSymbol} and ${overlap.rightSymbol} '
        '${overlap.weightedOverlapPercent.toStringAsFixed(1)} percent. ',
      );
    }
    semanticsBuffer.write('Snapshot data status $freshnessLabel.');

    return Semantics(
      button: true,
      label: semanticsBuffer.toString(),
      excludeSemantics: true,
      child: AnalyticsStyleCard(
        onTap: widget.onTap ??
            () => PortfolioLookThroughSheet.show(
                  context,
                  report: widget.report,
                  exOptionsReport: widget.exOptionsReport,
                  etfOptionsLookThroughReport:
                      widget.etfOptionsLookThroughReport,
                  initialIncludeOptions: _includeOptions,
                  initialLookThroughEtfOptions: _lookThroughEtfOptions,
                  onIncludeOptionsChanged: (val) {
                    if (mounted) setState(() => _includeOptions = val);
                  },
                  onLookThroughEtfOptionsChanged: (val) {
                    if (mounted) setState(() => _lookThroughEtfOptions = val);
                  },
                  onOpenSymbol: widget.onOpenSymbol,
                  onFetchMissingSpots: widget.onFetchMissingSpots,
                  showBalances: showBalances,
                ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(theme, colors, report, showBadge: !report.isEmpty),
            if (hasFilterToggles) ...[
              const SizedBox(height: 10),
              _buildFilterChips(theme, colors),
            ],
            const SizedBox(height: 12),
            if (report.isEmpty)
              Text(
                'No positions match the current filter.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _metricPill(
                    theme,
                    colors,
                    label: 'Gross Basis',
                    value: showBalances
                        ? currency.format(report.totalGrossExposure)
                        : '••••',
                  ),
                  _metricPill(
                    theme,
                    colors,
                    label: 'Top Weight',
                    value: topSummary,
                  ),
                  if (report.includedAccountsCount > 1)
                    _metricPill(
                      theme,
                      colors,
                      label: 'Accounts',
                      value: '${report.includedAccountsCount}',
                    ),
                ],
              ),
              if (overlap != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.layers_rounded,
                        size: 16,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Overlap: ${overlap.leftSymbol} ↔ '
                          '${overlap.rightSymbol} '
                          '(${overlap.weightedOverlapPercent.toStringAsFixed(1)}% '
                          'shared)',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _channelLegend(theme, colors, report),
              const SizedBox(height: 8),
              ...topRows.map(
                (row) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _UnderlyingBarRow(
                    row: row,
                    maxAbsWeight: topRows.first.effectiveWeightPercent
                        .abs()
                        .clamp(1.0, 100.0),
                    showBalances: showBalances,
                    currency: currency,
                  ),
                ),
              ),
              if (report.unmappedEtfs.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Unmapped ETF fallback: ${report.unmappedEtfs.join(', ')}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _provenanceLine(report),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChips(ThemeData theme, ColorScheme colors) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (widget.exOptionsReport != null)
          FilterChip(
            label: Text(_includeOptions ? 'Options Δ On' : 'Ex-Options'),
            selected: _includeOptions,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (selected) {
              setState(() => _includeOptions = selected);
            },
          ),
        if (_includeOptions && widget.etfOptionsLookThroughReport != null)
          FilterChip(
            label: const Text('Look through ETF Δ'),
            selected: _lookThroughEtfOptions,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onSelected: (selected) {
              setState(() => _lookThroughEtfOptions = selected);
            },
          ),
      ],
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    ColorScheme colors,
    PortfolioLookThroughReport report, {
    required bool showBadge,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.grain_rounded,
          size: 20,
          color: colors.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ETF Look-Through X-Ray',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Single-name & sector exposure',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (showBadge) ...[
          const SizedBox(width: 6),
          _freshnessBadge(theme, colors, report.overallFreshness),
        ],
      ],
    );
  }

  Widget _metricPill(
    ThemeData theme,
    ColorScheme colors, {
    required String label,
    required String value,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _channelLegend(
    ThemeData theme,
    ColorScheme colors,
    PortfolioLookThroughReport report,
  ) {
    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: [
        _legendDot(theme, colors.primary, 'Direct'),
        _legendDot(theme, colors.tertiary, 'ETF'),
        if (report.hasOptionExposure)
          _legendDot(theme, _optionChannelColor(theme), 'Options Δ'),
      ],
    );
  }

  Widget _legendDot(ThemeData theme, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _freshnessBadge(
    ThemeData theme,
    ColorScheme colors,
    SnapshotFreshness freshness,
  ) {
    final (bg, fg, icon) = switch (freshness) {
      SnapshotFreshness.fresh => (
          colors.primaryContainer.withValues(alpha: 0.7),
          colors.onPrimaryContainer,
          Icons.verified_outlined,
        ),
      SnapshotFreshness.aging => (
          Colors.amber.withValues(alpha: 0.2),
          Colors.amber.shade900,
          Icons.schedule_rounded,
        ),
      SnapshotFreshness.stale => (
          colors.errorContainer,
          colors.onErrorContainer,
          Icons.warning_amber_rounded,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 3),
          Text(
            _freshnessLabel(freshness),
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  String _provenanceLine(PortfolioLookThroughReport report) {
    if (report.oldestSnapshotDate == null) {
      return 'On-device direct & option exposure only';
    }
    final df = DateFormat('MMM d, y');
    final dateText = df.format(report.oldestSnapshotDate!);
    final mappedCount = report.heldMappedEtfs.length;
    return '$mappedCount ETF snapshot${mappedCount == 1 ? '' : 's'} · '
        'as of $dateText';
  }

  static String _freshnessLabel(SnapshotFreshness freshness) {
    return switch (freshness) {
      SnapshotFreshness.fresh => 'Fresh',
      SnapshotFreshness.aging => 'Aging',
      SnapshotFreshness.stale => 'Stale',
    };
  }
}

class _UnderlyingBarRow extends StatelessWidget {
  final UnderlyingLookThroughRow row;
  final double maxAbsWeight;
  final bool showBalances;
  final NumberFormat currency;

  const _UnderlyingBarRow({
    required this.row,
    required this.maxAbsWeight,
    required this.showBalances,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final absDirect = row.directDollars.abs();
    final absEtf = row.etfDollars.abs();
    final absOpt = row.optionDeltaDollars.abs();
    final sumAbs = (absDirect + absEtf + absOpt).clamp(0.001, double.infinity);
    final fillRatio =
        (row.effectiveWeightPercent.abs() / maxAbsWeight).clamp(0.04, 1.0);

    final directFrac = absDirect / sumAbs;
    final etfFrac = absEtf / sumAbs;
    final optFrac = absOpt / sumAbs;

    final pctText = '${row.effectiveWeightPercent.toStringAsFixed(1)}%';
    final dollarText =
        showBalances ? currency.format(row.totalDollarExposure) : '••••';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 5,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    row.symbol,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (row.isHighConcentration)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'High',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onErrorContainer,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (row.isOverlapping)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '${row.sources.length} src',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '$pctText · $dollarText',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        LayoutBuilder(
          builder: (context, constraints) {
            final barWidth = constraints.maxWidth * fillRatio;
            return Container(
              height: 7,
              width: constraints.maxWidth,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
              ),
              alignment: Alignment.centerLeft,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  width: barWidth,
                  height: 7,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (directFrac > 0.001)
                        Expanded(
                          flex: (directFrac * 1000).round().clamp(1, 1000),
                          child: ColoredBox(color: colors.primary),
                        ),
                      if (etfFrac > 0.001)
                        Expanded(
                          flex: (etfFrac * 1000).round().clamp(1, 1000),
                          child: ColoredBox(color: colors.tertiary),
                        ),
                      if (optFrac > 0.001)
                        Expanded(
                          flex: (optFrac * 1000).round().clamp(1, 1000),
                          child: ColoredBox(color: _optionChannelColor(theme)),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Interactive tabbed detail sheet for Underlyings, Sectors, and ETF Overlap.
class PortfolioLookThroughSheet extends StatefulWidget {
  final PortfolioLookThroughReport report;
  final PortfolioLookThroughReport? exOptionsReport;
  final PortfolioLookThroughReport? etfOptionsLookThroughReport;
  final bool initialIncludeOptions;
  final bool initialLookThroughEtfOptions;
  final ValueChanged<bool>? onIncludeOptionsChanged;
  final ValueChanged<bool>? onLookThroughEtfOptionsChanged;
  final ValueChanged<String>? onOpenSymbol;
  final Future<void> Function(List<String> symbols)? onFetchMissingSpots;
  final bool showBalances;

  const PortfolioLookThroughSheet({
    super.key,
    required this.report,
    this.exOptionsReport,
    this.etfOptionsLookThroughReport,
    this.initialIncludeOptions = true,
    this.initialLookThroughEtfOptions = false,
    this.onIncludeOptionsChanged,
    this.onLookThroughEtfOptionsChanged,
    this.onOpenSymbol,
    this.onFetchMissingSpots,
    this.showBalances = false,
  });

  static Future<void> show(
    BuildContext context, {
    required PortfolioLookThroughReport report,
    PortfolioLookThroughReport? exOptionsReport,
    PortfolioLookThroughReport? etfOptionsLookThroughReport,
    bool initialIncludeOptions = true,
    bool initialLookThroughEtfOptions = false,
    ValueChanged<bool>? onIncludeOptionsChanged,
    ValueChanged<bool>? onLookThroughEtfOptionsChanged,
    ValueChanged<String>? onOpenSymbol,
    Future<void> Function(List<String> symbols)? onFetchMissingSpots,
    bool showBalances = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: PortfolioLookThroughSheet(
          report: report,
          exOptionsReport: exOptionsReport,
          etfOptionsLookThroughReport: etfOptionsLookThroughReport,
          initialIncludeOptions: initialIncludeOptions,
          initialLookThroughEtfOptions: initialLookThroughEtfOptions,
          onIncludeOptionsChanged: onIncludeOptionsChanged,
          onLookThroughEtfOptionsChanged: onLookThroughEtfOptionsChanged,
          onOpenSymbol: onOpenSymbol,
          onFetchMissingSpots: onFetchMissingSpots,
          showBalances: showBalances,
        ),
      ),
    );
  }

  @override
  State<PortfolioLookThroughSheet> createState() =>
      _PortfolioLookThroughSheetState();
}

class _PortfolioLookThroughSheetState extends State<PortfolioLookThroughSheet> {
  late bool _includeOptions;
  late bool _lookThroughEtfOptions;

  @override
  void initState() {
    super.initState();
    _includeOptions = widget.initialIncludeOptions;
    _lookThroughEtfOptions = widget.initialLookThroughEtfOptions;
    final missing = widget.report.missingSpotSymbols;
    if (missing.isNotEmpty && widget.onFetchMissingSpots != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onFetchMissingSpots?.call(missing);
      });
    }
  }

  PortfolioLookThroughReport get _activeReport {
    if (!_includeOptions && widget.exOptionsReport != null) {
      return widget.exOptionsReport!;
    }
    if (_includeOptions &&
        _lookThroughEtfOptions &&
        widget.etfOptionsLookThroughReport != null) {
      return widget.etfOptionsLookThroughReport!;
    }
    return widget.report;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = NumberFormat.simpleCurrency(decimalDigits: 0);
    final report = _activeReport;
    final hasToggles = widget.exOptionsReport != null ||
        widget.etfOptionsLookThroughReport != null;

    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Portfolio Look-Through X-Ray',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  PortfolioLookThroughService.disclaimer,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (hasToggles) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (widget.exOptionsReport != null)
                        FilterChip(
                          label: Text(
                            _includeOptions ? 'Options Δ On' : 'Ex-Options',
                          ),
                          selected: _includeOptions,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onSelected: (selected) {
                            setState(() => _includeOptions = selected);
                            widget.onIncludeOptionsChanged?.call(selected);
                          },
                        ),
                      if (_includeOptions &&
                          widget.etfOptionsLookThroughReport != null)
                        FilterChip(
                          label: const Text('Look through ETF Δ'),
                          selected: _lookThroughEtfOptions,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onSelected: (selected) {
                            setState(() => _lookThroughEtfOptions = selected);
                            widget.onLookThroughEtfOptionsChanged
                                ?.call(selected);
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(text: 'Underlyings'),
              Tab(text: 'Sectors'),
              Tab(text: 'Overlap'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildUnderlyingsTab(theme, colors, currency, report),
                _buildSectorsTab(theme, colors, currency, report),
                _buildOverlapTab(theme, colors, report),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnderlyingsTab(
    ThemeData theme,
    ColorScheme colors,
    NumberFormat currency,
    PortfolioLookThroughReport report,
  ) {
    final rows = report.underlyings;
    if (rows.isEmpty) {
      return const Center(child: Text('No underlying exposures found.'));
    }
    final maxAbs = rows.first.effectiveWeightPercent.abs().clamp(1.0, 100.0);
    final showAccount = report.includedAccountsCount > 1;

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const Divider(height: 18),
      itemBuilder: (context, index) {
        final row = rows[index];
        final sourceText = row.sources.map((s) {
          final amt = widget.showBalances
              ? ' ${currency.format(s.dollarExposure)}'
              : '';
          final acct = (showAccount && s.accountLabel != null)
              ? ' (${s.accountLabel})'
              : '';
          return '${s.sourceSymbol}$acct$amt';
        }).join(' · ');
        final semanticsLabel = widget.showBalances
            ? '${row.symbol}, ${row.effectiveWeightPercent.toStringAsFixed(1)} '
                'percent, ${currency.format(row.totalDollarExposure)}. '
                'Sector ${row.sector}. Sources: $sourceText.'
            : '${row.symbol}, ${row.effectiveWeightPercent.toStringAsFixed(1)} '
                'percent, balance hidden. Sector ${row.sector}.';

        final canOpen = widget.onOpenSymbol != null && !row.isResidualBucket;
        final rowContent = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _UnderlyingBarRow(
              row: row,
              maxAbsWeight: maxAbs,
              showBalances: widget.showBalances,
              currency: currency,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${row.sector}'
                    '${row.isUnmappedEtf ? ' · Unmapped ETF' : ''}'
                    ' · $sourceText',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (canOpen) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ],
            ),
          ],
        );

        return Semantics(
          label: semanticsLabel,
          button: canOpen,
          excludeSemantics: true,
          child: canOpen
              ? InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onOpenSymbol!(row.symbol),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: rowContent,
                  ),
                )
              : rowContent,
        );
      },
    );
  }

  Widget _buildSectorsTab(
    ThemeData theme,
    ColorScheme colors,
    NumberFormat currency,
    PortfolioLookThroughReport report,
  ) {
    final rows = report.sectors;
    if (rows.isEmpty) {
      return const Center(child: Text('No sector exposure data found.'));
    }
    final maxAbs = rows.first.weightPercent.abs().clamp(1.0, 100.0);

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final row = rows[index];
        final frac = (row.weightPercent.abs() / maxAbs).clamp(0.04, 1.0);
        final amtText =
            widget.showBalances ? currency.format(row.dollarExposure) : '••••';
        return Semantics(
          label: widget.showBalances
              ? '${row.sector}: ${row.weightPercent.toStringAsFixed(1)} '
                  'percent, $amtText.'
              : '${row.sector}: ${row.weightPercent.toStringAsFixed(1)} '
                  'percent, balance hidden.',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row.sector,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${row.weightPercent.toStringAsFixed(1)}% · $amtText',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: frac,
                  minHeight: 7,
                  backgroundColor: colors.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation<Color>(colors.tertiary),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOverlapTab(
    ThemeData theme,
    ColorScheme colors,
    PortfolioLookThroughReport report,
  ) {
    final df = DateFormat('MMM d, y');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (report.overlapPairs.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Hold two or more mapped ETFs to measure pairwise constituent '
              'overlap.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else ...[
          Text(
            'Pairwise ETF Overlap',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ...report.overlapPairs.map(
            (pair) => Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${pair.leftSymbol} ↔ ${pair.rightSymbol}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          '${pair.weightedOverlapPercent.toStringAsFixed(1)}%',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Top shared: ${pair.sharedHoldings.take(6).join(', ')}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Constituent Snapshot Provenance',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (report.usedSnapshots.isEmpty)
          Text(
            'No bundled ETF snapshots used in this portfolio.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          ...report.usedSnapshots.map(
            (snap) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${snap.symbol} · ${snap.source}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${df.format(snap.asOfDate)} '
                    '(${(snap.coverageRatio * 100).round()}% cov.)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (report.optionsPriceBackfilledCount > 0) ...[
          const SizedBox(height: 8),
          Text(
            '${report.optionsPriceBackfilledCount} option position${report.optionsPriceBackfilledCount == 1 ? '' : 's'} '
            'backfilled spot price from equity holdings.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        if (report.optionsSkippedCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            _skippedSummary(report),
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  String _skippedSummary(PortfolioLookThroughReport report) {
    final reasons = <String>[];
    if (report.optionsSkippedMissingDelta > 0) {
      reasons.add('${report.optionsSkippedMissingDelta} missing delta');
    }
    if (report.optionsSkippedMissingSpot > 0) {
      reasons.add('${report.optionsSkippedMissingSpot} missing spot');
    }
    final detail = reasons.isNotEmpty ? ' (${reasons.join(', ')})' : '';
    return '${report.optionsSkippedCount} option position${report.optionsSkippedCount == 1 ? '' : 's'} omitted from '
        'delta-adjusted totals$detail.';
  }
}
