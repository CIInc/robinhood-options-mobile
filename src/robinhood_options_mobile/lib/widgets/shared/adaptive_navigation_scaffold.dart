import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/shared/liquid_glass_surface.dart';

/// Layout breakpoints and policy helpers for tablet & landscape screens.
class AdaptiveLayoutPolicy {
  const AdaptiveLayoutPolicy._();

  /// Width threshold (logical pixels) where navigation shifts from a floating
  /// bottom capsule bar to a side [NavigationRail] (tablets, iPad split view,
  /// and landscape phones).
  static const double navigationRailBreakpoint = 720.0;

  /// Width threshold where the [NavigationRail] expands to show inline labels.
  static const double extendedRailBreakpoint = 1024.0;

  /// Returns `true` when the viewport is wide enough for a side rail.
  static bool useNavigationRail(
    BuildContext context, {
    double? widthOverride,
  }) {
    final width = widthOverride ?? MediaQuery.sizeOf(context).width;
    return width >= navigationRailBreakpoint;
  }

  /// Returns `true` when the side rail should display inline labels.
  static bool useExtendedRail(
    BuildContext context, {
    double? widthOverride,
  }) {
    final width = widthOverride ?? MediaQuery.sizeOf(context).width;
    return width >= extendedRailBreakpoint;
  }
}

/// Destination metadata shared between bottom [NavigationBar] and side
/// [NavigationRail].
class AdaptiveNavDestination {
  final IconData icon;
  final String label;

  const AdaptiveNavDestination({
    required this.icon,
    required this.label,
  });
}

/// Responsive shell rendering a floating Liquid Glass [NavigationBar] on
/// compact viewports (`< 720px`) and a [NavigationRail] on tablet/landscape
/// viewports (`>= 720px`).
class AdaptiveNavigationShell extends StatefulWidget {
  final List<AdaptiveNavDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget body;
  final Widget? floatingActionButton;

  const AdaptiveNavigationShell({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.body,
    this.floatingActionButton,
  });

  @override
  State<AdaptiveNavigationShell> createState() =>
      _AdaptiveNavigationShellState();
}

class _AdaptiveNavigationShellState extends State<AdaptiveNavigationShell> {
  final GlobalKey _bodyKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final destinations = widget.destinations;
    final selectedIndex = widget.selectedIndex;
    final onDestinationSelected = widget.onDestinationSelected;
    final body = widget.body;
    final floatingActionButton = widget.floatingActionButton;
    final safeIndex = selectedIndex > destinations.length - 1
        ? 0
        : (selectedIndex < 0 ? 0 : selectedIndex);
    final useRail = AdaptiveLayoutPolicy.useNavigationRail(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyedBody = KeyedSubtree(key: _bodyKey, child: body);

    if (useRail) {
      final extended = AdaptiveLayoutPolicy.useExtendedRail(context);
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
                child: LiquidGlassSurface(
                  borderRadius: BorderRadius.circular(24),
                  blurSigma: 24,
                  opacity: isDark ? 0.56 : 0.72,
                  showBorder: true,
                  child: NavigationRail(
                    backgroundColor: Colors.transparent,
                    extended: extended,
                    labelType: extended
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    selectedIndex: safeIndex,
                    onDestinationSelected: onDestinationSelected,
                    destinations: [
                      for (final d in destinations)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          label: Text(d.label),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Expanded(child: keyedBody),
          ],
        ),
        floatingActionButton: floatingActionButton,
      );
    }

    return Scaffold(
      extendBody: true,
      body: keyedBody,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 6),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: LiquidGlassSurface(
            borderRadius: BorderRadius.circular(32),
            blurSigma: 26,
            opacity: isDark ? 0.52 : 0.68,
            showBorder: true,
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: SizedBox(
                height: 62,
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  height: 62,
                  destinations: [
                    for (final d in destinations)
                      NavigationDestination(
                        icon: Icon(d.icon),
                        label: d.label,
                      ),
                  ],
                  selectedIndex: safeIndex,
                  onDestinationSelected: onDestinationSelected,
                ),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}
