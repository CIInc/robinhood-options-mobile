import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:robinhood_options_mobile/model/portfolio_alert.dart';
import 'package:robinhood_options_mobile/model/portfolio_brief_models.dart';
import 'package:robinhood_options_mobile/services/portfolio_brief_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';

String _formatSignedCurrency(double value, NumberFormat currency) {
  final absText = currency.format(value.abs());
  if (value > 0.005) return '+$absText';
  if (value < -0.005) return '-$absText';
  return absText;
}

String _formatCatalystTitle(BriefCatalystItem item) {
  final sym = item.symbol.trim().toUpperCase();
  final raw = item.title.trim();
  if (sym.isNotEmpty && raw.toUpperCase().startsWith('$sym ')) {
    return '$sym · ${raw.substring(sym.length).trim()}';
  }
  return '$sym · $raw';
}

/// Responsive (320px-safe) card presenting the Portfolio-Scoped Morning &
/// Weekly Intelligence Brief strictly assembled on-device.
class PortfolioBriefCard extends StatefulWidget {
  final PortfolioBriefReport morningReport;
  final PortfolioBriefReport weeklyReport;

  /// Fails closed to `false` so callers must explicitly opt in to showing
  /// unmasked dollar changes.
  final bool showBalances;

  /// Optional opt-in AI narrative generator receiving ONLY the anonymized
  /// prompt produced by [PortfolioBriefService.buildAnonymizedPrompt].
  final Future<String?> Function(String anonymizedPrompt)? onGenerateAiSummary;

  /// Optional callback invoked when the user taps a mover or catalyst row
  /// inside the sheet (e.g. to open `InstrumentWidget`).
  final ValueChanged<String>? onOpenSymbol;

  /// Optional callback invoked when the user taps an Action Center alert row
  /// inside the sheet.
  final ValueChanged<PortfolioAlert>? onAlertTap;

  const PortfolioBriefCard({
    super.key,
    required this.morningReport,
    required this.weeklyReport,
    this.showBalances = false,
    this.onGenerateAiSummary,
    this.onOpenSymbol,
    this.onAlertTap,
  });

  @override
  State<PortfolioBriefCard> createState() => _PortfolioBriefCardState();
}

class _PortfolioBriefCardState extends State<PortfolioBriefCard> {
  PortfolioBriefCadence _cadence = PortfolioBriefCadence.morning;
  final Map<PortfolioBriefCadence, String> _cachedSummaries = {};

  @override
  void initState() {
    super.initState();
    _loadPersistedSummaries();
  }

  static String _summaryPrefKey(PortfolioBriefCadence cadence) {
    final now = DateTime.now().toUtc();
    final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    return 'brief_ai_summary::${cadence.name}::$day';
  }

