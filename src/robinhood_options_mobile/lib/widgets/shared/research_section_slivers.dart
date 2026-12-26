import 'package:material_ui/material_ui.dart';

/// Sub-tabs inside the Instrument **Research** category to avoid eagerly
/// firing all 9 async AI/Smart-Money/SEC calls on first open.
enum ResearchSubTab {
  aiSummary('AI Summary', Icons.auto_awesome_outlined),
  smartMoney('Smart Money', Icons.groups_outlined),
  filings('Filings', Icons.description_outlined),
  all('All', Icons.grid_view_outlined);

  final String label;
  final IconData icon;
  const ResearchSubTab(this.label, this.icon);
}

/// Compact, `320px`-safe horizontally scrollable sub-tab filter chips for the
/// Research section.
class ResearchSubTabChips extends StatelessWidget {
  final ResearchSubTab selected;
  final ValueChanged<ResearchSubTab> onSelected;
  final bool showStockOnlyTabs;

  const ResearchSubTabChips({
    super.key,
    required this.selected,
    required this.onSelected,
    this.showStockOnlyTabs = true,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = showStockOnlyTabs
        ? ResearchSubTab.values
        : const [ResearchSubTab.aiSummary];

    if (tabs.length <= 1) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: tabs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final tab = tabs[index];
          final isSelected = tab == selected;
          return Semantics(
            button: true,
            selected: isSelected,
            label: '${tab.label} research tab',
            child: ChoiceChip(
              avatar: Icon(
                tab.icon,
                size: 16,
                color: isSelected
                    ? colorScheme.onPrimaryContainer
                    : colorScheme.onSurfaceVariant,
              ),
              label: Text(tab.label),
              selected: isSelected,
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onSelected(tab),
            ),
          );
        },
      ),
    );
  }
}

/// Collapsible card that defers invoking [childBuilder] until the user expands
/// it (or [isExpanded] is `true`), preventing expensive AI / network calls in
/// `initState()` from running before the user asks for them.
class DeferredResearchCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool isExpanded;
  final VoidCallback onToggle;
  final WidgetBuilder childBuilder;

  const DeferredResearchCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.isExpanded,
    required this.onToggle,
    required this.childBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (isExpanded) {
      return AnimatedSize(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            childBuilder(context),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Semantics(
        button: true,
        label: '$title. $subtitle. Tap to load.',
        child: Card(
          margin: EdgeInsets.zero,
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      icon,
                      size: 20,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.expand_more,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fixed-height subtle skeleton placeholder used to give smooth first-paint
/// feedback while Research cards lazily mount or fetch.
class ResearchCardSkeleton extends StatefulWidget {
  final double height;

  const ResearchCardSkeleton({super.key, this.height = 112});

  @override
  State<ResearchCardSkeleton> createState() => _ResearchCardSkeletonState();
}

class _ResearchCardSkeletonState extends State<ResearchCardSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final alpha = 0.25 + (_controller.value * 0.22);
          return Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: alpha,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
          );
        },
      ),
    );
  }
}

/// Builds a lazily mounted [SliverList] whose items stay alive once scrolled
/// into view so their `initState()` network calls do not re-fire on scroll.
Widget buildLazyResearchSliverList(List<WidgetBuilder> builders) {
  return SliverList(
    delegate: SliverChildBuilderDelegate(
      (context, index) => _KeepAliveResearchItem(
        child: builders[index](context),
      ),
      childCount: builders.length,
      addAutomaticKeepAlives: true,
    ),
  );
}

class _KeepAliveResearchItem extends StatefulWidget {
  final Widget child;
  const _KeepAliveResearchItem({required this.child});

  @override
  State<_KeepAliveResearchItem> createState() => _KeepAliveResearchItemState();
}

class _KeepAliveResearchItemState extends State<_KeepAliveResearchItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
