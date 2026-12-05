import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses PEeK shared-axis transitions for Windows routes', () {
    final builder =
        AppTheme.dark().pageTransitionsTheme.builders[TargetPlatform.windows];

    expect(builder, isA<PeekPageTransitionsBuilder>());
  });

  testWidgets('keeps destination state while switching pages', (tester) async {
    var selectedIndex = 0;
    late void Function(int index) select;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: StatefulBuilder(
          builder: (context, setState) {
            select = (index) => setState(() => selectedIndex = index);
            return SizedBox(
              width: 800,
              height: 600,
              child: PeekIndexedTransitionStack(
                index: selectedIndex,
                children: const [
                  _CounterPage(),
                  Center(child: Text('第二页')),
                ],
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('counter-button')));
    await tester.pump();
    expect(find.text('次数 1'), findsOneWidget);
    expect(find.byType(Transform), findsWidgets);

    select(1);
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);

    select(0);
    await tester.pumpAndSettle();
    expect(find.text('次数 1'), findsOneWidget);
  });

  testWidgets('honors reduced motion for destination transitions', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: PeekIndexedTransitionStack(
          index: 0,
          children: const [Text('第一页'), Text('第二页')],
        ),
      ),
    );

    final offstages = tester.widgetList<Offstage>(find.byType(Offstage));
    expect(offstages, isNotEmpty);
    expect(find.text('第一页'), findsOneWidget);
  });

  testWidgets(
    'PeekStaggeredGridItem uses transform without Opacity saveLayer and skips far/scrolling items',
    (tester) async {
      AppMotion.debugOverrideIsTest = false;
      PeekScrollMotion.resetForTesting();
      addTearDown(() {
        PeekScrollMotion.resetForTesting();
        AppMotion.debugOverrideIsTest = null;
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PeekStaggeredGridItem(
                  index: 0,
                  columns: 4,
                  child: Text('first-card'),
                ),
                PeekStaggeredGridItem(
                  index: 18,
                  columns: 4,
                  child: Text('beyond-cap-card'),
                ),
              ],
            ),
          ),
        ),
      );

      // Pump past leadIn + first animation frame: animates via Transform, no Opacity.
      await tester.pump(const Duration(milliseconds: 80));
      expect(
        find.descendant(
          of: find.byType(PeekStaggeredGridItem),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );

      // Item beyond maxAnimated (18) settles immediately with no Transform/Opacity.
      await tester.pumpAndSettle();
      expect(find.text('first-card'), findsOneWidget);
      expect(find.text('beyond-cap-card'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PeekStaggeredGridItem),
          matching: find.byType(Transform),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'PeekIndexedTransitionStack keeps incoming tab offstage during enterDelay and settles cleanly',
    (tester) async {
      AppMotion.debugOverrideIsTest = false;
      addTearDown(() => AppMotion.debugOverrideIsTest = null);
      addTearDown(PeekSharedFlight.resetContentMotionForTesting);

      var selectedIndex = 0;
      late void Function(int) select;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              select = (index) => setState(() => selectedIndex = index);
              return PeekIndexedTransitionStack(
                index: selectedIndex,
                enterDelay: const Duration(milliseconds: 85),
                children: const [Text('TabZero'), Text('TabOne')],
              );
            },
          ),
        ),
      );

      select(1);
      await tester.pump();
      // Immediately on the switch tick, TabOne remains offstage until enterDelay elapses.
      final offstages = tester
          .widgetList<Offstage>(
            find.descendant(
              of: find.byType(PeekIndexedTransitionStack),
              matching: find.byType(Offstage),
            ),
          )
          .toList();
      expect(offstages.length, 2);
      expect(offstages[1].offstage, isTrue);

      await tester.pumpAndSettle();
      final settledOffstages = tester
          .widgetList<Offstage>(
            find.descendant(
              of: find.byType(PeekIndexedTransitionStack),
              matching: find.byType(Offstage),
            ),
          )
          .toList();
      expect(settledOffstages[0].offstage, isTrue);
      expect(settledOffstages[1].offstage, isFalse);
      expect(find.text('TabOne'), findsOneWidget);
    },
  );
}

class _CounterPage extends StatefulWidget {
  const _CounterPage();

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FilledButton(
        key: const ValueKey('counter-button'),
        onPressed: () => setState(() => _count += 1),
        child: Text('次数 $_count'),
      ),
    );
  }
}
