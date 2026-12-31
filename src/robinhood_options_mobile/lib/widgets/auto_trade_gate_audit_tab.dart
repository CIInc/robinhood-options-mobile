import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';

/// Full-tab audit view embedded inside the `Skipped` tab of
/// `AutomatedTradingApprovalsWidget` ("Auto-Trade Audit Log").
class AutoTradeGateAuditTab extends StatefulWidget {
  final List<AutoTradeGateDecision> decisions;
  final List<AutoTradeGateDecision>? sampleDecisions;
  final bool useSampleDataWhenEmpty;
  final bool? paperModeFilter;
  final String initialSymbolFilter;
  final String searchHint;
  final Future<void> Function()? onClear;
  final Future<void> Function()? onRefresh;
  final void Function(AutoTradeGateCategory category)? onAdjustGate;

  const AutoTradeGateAuditTab({
    super.key,
    required this.decisions,
    this.sampleDecisions,
    this.useSampleDataWhenEmpty = false,
    this.paperModeFilter,
    this.initialSymbolFilter = '',
    this.searchHint = 'Filter by symbol (e.g. NVDA, CYCLE)',
    this.onClear,
    this.onRefresh,
    this.onAdjustGate,
  });

  @override
  State<AutoTradeGateAuditTab> createState() => _AutoTradeGateAuditTabState();
}

enum _AuditScopeFilter {
  all('All'),
  symbols('Symbols'),
  cycle('Cycle');

  final String label;
  const _AuditScopeFilter(this.label);
}

class _AutoTradeGateAuditTabState extends State<AutoTradeGateAuditTab> {
  AutoTradeAuditWindow _window = AutoTradeAuditWindow.last7d;
  AutoTradeGateCategory? _selectedCategory;
  _AuditScopeFilter _scopeFilter = _AuditScopeFilter.all;
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: widget.initialSymbolFilter.trim().toUpperCase(),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<AutoTradeGateDecision> get _effectiveDecisions {
    if (widget.decisions.isNotEmpty) return widget.decisions;
    if (widget.useSampleDataWhenEmpty) {
      return widget.sampleDecisions ??
          AutoTradeGateAuditService.demoDecisions();
    }
    return const [];
  }

  bool get _isSample =>
      widget.decisions.isEmpty && widget.useSampleDataWhenEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final scopedDecisions = _effectiveDecisions.where((d) {
      return switch (_scopeFilter) {
        _AuditScopeFilter.all => true,
        _AuditScopeFilter.symbols => d.symbol != 'CYCLE',
        _AuditScopeFilter.cycle => d.symbol == 'CYCLE',
      };
    }).toList(growable: false);
    final summary = AutoTradeGateAuditService.summarize(
      scopedDecisions,
      window: _window,
      categoryFilter: _selectedCategory,
      symbolQuery: _searchController.text,
      paperModeFilter: _isSample ? null : widget.paperModeFilter,
      isSampleData: _isSample,
    );

    final filterCategories = <AutoTradeGateCategory>[
      ...summary.blockedBreakdown.map((e) => e.key),
      if (summary.passedCount > 0) AutoTradeGateCategory.accepted,
    ];

    final summarySemantics = summary.totalEvaluated == 0
        ? "Why didn't it trade audit. No gate decisions recorded in ${_window.label}."
        : "Why didn't it trade audit. ${summary.totalEvaluated} evaluated, "
            '${summary.blockedCount} blocked, ${summary.passedCount} passed '
            'in ${_window.label}. '
            '${summary.topBlocker != null ? 'Top blocker: ${summary.topBlocker!.label}.' : ''}'
            '${summary.isSampleData ? ' Sample data.' : ''}';

