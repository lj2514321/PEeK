import 'package:embyplayer/src/core/presentation/app_theme.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression: the tab transition choreography re-parents each destination's
/// subtree between a bare fast path, an Opacity wrapper and a veil Stack
/// wrapper as the animation progresses. Without the GlobalKey anchor in
/// `_DestinationMotionLayer`, those re-parents unmount and recreate the
/// destination's State on every switch (visible as content flashes, replayed
/// chart animations and lost scroll position).
void main() {
  testWidgets('destination state survives repeated tab switches', (
    tester,
  ) async {
    AppMotion.debugOverrideIsTest = false;
    addTearDown(() => AppMotion.debugOverrideIsTest = null);

    var probeAInits = 0;
    var probeBInits = 0;
    final indexNotifier = ValueNotifier<int>(0);
    addTearDown(indexNotifier.dispose);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<int>(
          valueListenable: indexNotifier,
          builder: (context, index, _) {
            return PeekIndexedTransitionStack(
              index: index,
              children: [
                _StateProbe(onInit: () => probeAInits++),
                _StateProbe(onInit: () => probeBInits++),
              ],
            );
          },
        ),
      ),
    );
    expect(probeAInits, 1);
    expect(probeBInits, 1);

    // Switch forth and back twice, letting every animation fully settle.
    for (final target in [1, 0, 1, 0]) {
      indexNotifier.value = target;
      await tester.pumpAndSettle();
    }

    expect(
      probeAInits,
      1,
      reason: 'destination A State must not be recreated by re-parenting',
    );
    expect(
      probeBInits,
      1,
      reason: 'destination B State must not be recreated by re-parenting',
    );
  });
}

class _StateProbe extends StatefulWidget {
  const _StateProbe({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_StateProbe> createState() => _StateProbeState();
}

class _StateProbeState extends State<_StateProbe> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
