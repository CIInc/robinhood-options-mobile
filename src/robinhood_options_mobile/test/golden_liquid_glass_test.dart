import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/shared/liquid_glass_surface.dart';

void main() {
  final bool shouldSkip =
      Platform.environment.containsKey('CI') || !Platform.isMacOS;

  Widget buildHarness({
    required ThemeData theme,
    required bool enabled,
    required String label,
  }) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 300,
            child: LiquidGlassSurface(
              enabled: enabled,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.titleMedium,
                  ),
                  Icon(
                    Icons.auto_awesome,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  group('LiquidGlassSurface Golden Tests (#90)', () {
    testWidgets('dark glass chrome baseline', (tester) async {
      await tester.pumpWidget(
        buildHarness(
          theme: ThemeData.dark(useMaterial3: true),
          enabled: true,
          label: 'Glass Surface',
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(LiquidGlassSurface),
        matchesGoldenFile('goldens/liquid_glass_dark.png'),
      );
    }, skip: shouldSkip);

    testWidgets('light glass fallback baseline', (tester) async {
      await tester.pumpWidget(
        buildHarness(
          theme: ThemeData.light(useMaterial3: true),
          enabled: false,
          label: 'Opaque Fallback',
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(LiquidGlassSurface),
        matchesGoldenFile('goldens/liquid_glass_light_fallback.png'),
      );
    }, skip: shouldSkip);
  });
}