    final listContent = summary.groupedDecisions.isEmpty
        ? ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 24),
              Icon(
                Icons.fact_check_outlined,
                size: 48,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                _effectiveDecisions.isEmpty
                    ? 'No Skipped Cycles Yet'
                    : 'No Matching Decisions',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _effectiveDecisions.isEmpty
                    ? 'Automated cycle skips, blackouts, and RiskGuard '
                        'rejections will appear here after the next evaluation cycle.'
                    : 'Try widening the time window or clearing the active filters.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          )
        : ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: summary.groupedDecisions.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final group = summary.groupedDecisions[index];
              return _DecisionRow(
                decision: group.latest,
                repeatCount: group.count,
                oldestTimestamp: group.oldestTimestamp,
                colorScheme: colorScheme,
              );
            },
          );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Semantics(
                          label: summarySemantics,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    "Why Didn't It Trade?",
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (summary.isSampleData)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.tertiaryContainer,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Sample',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color:
                                              colorScheme.onTertiaryContainer,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                summary.totalEvaluated == 0
                                    ? 'No cycle decisions in ${_window.label}'
                                    : '${summary.blockedCount} blocked · '
                                        '${summary.passedCount} passed · '
                                        '${summary.totalEvaluated} checked',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!_isSample &&
                          widget.onClear != null &&
                          widget.decisions.isNotEmpty)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Clear audit history',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title:
                                    const Text('Clear skipped-cycle history?'),
                                content: const Text(
                                  'This removes locally stored gate decisions '
                                  'from this device.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, true),
                                    child: const Text('Clear'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            await widget.onClear!.call();
                            if (!mounted) return;
                            setState(() => _selectedCategory = null);
                          },
                        ),
                    ],
                  ),
                  if (summary.blockedBreakdown.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _StackedGateBar(
                      breakdown: summary.blockedBreakdown,
                      totalBlocked: summary.blockedCount,
                      colorScheme: colorScheme,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...summary.blockedBreakdown.take(4).map((entry) {
                          return _GatePill(
                            label: entry.key.shortLabel,
                            count: entry.value,
                            color: _categoryColor(entry.key, colorScheme),
                          );
                        }),
                        if (widget.onAdjustGate != null &&
                            summary.topBlocker != null)
                          ActionChip(
                            key: const Key('adjust_top_gate_chip'),
                            avatar: const Icon(Icons.tune, size: 14),
                            label: Text(
                                'Adjust ${summary.topBlocker!.shortLabel}'),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onPressed: () =>
                                widget.onAdjustGate!(summary.topBlocker!),
                          ),
                      ],
                    ),
                  ] else if (summary.totalEvaluated > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      'All evaluated signals passed pre-trade entry gates.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _categoryColor(
                          AutoTradeGateCategory.accepted,
                          colorScheme,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: widget.searchHint,
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                    ),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              for (final window in AutoTradeAuditWindow.values) ...[
                ChoiceChip(
                  label: Text(window.label),
                  selected: _window == window,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _window = window),
                ),
                const SizedBox(width: 6),
              ],
              const VerticalDivider(width: 12, indent: 6, endIndent: 6),
              for (final scope in _AuditScopeFilter.values) ...[
                ChoiceChip(
                  label: Text(scope.label),
                  selected: _scopeFilter == scope,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _scopeFilter = scope),
                ),
                const SizedBox(width: 6),
              ],
              const VerticalDivider(width: 12, indent: 6, endIndent: 6),
              ChoiceChip(
                label: const Text('All Gates'),
                selected: _selectedCategory == null,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _selectedCategory = null),
              ),
              for (final cat in filterCategories) ...[
                const SizedBox(width: 6),
                FilterChip(
                  label: Text(cat.shortLabel),
                  selected: _selectedCategory == cat,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    setState(() {
                      _selectedCategory = selected ? cat : null;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        const Divider(height: 1),
        Expanded(
          child: widget.onRefresh != null
              ? RefreshIndicator(
                  onRefresh: widget.onRefresh!,
                  child: listContent,
                )
              : listContent,
        ),
      ],
    );
  }
}

class _StackedGateBar extends StatelessWidget {
  final List<MapEntry<AutoTradeGateCategory, int>> breakdown;
  final int totalBlocked;
  final ColorScheme colorScheme;

