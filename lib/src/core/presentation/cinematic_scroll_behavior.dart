import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Customized spring physics that provides smooth inertia and bounce on desktop.
class CinematicScrollPhysics extends BouncingScrollPhysics {
  const CinematicScrollPhysics({super.parent});

  @override
  CinematicScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return CinematicScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  SpringDescription get spring =>
      const SpringDescription(mass: 0.7, stiffness: 120, damping: 14);
}

/// Global scroll behavior providing fluid physics across desktop without hijacking mouse text selection.
class CinematicScrollBehavior extends MaterialScrollBehavior {
  const CinematicScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.trackpad,
  };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const CinematicScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }
}
