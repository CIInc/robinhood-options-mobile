# iOS 26 Liquid Glass Interface Updates

Adaptive Liquid Glass chrome system for RealizeAlpha with automatic opaque, high-contrast Material 3 fallbacks on Android, non-Apple platforms, and when `MediaQuery.highContrast` is enabled ([#580](https://github.com/CIInc/robinhood-options-mobile/issues/580)).

## Architecture (Phase 1)

- **Adaptive Glass Policy & Surface (`src/robinhood_options_mobile/lib/widgets/shared/liquid_glass_surface.dart`):**
  - `LiquidGlassPolicy.isEnabled(context, {override, platformOverride})` enables translucency strictly on `TargetPlatform.iOS` / `TargetPlatform.macOS` when `MediaQuery.maybeOf(context)?.highContrast` is `false`.
  - `LiquidGlassSurface` applies restrained `BackdropFilter(ImageFilter.blur(sigmaX: 20, sigmaY: 20))`, theme-aware surface tinting, and a subtle `0.8px` specular hairline border — falling back to opaque `colorScheme.surfaceContainer` with `outlineVariant` border on Android or high-contrast accessibility modes.
  - Designed strictly for chrome surfaces (navigation bars, floating headers, status pills, concentric sheets) — never wrapping dense financial tables, charts, or masked balance readouts.
- **Navigation Bar Chrome (`src/robinhood_options_mobile/lib/widgets/navigation_widget.dart`):**
  - Enables `Scaffold.extendBody: true` so scrolled cards and content visibly blur underneath the bar.
  - Wraps the bottom `NavigationBar` in a floating `62px` concentric `LiquidGlassSurface` capsule (`32px` radius, `blurSigma: 26`, translucent dark/light tint, specular `0.8px` hairline rim, subtle drop shadow) with transparent `NavigationBar.backgroundColor` and stripped internal `MediaQuery` padding, preserving all 5 destinations (`Portfolio`, `History`, `Search`, `Signals`, and feature-gated `Investors`), `alwaysShow` labels, `Semantics`, and `320px` overflow safety.
  - Adds `LiquidGlassSurface.floatingNavBarClearance` (`104.0`) below `DisclaimerWidget` in `home_widget.dart` so scrolled content clears the floating glass capsule.
- **Concentric Theme Defaults (`src/robinhood_options_mobile/lib/main.dart`):**
  - Light and Dark `ThemeData` configure `appBarTheme(scrolledUnderElevation: 0.5)`, `bottomSheetTheme` (`28px` top corner radius, `showDragHandle: true`, `clipBehavior: Clip.antiAlias`), and `dialogTheme` (`24px` corner radius).

## Phase 2 Additions

- **Glass Floating Action Button (`src/robinhood_options_mobile/lib/widgets/navigation_widget.dart`):** Wrapped the **`Ask Market Assistant`** FAB in `LiquidGlassSurface` (`18px` radius, `blurSigma: 20`, transparent `FloatingActionButton` background, specular `0.8px` rim) so floating chrome shares one cohesive glass aesthetic across the bottom edge.
- **iOS Dark & Tinted App Icon Appearances (`src/robinhood_options_mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/`):** Generated `Icon-App-1024x1024-dark.png` (deep obsidian `#0A0E17` / `#E8F0FF`) and `Icon-App-1024x1024-tinted.png` (monochrome `#000000` / `#FFFFFF`) and registered both in `Contents.json` with Apple `luminosity` appearance entries (`dark`, `tinted`).
- **Tab Scroll Clearance:** `Scaffold(extendBody: true, bottomNavigationBar: ...)` automatically propagates `MediaQuery.padding.bottom` to inner `ScrollView`s across `History`, `Search`, `Signals`, and `Investors`, while `home_widget.dart` applies `LiquidGlassSurface.floatingNavBarClearance` (`104.0`) below `DisclaimerWidget`.

## Screenshots

Captured on **iPhone 18 Pro** (iOS 27.2, Dark Mode) with account identifiers, avatars, and dollar balances redacted:

| Floating Glass Tab Bar & Glass FAB (Signals) | Floating Glass Tab Bar (Portfolio) |
| :---: | :---: |
| ![Floating Liquid Glass tab bar and glass Ask Market Assistant FAB over Signals](images/liquid-glass/floating-tab-bar-signals.png) | ![Floating Liquid Glass tab bar blurring Action Center content on Portfolio](images/liquid-glass/floating-tab-bar-portfolio.png) |

| App Icon — Dark (`#0A0E17`) | App Icon — Tinted (Monochrome) |
| :---: | :---: |
| ![Dark iOS App Icon variant](../src/robinhood_options_mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024-dark.png) | ![Tinted monochrome iOS App Icon variant](../src/robinhood_options_mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024-tinted.png) |

## Verification

- `dart format` (0 changed) & `dart analyze`: **No issues found**
- `flutter test test/liquid_glass_surface_test.dart`: **5/5 passed**
- Adversarial Critic: **`approved: true`** (all 7 `AGENTS.md` invariants verified; 0 blocking issues)
- Live simulator (`iPhone 18 Pro`, iOS 27.2): verified the floating `62px` glass capsule and glass FAB live on screen.
