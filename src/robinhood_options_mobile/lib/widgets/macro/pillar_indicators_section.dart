import 'package:material_ui/material_ui.dart';

enum PillarGroup {
  volatilityPositioning('Volatility & Positioning', Icons.speed_rounded),
  trendBreadth('Trend & Breadth', Icons.show_chart_rounded),
  ratesInflation('Rates & Inflation', Icons.account_balance_rounded),
  creditGlobal('Credit & Global', Icons.public_rounded);

  const PillarGroup(this.label, this.icon);
  final String label;
  final IconData icon;
}

PillarGroup pillarGroupForSymbol(String symbol) {
  switch (symbol) {
    case 'VIX':
    case '^MOVE':
    case 'PCCR':
      return PillarGroup.volatilityPositioning;
    case 'SPY':
    case 'QQQ':
    case 'NYA':
    case 'IWM':
    case 'RSP/SPY':
    case 'BTC':
      return PillarGroup.trendBreadth;
    case 'TNX':
    case 'CURV':
    case 'TIP':
    case 'OIL':
    case 'GOLD':
    case 'HG=F':
    case 'COP':
    case 'CPER':
    case 'COPX':
      return PillarGroup.ratesInflation;
    case 'HYG':
    case 'LQD':
    case 'KRE':
    case 'DXY':
    case 'EEM':
    case 'FXI':
    default:
      return PillarGroup.creditGlobal;
  }
}

class PillarIndicatorEntry {
  final PillarGroup group;
  final String signal;
  final bool isInflation;
  final bool isInflationAnchor;
  final Widget child;

  const PillarIndicatorEntry({
    required this.group,
    required this.signal,
    required this.child,
    this.isInflation = false,
    this.isInflationAnchor = false,
  });
}

class PillarIndicatorsSection extends StatefulWidget {
  final List<PillarIndicatorEntry> entries;

  const PillarIndicatorsSection({
    super.key,
    required this.entries,
  });

  @override
  State<PillarIndicatorsSection> createState() =>
      PillarIndicatorsSectionState();
}

class PillarIndicatorsSectionState extends State<PillarIndicatorsSection> {
  static const List<String> _filters = ['ALL', 'BULLISH', 'NEUTRAL', 'BEARISH'];

  final GlobalKey _inflationAnchorKey = GlobalKey();
  final Set<PillarGroup> _expandedGroups = {
    PillarGroup.volatilityPositioning,
  };
  String _selectedFilter = 'ALL';
  int _programmaticExpandTick = 0;

  void expandAndScrollToInflation() {
    setState(() {
      _selectedFilter = 'ALL';
      _expandedGroups.add(PillarGroup.ratesInflation);
      _programmaticExpandTick++;
    });
    Future.delayed(const Duration(milliseconds: 280), () {
      if (!mounted) return;
      final ctx = _inflationAnchorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          alignment: 0.2,
        );
      }
    });
  }

  String _normalizedSignal(String raw) {
    final upper = raw.toUpperCase();
    if (upper.contains('BULL') || upper.contains('RISK_ON')) return 'BULLISH';
    if (upper.contains('BEAR') || upper.contains('RISK_OFF')) return 'BEARISH';
    return 'NEUTRAL';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final countable =
        widget.entries.where((e) => !e.isInflationAnchor).toList();
    final counts = <String, int>{
      'ALL': countable.length,
      'BULLISH': 0,
      'NEUTRAL': 0,
      'BEARISH': 0,
    };
    for (final e in countable) {
      final key = _normalizedSignal(e.signal);
      counts[key] = (counts[key] ?? 0) + 1;
    }

    final filtered = _selectedFilter == 'ALL'
        ? widget.entries
        : widget.entries
            .where((e) =>
                !e.isInflationAnchor &&
                _normalizedSignal(e.signal) == _selectedFilter)
            .toList();

    final grouped = <PillarGroup, List<PillarIndicatorEntry>>{};
    for (final group in PillarGroup.values) {
      final items = filtered.where((e) => e.group == group).toList();
      if (items.isNotEmpty) {
        grouped[group] = items;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in _filters) ...[
                ChoiceChip(
                  label: Text(
                    '${f == 'ALL' ? 'All' : '${f[0]}${f.substring(1).toLowerCase()}'} (${counts[f] ?? 0})',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: _selectedFilter == f,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _selectedFilter = f),
                ),
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (grouped.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No indicators match this filter.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          )
        else
          for (final entry in grouped.entries) ...[
            _buildGroupTile(context, entry.key, entry.value),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _buildGroupTile(
    BuildContext context,
    PillarGroup group,
    List<PillarIndicatorEntry> items,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final countable = items.where((e) => !e.isInflationAnchor).toList();
    final bull =
        countable.where((e) => _normalizedSignal(e.signal) == 'BULLISH').length;
    final bear =
        countable.where((e) => _normalizedSignal(e.signal) == 'BEARISH').length;
    final isExpanded =
        _selectedFilter != 'ALL' || _expandedGroups.contains(group);

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.14),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: ValueKey(
                '${group.name}_${_selectedFilter}_$_programmaticExpandTick'),
            initiallyExpanded: isExpanded,
            maintainState: true,
            onExpansionChanged: (expanded) {
              if (_selectedFilter != 'ALL') return;
              setState(() {
                if (expanded) {
                  _expandedGroups.add(group);
                } else {
                  _expandedGroups.remove(group);
                }
              });
            },
            leading: Icon(group.icon, size: 20, color: colorScheme.primary),
            title: Text(
              group.label,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            subtitle: Text(
              '${countable.length} items · $bull bull · $bear bear',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            tilePadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                if (items[i].isInflationAnchor)
                  KeyedSubtree(
                    key: _inflationAnchorKey,
                    child: items[i].child,
                  )
                else
                  items[i].child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
