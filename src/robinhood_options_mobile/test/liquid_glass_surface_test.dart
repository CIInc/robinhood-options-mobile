import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/shared/liquid_glass_surface.dart';

void main() {
  group('LiquidGlassPolicy', () {
    testWidgets('enables on iOS and disables on Android', (tester) async {
      bool? iosResult;
      bool? androidResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              iosResult = LiquidGlassPolicy.isEnabled(
                context,
                platformOverride: TargetPlatform.iOS,
              );
              androidResult = LiquidGlassPolicy.isEnabled(
                context,
                platformOverride: TargetPlatform.android,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(iosResult, isTrue);
      expect(androidResult, isFalse);
    });

    testWidgets('disables when MediaQuery.highContrast is enabled',
        (tester) async {
      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(highContrast: true),
            child: Builder(
              builder: (context) {
                result = LiquidGlassPolicy.isEnabled(
                  context,
                  platformOverride: TargetPlatform.iOS,
                );
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(result, isFalse);
    });
  });

  group('LiquidGlassSurface', () {
    testWidgets('renders BackdropFilter when enabled', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiquidGlassSurface(
              enabled: true,
              padding: EdgeInsets.all(16),
              child: Text('Glass Nav'),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('Glass Nav'), findsOneWidget);
    });

    testWidgets('falls back to opaque Material surface when disabled',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiquidGlassSurface(
              enabled: false,
              padding: EdgeInsets.all(16),
              child: Text('Opaque Nav'),
            ),
          ),
        ),
      );

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Opaque Nav'), findsOneWidget);
    });

    testWidgets('renders NavigationBar at 320px width without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            bottomNavigationBar: LiquidGlassSurface(
              enabled: true,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              child: NavigationBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                height: 56,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.account_balance),
                    label: 'Portfolio',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history),
                    label: 'History',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.search),
                    label: 'Search',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.insights),
                    label: 'Signals',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.groups),
                    label: 'Investors',
                  ),
                ],
                selectedIndex: 0,
                onDestinationSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('Portfolio'), findsOneWidget);
    });
  });
}