  const _StackedGateBar({
    required this.breakdown,
    required this.totalBlocked,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    if (totalBlocked <= 0 || breakdown.isEmpty) return const SizedBox.shrink();
    final top = breakdown.take(4).toList();
    final remaining =
        breakdown.skip(4).fold<int>(0, (sum, entry) => sum + entry.value);

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 8,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in top)
              Expanded(
                flex: entry.value,
                child: ColoredBox(
                  color: _categoryColor(entry.key, colorScheme),
                ),
              ),
            if (remaining > 0)
              Expanded(
                flex: remaining,
                child: ColoredBox(
                  color: colorScheme.outlineVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GatePill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _GatePill({
    required this.label,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            '$count× $label',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DecisionRow extends StatelessWidget {
  final AutoTradeGateDecision decision;
  final int repeatCount;
  final DateTime? oldestTimestamp;
  final ColorScheme colorScheme;

  const _DecisionRow({
    required this.decision,
    this.repeatCount = 1,
    this.oldestTimestamp,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _categoryColor(decision.category, colorScheme);
    final relativeTime = _formatRelativeTime(decision.timestamp);
    final oldestRelative =
        oldestTimestamp != null ? _formatRelativeTime(oldestTimestamp!) : null;
    final showSpan = repeatCount > 1 &&
        oldestRelative != null &&
        oldestRelative != relativeTime;

    return Semantics(
      label: '${repeatCount > 1 ? '$repeatCount times. ' : ''}'
          '${decision.symbol} '
          '${decision.passed ? 'passed' : 'blocked by ${decision.category.label}'}. '
          '${decision.reason}. $relativeTime.',
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: accent.withValues(alpha: 0.28),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_categoryIcon(decision.category), size: 16, color: accent),
                const SizedBox(width: 6),
                Text(
                  decision.symbol,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      decision.category.shortLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w600,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
                if (repeatCount > 1) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$repeatCount×',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSecondaryContainer,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    relativeTime,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              decision.reason,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  'Trigger: ${decision.trigger}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
                if (showSpan)
                  Text(
                    'Span: $oldestRelative – $relativeTime',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                if (decision.signalStrength != null)
                  Text(
                    'Strength: ${decision.signalStrength!.toStringAsFixed(1)}%',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Color _categoryColor(AutoTradeGateCategory category, ColorScheme colorScheme) {
  final isDark = colorScheme.brightness == Brightness.dark;
  switch (category) {
    case AutoTradeGateCategory.accepted:
      return isDark ? Colors.greenAccent.shade200 : Colors.green.shade700;
    case AutoTradeGateCategory.macroBlackout:
    case AutoTradeGateCategory.earningsBlackout:
      return isDark ? Colors.purpleAccent.shade100 : Colors.deepPurple;
    case AutoTradeGateCategory.emergencyStop:
    case AutoTradeGateCategory.riskGuard:
      return colorScheme.error;
    case AutoTradeGateCategory.quoteDeviation:
    case AutoTradeGateCategory.macroRiskOff:
      return isDark ? Colors.orange.shade300 : Colors.orange.shade800;
    case AutoTradeGateCategory.sectorVelocity:
      return isDark ? Colors.tealAccent.shade200 : Colors.teal.shade700;
    case AutoTradeGateCategory.signalStrength:
    case AutoTradeGateCategory.consensus:
      return colorScheme.primary;
    case AutoTradeGateCategory.cooldown:
    case AutoTradeGateCategory.duplicatePosition:
    case AutoTradeGateCategory.marketHours:
    case AutoTradeGateCategory.other:
      return isDark ? colorScheme.onSurfaceVariant : colorScheme.secondary;
  }
}

IconData _categoryIcon(AutoTradeGateCategory category) {
  switch (category) {
    case AutoTradeGateCategory.accepted:
      return Icons.check_circle_outline;
    case AutoTradeGateCategory.signalStrength:
      return Icons.speed_outlined;
    case AutoTradeGateCategory.consensus:
      return Icons.hub_outlined;
    case AutoTradeGateCategory.macroBlackout:
      return Icons.public_off_outlined;
    case AutoTradeGateCategory.sectorVelocity:
      return Icons.trending_down_outlined;
    case AutoTradeGateCategory.earningsBlackout:
      return Icons.event_busy_outlined;
    case AutoTradeGateCategory.macroRiskOff:
      return Icons.shield_outlined;
    case AutoTradeGateCategory.riskGuard:
      return Icons.gpp_maybe_outlined;
    case AutoTradeGateCategory.quoteDeviation:
      return Icons.compare_arrows_outlined;
    case AutoTradeGateCategory.cooldown:
      return Icons.timer_outlined;
    case AutoTradeGateCategory.duplicatePosition:
      return Icons.layers_outlined;
    case AutoTradeGateCategory.marketHours:
      return Icons.schedule_outlined;
    case AutoTradeGateCategory.emergencyStop:
      return Icons.pan_tool_outlined;
    case AutoTradeGateCategory.other:
      return Icons.info_outline;
  }
}

String _formatRelativeTime(DateTime timestamp) {
  final diff = DateTime.now().toUtc().difference(timestamp.toUtc());
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}
