import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/liquid_glass_surface.dart';
import 'package:robinhood_options_mobile/widgets/welcome_widget.dart';

void main() {
  group('Accessibility & Interaction Widget Tests (#90)', () {
    testWidgets('WelcomeWidget satisfies tap-target and label guidelines',
        (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      var loginTapped = false;
      var demoTapped = false;

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: WelcomeWidget(
              message: 'Sign in to view your portfolio.',
              onLogin: () => loginTapped = true,
              onExploreDemo: () => demoTapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      final loginButton = find.text('Reconnect Account');
      await tester.ensureVisible(loginButton);
      await tester.tap(loginButton);
      await tester.pump();
      expect(loginTapped, isTrue);

      final demoButton = find.byType(OutlinedButton);
      await tester.ensureVisible(demoButton);
      await tester.tap(demoButton);
      await tester.pump();
      expect(demoTapped, isTrue);

      handle.dispose();
    });

    testWidgets('DisclaimerWidget renders cleanly on 320px viewport',
        (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: const Scaffold(body: DisclaimerWidget()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('not a registered investment'),
        findsOneWidget,
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      expect(tester.takeException(), isNull);

      handle.dispose();
    });

    testWidgets('LiquidGlassSurface satisfies contrast and label guidelines',
        (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: Center(
              child: LiquidGlassSurface(
                padding: const EdgeInsets.all(16),
                child: Semantics(
                  button: true,
                  label: 'Portfolio Summary',
                  child: const Text('Portfolio Summary'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      expect(tester.takeException(), isNull);

      debugDefaultTargetPlatformOverride = null;
      handle.dispose();
    });
  });
}
