import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/presentation/cinematic_scroll_behavior.dart';
import 'package:embyplayer/src/features/search/presentation/top_search_bar.dart';

void main() {
  group('TopSearchBar text positioning and selection (Empirical Verification)', () {
    testWidgets(
      'Clicking with mouse positions caret at clicked character, does not force select-all',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(body: TopSearchBar(account: null, compact: false)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final searchFieldFinder = find.byKey(
          const ValueKey('top-search-field'),
        );
        expect(searchFieldFinder, findsOneWidget);

        await tester.enterText(searchFieldFinder, 'The Matrix Resurrections');
        await tester.pumpAndSettle();

        final editableFinder = find.descendant(
          of: searchFieldFinder,
          matching: find.byType(EditableText),
        );
        final editableTopLeft = tester.getTopLeft(editableFinder);

        // Tap near beginning of text ('T', 'h', 'e')
        await tester.tapAt(editableTopLeft + const Offset(15, 8));
        await tester.pumpAndSettle();

        final editableText = tester.widget<EditableText>(editableFinder);

        // Must be a collapsed caret placed near the start, NOT selecting the entire 24 characters
        expect(editableText.controller.selection.isCollapsed, isTrue);
        expect(
          editableText.controller.selection.baseOffset,
          lessThanOrEqualTo(6),
        );
      },
    );

    testWidgets(
      'Dragging with mouse selects substring (划词) while dropdown is open',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(body: TopSearchBar(account: null, compact: false)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final searchFieldFinder = find.byKey(
          const ValueKey('top-search-field'),
        );
        await tester.enterText(searchFieldFinder, 'The Matrix Resurrections');
        await tester.pumpAndSettle();

        final editableFinder = find.descendant(
          of: searchFieldFinder,
          matching: find.byType(EditableText),
        );
        final editableTopLeft = tester.getTopLeft(editableFinder);

        // Drag across "Matrix"
        final dragStart = editableTopLeft + const Offset(25, 8);
        final dragEnd = editableTopLeft + const Offset(70, 8);

        final gesture = await tester.startGesture(
          dragStart,
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await gesture.moveTo(dragEnd);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        final editableText = tester.widget<EditableText>(editableFinder);

        expect(editableText.controller.selection.isCollapsed, isFalse);
        final selectedText = editableText.controller.selection.textInside(
          editableText.controller.text,
        );
        expect(selectedText.isNotEmpty, isTrue);
        expect(
          selectedText.length,
          lessThan(editableText.controller.text.length),
        );
      },
    );

    testWidgets(
      'Clicking outside dismisses dropdown without blocking underlying UI',
      (tester) async {
        final searchBarKey = GlobalKey<TopSearchBarState>();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: Stack(
                  children: [
                    Positioned(
                      top: 10,
                      right: 10,
                      child: TopSearchBar(
                        key: searchBarKey,
                        account: null,
                        compact: false,
                      ),
                    ),
                    Positioned(
                      left: 20,
                      bottom: 20,
                      child: ElevatedButton(
                        key: const ValueKey('outside-btn'),
                        onPressed: () {},
                        child: const Text('Outside Button'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open search bar dropdown
        searchBarKey.currentState?.focus();
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('search-dropdown-panel')),
          findsOneWidget,
        );

        // Tap outside on the bottom-left button (completely away from top-right dropdown)
        await tester.tap(find.byKey(const ValueKey('outside-btn')));
        await tester.pumpAndSettle();

        // Dropdown should be dismissed
        expect(
          find.byKey(const ValueKey('search-dropdown-panel')),
          findsNothing,
        );
      },
    );
  });

  group(
    'Generic TextField text selection across scroll views (Empirical Verification)',
    () {
      testWidgets(
        'TextField in SingleChildScrollView allows mouse drag selection (划词) under CinematicScrollBehavior',
        (tester) async {
          final controller = TextEditingController(
            text: 'Cinematic Scroll Text Selection Works',
          );
          await tester.pumpWidget(
            MaterialApp(
              scrollBehavior: const CinematicScrollBehavior(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: TextField(
                      key: const ValueKey('scroll-test-field'),
                      controller: controller,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final fieldFinder = find.byKey(const ValueKey('scroll-test-field'));
          final editableFinder = find.descendant(
            of: fieldFinder,
            matching: find.byType(EditableText),
          );
          final editableTopLeft = tester.getTopLeft(editableFinder);

          final dragStart = editableTopLeft + const Offset(15, 10);
          final dragEnd = editableTopLeft + const Offset(90, 10);

          final gesture = await tester.startGesture(
            dragStart,
            kind: PointerDeviceKind.mouse,
          );
          await tester.pump();
          await gesture.moveTo(dragEnd);
          await tester.pump();
          await gesture.up();
          await tester.pumpAndSettle();

          expect(
            controller.selection.isValid,
            isTrue,
            reason: 'Selection must not be invalid',
          );
          expect(
            controller.selection.isCollapsed,
            isFalse,
            reason: 'Selection must have non-zero range',
          );

          final selected = controller.selection.textInside(controller.text);
          expect(selected.isNotEmpty, isTrue);
        },
      );
    },
  );
}
