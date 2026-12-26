import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/app_haptics.dart';
import 'package:robinhood_options_mobile/widgets/shared/adaptive_navigation_scaffold.dart';

void main() {
  const destinations = <AdaptiveNavDestination>[
    AdaptiveNavDestination(icon: Icons.account_balance, label: 'Portfolio'),
    AdaptiveNavDestination(icon: Icons.history, label: 'History'),
    AdaptiveNavDestination(icon: Icons.search, label: 'Search'),
    AdaptiveNavDestination(icon: Icons.insights, label: 'Signals'),
    AdaptiveNavDestination(icon: Icons.groups, label: 'Investors'),
  ];

  tearDown(() {
    AppHaptics.enabled = true;
  });

  group('AdaptiveLayoutPolicy', () {
    testWidgets('uses bottom bar below 720px and rail at/above 720px',
        (tester) async {
      late bool below;
      late bool atBreakpoint;
      late bool extended;
      late bool compactRail;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              below = AdaptiveLayoutPolicy.useNavigationRail(
                context,
                widthOverride: 719,
              );
              atBreakpoint = AdaptiveLayoutPolicy.useNavigationRail(
                context,
                widthOverride: 720,
              );
              compactRail = AdaptiveLayoutPolicy.useExtendedRail(
                context,
                widthOverride: 844,
              );
              extended = AdaptiveLayoutPolicy.useExtendedRail(
                context,
                widthOverride: 1024,
              );
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      expect(below, isFalse);
      expect(atBreakpoint, isTrue);
      expect(compactRail, isFalse);
      expect(extended, isTrue);
    });
  });

  group('AdaptiveNavigationShell', () {
    testWidgets('renders floating NavigationBar on compact phone viewport',
        (tester) async {
      int selected = 0;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: StatefulBuilder(
            builder: (context, setState) {
              return AdaptiveNavigationShell(
                destinations: destinations,
                selectedIndex: selected,
                onDestinationSelected: (i) => setState(() => selected = i),
                body: Center(child: Text('Tab $selected')),
              );
            },
          ),
        ),
      );

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await tester.tap(find.text('Signals'));
      await tester.pumpAndSettle();
      expect(selected, 3);
      expect(find.text('Tab 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders NavigationRail on landscape/tablet viewport',
        (tester) async {
      int selected = 0;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: StatefulBuilder(
            builder: (context, setState) {
              return AdaptiveNavigationShell(
                destinations: destinations,
                selectedIndex: selected,
                onDestinationSelected: (i) => setState(() => selected = i),
                body: Center(child: Text('Tab $selected')),
              );
            },
          ),
        ),
      );

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(find.text('Tab 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders extended NavigationRail at 1024px+', (tester) async {
      tester.view.physicalSize = const Size(1100, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(useMaterial3: true),
          home: AdaptiveNavigationShell(
            destinations: destinations,
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            body: const Center(child: Text('Wide Body')),
          ),
        ),
      );

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      expect(rail.extended, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('clamps out-of-range selectedIndex cleanly', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: AdaptiveNavigationShell(
            destinations: destinations,
            selectedIndex: 99,
            onDestinationSelected: (_) {},
            body: const SizedBox.shrink(),
          ),
        ),
      );

      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(bar.selectedIndex, 0);
    });
  });

  group('AppHaptics', () {
    test('respects enabled flag', () async {
      final calls = <String>[];
      TestWidgetsFlutterBinding.ensureInitialized();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          calls.add('${call.arguments}');
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      AppHaptics.enabled = false;
      await AppHaptics.selection();
      await AppHaptics.lightImpact();
      await AppHaptics.mediumImpact();
      expect(calls, isEmpty);

      AppHaptics.enabled = true;
      await AppHaptics.selection();
      await AppHaptics.lightImpact();
      expect(calls, hasLength(2));
    });
  });
}
