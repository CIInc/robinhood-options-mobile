import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/shared/research_section_slivers.dart';

void main() {
  group('ResearchSubTabChips', () {
    testWidgets('renders all stock tabs and switches cleanly on 320px width',
        (tester) async {
      ResearchSubTab selected = ResearchSubTab.aiSummary;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ResearchSubTabChips(
                selected: selected,
                onSelected: (tab) => setState(() => selected = tab),
              ),
            ),
          ),
        ),
      );

      expect(find.text('AI Summary'), findsOneWidget);
      expect(find.text('Smart Money'), findsOneWidget);

      await tester.ensureVisible(find.text('Smart Money'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Smart Money'));
      await tester.pumpAndSettle();
      expect(selected, ResearchSubTab.smartMoney);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides chip bar when showStockOnlyTabs is false',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ResearchSubTabChips(
              selected: ResearchSubTab.aiSummary,
              showStockOnlyTabs: false,
              onSelected: (_) {},
            ),
          ),
        ),
      );

      expect(find.byType(ChoiceChip), findsNothing);
    });
  });

  group('DeferredResearchCard', () {
    testWidgets('defers childBuilder until expanded', (tester) async {
      var buildCount = 0;
      var expanded = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => DeferredResearchCard(
                title: "Devil's Advocate",
                subtitle: 'Load AI bear case',
                icon: Icons.balance_outlined,
                isExpanded: expanded,
                onToggle: () => setState(() => expanded = true),
                childBuilder: (_) {
                  buildCount++;
                  return const Text('Bear Case Loaded');
                },
              ),
            ),
          ),
        ),
      );

      expect(buildCount, 0);
      expect(find.text('Bear Case Loaded'), findsNothing);
      expect(find.text("Devil's Advocate"), findsOneWidget);

      await tester.tap(find.text("Devil's Advocate"));
      await tester.pumpAndSettle();

      expect(buildCount, 1);
      expect(find.text('Bear Case Loaded'), findsOneWidget);
    });
  });

  group('buildLazyResearchSliverList', () {
    testWidgets('mounts only visible items on initial frame', (tester) async {
      final mounted = <int>[];
      tester.view.physicalSize = const Size(390, 500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                buildLazyResearchSliverList(
                  List.generate(
                    9,
                    (i) => (_) {
                      mounted.add(i);
                      return SizedBox(
                        height: 300,
                        child: Text('Card $i'),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      // Only the top viewport cards + cacheExtent should mount initially.
      expect(mounted.length, lessThan(9));
      expect(mounted, contains(0));
    });
  });

  group('ResearchCardSkeleton', () {
    testWidgets('renders fixed height and disposes cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ResearchCardSkeleton(height: 96),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(ResearchCardSkeleton), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      expect(tester.takeException(), isNull);
    });
  });
}
