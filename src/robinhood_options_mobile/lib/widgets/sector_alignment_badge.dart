import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/sector_velocity_service.dart';

/// Displays a `Sector Leading`, `Sector Neutral`, or `Sector Lagging` pill
/// with optional SPDR ETF ticker and relative velocity score.
class SectorAlignmentBadge extends StatelessWidget {
  final SectorGateResult gate;
  final bool expanded;

  const SectorAlignmentBadge({
    super.key,
    required this.gate,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final alignment = gate.alignment;
    final Color accentColor;
    final IconData icon;
    switch (alignment) {
      case SectorAlignment.leading:
        accentColor = Colors.green;
        icon = Icons.trending_up_rounded;
      case SectorAlignment.lagging:
        accentColor = Colors.red;
        icon = Icons.trending_down_rounded;
      case SectorAlignment.neutral:
        accentColor = Colors.blueGrey;
        icon = Icons.trending_flat_rounded;
    }

    final etfPart = gate.sectorEtf != null ? ' · ${gate.sectorEtf}' : '';
    final scorePart = gate.velocityScore != null
        ? ' (${gate.velocityScore! >= 0 ? "+" : ""}${(gate.velocityScore! * 100).toStringAsFixed(1)}%)'
        : '';
    final labelText = '${alignment.label}$etfPart$scorePart';

    if (expanded) {
      return Semantics(
        container: true,
        label: '$labelText. ${gate.rejectionReason ?? ""}',
        child: ExcludeSemantics(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accentColor.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: accentColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labelText,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: accentColor,
                        ),
                      ),
                      if (gate.rejectionReason != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          gate.rejectionReason!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      container: true,
      label: labelText,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: accentColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  labelText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
