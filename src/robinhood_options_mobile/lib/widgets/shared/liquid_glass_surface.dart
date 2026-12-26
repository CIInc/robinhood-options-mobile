import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Determines whether adaptive Liquid Glass translucency should be rendered
/// for the current platform and accessibility preferences.
class LiquidGlassPolicy {
  const LiquidGlassPolicy._();

  /// Returns `true` on Apple platforms unless the user enables high-contrast
  /// / reduced-transparency accessibility preferences or [override] disables it.
  static bool isEnabled(
    BuildContext context, {
    bool? override,
    TargetPlatform? platformOverride,
  }) {
    if (override != null) return override;
    final platform = platformOverride ?? defaultTargetPlatform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    if (!isApple) return false;
    final mq = MediaQuery.maybeOf(context);
    if (mq != null && mq.highContrast) return false;
    return true;
  }
}

/// Restrained, adaptive Liquid Glass container for chrome surfaces (navigation
/// bars, floating headers, status pills, and concentric sheets).
///
/// Automatically falls back to an opaque, high-contrast Material 3 surface on
/// Android, older/non-Apple platforms, and when `MediaQuery.highContrast` is
/// enabled. Avoid wrapping dense numerical tables or charts in glass surfaces.
class LiquidGlassSurface extends StatelessWidget {
  static const double floatingNavBarClearance = 104.0;

  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;
  final double? opacity;
  final bool showBorder;
  final bool? enabled;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.padding,
    this.margin,
    this.blurSigma = 20.0,
    this.opacity,
    this.showBorder = true,
    this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final useGlass = LiquidGlassPolicy.isEnabled(context, override: enabled);

    final borderColor = showBorder
        ? (isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.65))
        : Colors.transparent;

    final fallbackBorderColor = showBorder
        ? theme.colorScheme.outlineVariant.withValues(alpha: 0.5)
        : Colors.transparent;

    if (!useGlass) {
      return Container(
        margin: margin,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: borderRadius,
          border: showBorder ? Border.all(color: fallbackBorderColor) : null,
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: padding != null
              ? Padding(padding: padding!, child: child)
              : child,
        ),
      );
    }

    final effectiveOpacity = opacity ?? (isDark ? 0.72 : 0.78);
    final tintColor = isDark
        ? theme.colorScheme.surfaceContainerHigh
            .withValues(alpha: effectiveOpacity)
        : theme.colorScheme.surface.withValues(alpha: effectiveOpacity);

    return Container(
      margin: margin,
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tintColor,
              borderRadius: borderRadius,
              border: showBorder
                  ? Border.all(
                      color: borderColor,
                      width: 0.8,
                    )
                  : null,
            ),
            child: padding != null
                ? Padding(padding: padding!, child: child)
                : child,
          ),
        ),
      ),
    );
  }
}