  Future<void> _loadPersistedSummaries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final loaded = <PortfolioBriefCadence, String>{};
      for (final c in PortfolioBriefCadence.values) {
        final v = prefs.getString(_summaryPrefKey(c));
        if (v != null && v.trim().isNotEmpty) {
          loaded[c] = v.trim();
        }
      }
      if (!mounted || loaded.isEmpty) return;
      setState(() => _cachedSummaries.addAll(loaded));
    } catch (_) {}
  }

  Future<void> _persistSummary(
    PortfolioBriefCadence cadence,
    String summary,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_summaryPrefKey(cadence), summary);
    } catch (_) {}
  }

  PortfolioBriefReport get _activeReport =>
      _cadence == PortfolioBriefCadence.morning
          ? widget.morningReport
          : widget.weeklyReport;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final report = _activeReport;

    final scopeText = report.watchedSymbols.isNotEmpty
        ? '${report.heldSymbols.length} held · '
            '${report.watchedSymbols.length} watched'
        : '${report.heldSymbols.length} held';

    final topMover = report.movers.isNotEmpty ? report.movers.first : null;
    final topMoverText = topMover != null
        ? '${topMover.symbol} '
            '${topMover.changePercent >= 0 ? '+' : ''}'
            '${topMover.changePercent.toStringAsFixed(1)}%'
        : 'None';

    final semanticsLabel =
        'Portfolio ${report.cadence.label} Intelligence Brief. '
        '$scopeText. '
        '${report.movers.length} movers, ${report.catalysts.length} catalysts, '
        '${report.filings.length} filings, ${report.alerts.length} alerts. '
        '${widget.showBalances ? '' : 'Dollar figures hidden. '}'
        'Freshness: ${report.overallFreshness.label}.';

    void openSheet() => PortfolioBriefSheet.show(
          context,
          morningReport: widget.morningReport,
          weeklyReport: widget.weeklyReport,
          initialCadence: _cadence,
          cachedSummaries: _cachedSummaries,
          showBalances: widget.showBalances,
          onCadenceChanged: (next) {
            if (mounted) setState(() => _cadence = next);
          },
          onSummaryGenerated: (cadence, summary) {
            if (mounted) setState(() => _cachedSummaries[cadence] = summary);
            _persistSummary(cadence, summary);
          },
          onGenerateAiSummary: widget.onGenerateAiSummary,
          onOpenSymbol: widget.onOpenSymbol,
          onAlertTap: widget.onAlertTap,
        );

    return AnalyticsStyleCard(
      onTap: openSheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: semanticsLabel,
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.wb_sunny_outlined,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Intelligence Brief',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '$scopeText · on-device',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                _freshnessChip(theme, colors, report.overallFreshness),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Kept outside excludeSemantics so screen readers can focus and
          // activate Morning / Weekly independently.
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('Morning'),
                selected: _cadence == PortfolioBriefCadence.morning,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (_) =>
                    setState(() => _cadence = PortfolioBriefCadence.morning),
              ),
              ChoiceChip(
                label: const Text('Weekly'),
                selected: _cadence == PortfolioBriefCadence.weekly,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (_) =>
                    setState(() => _cadence = PortfolioBriefCadence.weekly),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (report.isEmpty)
            Text(
              'No portfolio movers, catalysts, filings, or alerts in this '
              '${report.cadence.label.toLowerCase()} window yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _countPill(theme, colors, 'Movers', '${report.movers.length}'),
                _countPill(
                  theme,
                  colors,
                  'Catalysts',
                  '${report.catalysts.length}',
                ),
                _countPill(
                  theme,
                  colors,
                  'Filings',
                  '${report.filings.length}',
                ),
                _countPill(theme, colors, 'Alerts', '${report.alerts.length}'),
              ],
            ),
            const SizedBox(height: 10),
            if (topMover != null)
              _previewRow(
                theme,
                colors,
                Icons.trending_up_rounded,
                'Top mover: $topMoverText',
              ),
            if (report.catalysts.isNotEmpty) ...[
              const SizedBox(height: 4),
              _previewRow(
                theme,
                colors,
                Icons.event_outlined,
                '${_formatCatalystTitle(report.catalysts.first)} '
                '(${report.catalysts.first.daysAway}d)',
              ),
            ],
            if (report.alerts.isNotEmpty) ...[
              const SizedBox(height: 4),
              _previewRow(
                theme,
                colors,
                Icons.bolt_rounded,
                report.alerts.first.title,
              ),
            ],
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tap for full brief & provenance',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _countPill(
    ThemeData theme,
    ColorScheme colors,
    String label,
    String value,
  ) {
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

  Widget _previewRow(
    ThemeData theme,
    ColorScheme colors,
    IconData icon,
    String text,
  ) {
    return Row(
      children: [
        Icon(icon, size: 14, color: colors.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _freshnessChip(
    ThemeData theme,
    ColorScheme colors,
    BriefDataFreshness freshness,
  ) {
    final (bg, fg) = switch (freshness) {
      BriefDataFreshness.fresh => (
          colors.primaryContainer.withValues(alpha: 0.7),
          colors.onPrimaryContainer,
        ),
      BriefDataFreshness.aging => (
          Colors.amber.withValues(alpha: 0.2),
          Colors.amber.shade900,
        ),
      BriefDataFreshness.stale => (
          colors.errorContainer,
          colors.onErrorContainer,
        ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        freshness.label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Full scannable brief sheet with per-section provenance, tappable rows, and
/// opt-in AI summary cached per cadence.
class PortfolioBriefSheet extends StatefulWidget {
  final PortfolioBriefReport morningReport;
  final PortfolioBriefReport weeklyReport;
  final PortfolioBriefCadence initialCadence;
  final Map<PortfolioBriefCadence, String> cachedSummaries;
  final ValueChanged<PortfolioBriefCadence>? onCadenceChanged;
  final void Function(PortfolioBriefCadence cadence, String summary)?
      onSummaryGenerated;
  final bool showBalances;
  final Future<String?> Function(String anonymizedPrompt)? onGenerateAiSummary;
  final ValueChanged<String>? onOpenSymbol;
  final ValueChanged<PortfolioAlert>? onAlertTap;

  const PortfolioBriefSheet({
    super.key,
    required this.morningReport,
    required this.weeklyReport,
    this.initialCadence = PortfolioBriefCadence.morning,
    this.cachedSummaries = const {},
    this.onCadenceChanged,
    this.onSummaryGenerated,
    this.showBalances = false,
    this.onGenerateAiSummary,
    this.onOpenSymbol,
    this.onAlertTap,
  });

  static Future<void> show(
    BuildContext context, {
    required PortfolioBriefReport morningReport,
    required PortfolioBriefReport weeklyReport,
    PortfolioBriefCadence initialCadence = PortfolioBriefCadence.morning,
    Map<PortfolioBriefCadence, String> cachedSummaries = const {},
    ValueChanged<PortfolioBriefCadence>? onCadenceChanged,
    void Function(PortfolioBriefCadence cadence, String summary)?
        onSummaryGenerated,
    bool showBalances = false,
    Future<String?> Function(String anonymizedPrompt)? onGenerateAiSummary,
    ValueChanged<String>? onOpenSymbol,
    ValueChanged<PortfolioAlert>? onAlertTap,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: PortfolioBriefSheet(
          morningReport: morningReport,
          weeklyReport: weeklyReport,
          initialCadence: initialCadence,
          cachedSummaries: cachedSummaries,
          onCadenceChanged: onCadenceChanged,
          onSummaryGenerated: onSummaryGenerated,
          showBalances: showBalances,
          onGenerateAiSummary: onGenerateAiSummary,
          onOpenSymbol: onOpenSymbol,
          onAlertTap: onAlertTap,
        ),
      ),
    );
  }

  @override
  State<PortfolioBriefSheet> createState() => _PortfolioBriefSheetState();
}

class _PortfolioBriefSheetState extends State<PortfolioBriefSheet> {
  static const String _morningDigestPref = 'brief_digest_morning_enabled';
  static const String _weeklyDigestPref = 'brief_digest_weekly_enabled';

  late PortfolioBriefCadence _cadence;
  late Map<PortfolioBriefCadence, String> _summaries;
  String? _aiError;
  bool _isGenerating = false;
  bool _digestEnabled = false;

  @override
  void initState() {
    super.initState();
    _cadence = widget.initialCadence;
    _summaries = Map<PortfolioBriefCadence, String>.from(
      widget.cachedSummaries,
    );
    _loadDigestPref();
  }

  Future<void> _loadDigestPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _cadence == PortfolioBriefCadence.morning
          ? _morningDigestPref
          : _weeklyDigestPref;
      final enabled = prefs.getBool(key) ?? false;
      if (!mounted) return;
      setState(() => _digestEnabled = enabled);
    } catch (_) {}
  }

  Future<void> _toggleDigest(bool value) async {
    setState(() => _digestEnabled = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _cadence == PortfolioBriefCadence.morning
          ? _morningDigestPref
          : _weeklyDigestPref;
      await prefs.setBool(key, value);
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            value
                ? '${_cadence.label} brief digest preference enabled.'
                : '${_cadence.label} brief digest preference turned off.',
          ),
        ),
      );
  }

  PortfolioBriefReport get _report => _cadence == PortfolioBriefCadence.morning
      ? widget.morningReport
      : widget.weeklyReport;

  Future<void> _generateSummary() async {
    final handler = widget.onGenerateAiSummary;
    if (handler == null || _isGenerating) return;
    final targetCadence = _cadence;
    setState(() {
      _isGenerating = true;
      _aiError = null;
    });
    try {
      final prompt = PortfolioBriefService.buildAnonymizedPrompt(_report);
      final result = await handler(prompt);
      if (!mounted) return;
      if (result == null || result.trim().isEmpty) {
        setState(() => _aiError = 'Summary unavailable right now. Try again.');
        return;
      }
      setState(() => _summaries[targetCadence] = result.trim());
      widget.onSummaryGenerated?.call(targetCadence, result.trim());
    } catch (_) {
      if (!mounted) return;
      setState(() => _aiError = 'Could not generate AI summary right now.');
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final currency = NumberFormat.simpleCurrency(decimalDigits: 0);
    final report = _report;
    final currentSummary = _summaries[_cadence];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          '${report.cadence.label} Intelligence Brief',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          PortfolioBriefService.disclaimer,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Morning'),
              selected: _cadence == PortfolioBriefCadence.morning,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                setState(() {
                  _cadence = PortfolioBriefCadence.morning;
                  _aiError = null;
                });
                _loadDigestPref();
                widget.onCadenceChanged?.call(_cadence);
              },
            ),
            ChoiceChip(
              label: const Text('Weekly'),
              selected: _cadence == PortfolioBriefCadence.weekly,
              visualDensity: VisualDensity.compact,
              onSelected: (_) {
                setState(() {
                  _cadence = PortfolioBriefCadence.weekly;
                  _aiError = null;
                });
                _loadDigestPref();
                widget.onCadenceChanged?.call(_cadence);
              },
            ),
            FilterChip(
              avatar: Icon(
                _digestEnabled
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
                size: 16,
              ),
              label: Text(
                _digestEnabled
                    ? '${_cadence.label} digest on'
                    : '${_cadence.label} digest',
              ),
              selected: _digestEnabled,
              visualDensity: VisualDensity.compact,
              onSelected: _toggleDigest,
            ),
          ],
        ),
        if (widget.onGenerateAiSummary != null && !report.isEmpty) ...[
          const SizedBox(height: 12),
          Card(
            elevation: 0,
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
                      Icon(Icons.auto_awesome, size: 16, color: colors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Opt-in AI Summary',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Anonymized signals only — no dollar balances, account '
                    'numbers, or broker IDs sent.',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_isGenerating)
                    const LinearProgressIndicator()
                  else if (currentSummary != null &&
                      currentSummary.isNotEmpty) ...[
                    Text(currentSummary, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: currentSummary),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              const SnackBar(
                                duration: Duration(seconds: 2),
                                content:
                                    Text('AI summary copied to clipboard.'),
                              ),
                            );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy Summary'),
                      ),
                    ),
                  ] else ...[
                    if (_aiError != null) ...[
                      Text(
                        _aiError!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.error,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    OutlinedButton.icon(
                      onPressed: _generateSummary,
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Generate AI Summary'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        _sectionHeader(theme, colors, 'Movers', report.moversMeta),
        if (report.movers.isEmpty)
          _emptyNote(theme, colors, 'No held equity movers available.')
        else
          ...report.movers.map((m) {
            final sign = m.changePercent >= 0 ? '+' : '';
            final pct = '$sign${m.changePercent.toStringAsFixed(2)}%';
            final dollar = widget.showBalances && m.dollarChange != null
                ? ' · ${_formatSignedCurrency(m.dollarChange!, currency)}'
                : (widget.showBalances ? '' : ' · ••••');
            final canOpen = widget.onOpenSymbol != null;
            final row = Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      m.symbol,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '$pct$dollar',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: m.changePercent >= 0
                          ? Colors.green.shade400
                          : colors.error,
                      fontWeight: FontWeight.w600,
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
            );
            return canOpen
                ? InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => widget.onOpenSymbol!(m.symbol),
                    child: row,
                  )
                : row;
          }),
        const SizedBox(height: 16),
        _sectionHeader(
            theme, colors, 'Upcoming Catalysts', report.catalystsMeta),
        if (report.catalysts.isEmpty)
          _emptyNote(
            theme,
            colors,
            'No upcoming catalysts in the next '
            '${report.cadence.catalystHorizonDays} days.',
          )
        else
          ...report.catalysts.map((c) {
            final isTicker = c.symbol.isNotEmpty &&
                c.symbol != 'MACRO' &&
                c.symbol != 'FOMC' &&
                c.symbol != 'CPI';
            final canOpen = widget.onOpenSymbol != null && isTicker;
            final row = Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _formatCatalystTitle(c),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: c.isHighPriority
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${c.daysAway}d',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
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
            );
            return canOpen
                ? InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => widget.onOpenSymbol!(c.symbol),
                    child: row,
                  )
                : row;
          }),
        const SizedBox(height: 16),
        _sectionHeader(
            theme, colors, 'Filings & Disclosures', report.filingsMeta),
        if (report.filings.isEmpty)
          _emptyNote(
            theme,
            colors,
            'No scoped Form 4, 8-K, or Congress filings in the last '
            '${report.cadence.filingLookbackDays} days.',
          )
        else
          ...report.filings.map(
            (f) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${f.symbol} · ${f.source} — ${f.summary}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        const SizedBox(height: 16),
        _sectionHeader(
            theme, colors, 'Action Center Alerts', report.alertsMeta),
        if (report.alerts.isEmpty)
          _emptyNote(theme, colors, 'No active scoped alerts.'),
        ...report.alerts.map((a) {
          final canOpen = widget.onAlertTap != null;
          final row = Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(
                  Icons.circle,
                  size: 8,
                  color: a.severity.color(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(a.title, style: theme.textTheme.bodySmall),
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
          );
          return canOpen
              ? InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onAlertTap!(a),
                  child: row,
                )
              : row;
        }),
      ],
    );
  }

  Widget _sectionHeader(
    ThemeData theme,
    ColorScheme colors,
    String title,
    BriefSectionMeta meta,
  ) {
    final df = DateFormat('MMM d, h:mm a');
    final asOfText =
        meta.asOf != null ? df.format(meta.asOf!.toLocal()) : 'No data';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${meta.source} · $asOfText · ${meta.freshness.label}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyNote(ThemeData theme, ColorScheme colors, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }
}
