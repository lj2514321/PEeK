import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

abstract final class AppChrome {
  static const windowControlsWidth = 136.0;
  static const windowControlsHeight = 54.0;
  static const shellTopBarInset = windowControlsHeight + 4.0;

  static final immersive = ValueNotifier<bool>(false);

  static void enterImmersive() {
    immersive.value = true;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  static void leaveImmersive() {
    immersive.value = false;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }
}

/// Top clearance provided by a floating shell chrome overlay (e.g.
/// `HomeShellTopCommandBar`) so tab scroll views start below the bar while
/// remaining full-bleed underneath it during scrolling.
class ShellChromeInsets extends InheritedWidget {
  const ShellChromeInsets({super.key, required this.top, required super.child});

  final double top;

  static double topOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<ShellChromeInsets>()
            ?.top ??
        0.0;
  }

  @override
  bool updateShouldNotify(covariant ShellChromeInsets oldWidget) =>
      oldWidget.top != top;
}
