import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/presentation/cinematic_scroll_behavior.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/features/danmaku/presentation/danmaku_settings_sheet.dart';
import 'package:embyplayer/src/features/details/presentation/identify_dialog.dart';
import 'package:embyplayer/src/features/home/presentation/connection_dialogs.dart';
import 'package:embyplayer/src/features/scrobble/data/bangumi_store.dart';
import 'package:embyplayer/src/features/scrobble/domain/bangumi_profile.dart';
import 'package:embyplayer/src/features/scrobble/presentation/bangumi_binding_sheet.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBangumiStore extends BangumiStore {
  @override
  Future<BangumiProfile?> readProfile() async => null;

  @override
  Future<void> saveProfile(BangumiProfile profile) async {}

  @override
  Future<void> clearProfile() async {}
}

Widget _wrapWithAppShell(Widget child) {
  return ProviderScope(
    child: MaterialApp(
      theme: AppTheme.dark(),
      scrollBehavior: const CinematicScrollBehavior(),
      builder: (context, c) => PeekSmoothScroll(child: c ?? const SizedBox()),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

Future<void> _verifyCaretAndDragSelection(
  WidgetTester tester,
  Finder textFieldFinder, {
  required String sampleText,
}) async {
  expect(textFieldFinder, findsOneWidget);

  await tester.tap(textFieldFinder);
  await tester.pumpAndSettle();
  await tester.enterText(textFieldFinder, sampleText);
  await tester.pumpAndSettle();

  final editableFinder = find.descendant(
    of: textFieldFinder,
    matching: find.byType(EditableText),
  );
  final editableText = tester.widget<EditableText>(editableFinder);
  final editableTopLeft = tester.getTopLeft(editableFinder);

  // 1. Click near start to place caret at an early index (not end of string, not select-all)
  final clickPos = editableTopLeft + const Offset(18, 10);
  final clickGesture = await tester.startGesture(
    clickPos,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump();
  await clickGesture.up();
  await tester.pumpAndSettle();

  expect(
    editableText.controller.selection.isCollapsed,
    isTrue,
    reason: 'Clicking inside TextField should place a collapsed caret',
  );
  expect(
    editableText.controller.selection.baseOffset,
    lessThan(sampleText.length),
    reason: 'Caret should be placed at clicked position, not stuck at end',
  );

  // 2. Drag mouse across substring to select text (划词)
  final dragStart = editableTopLeft + const Offset(15, 10);
  final dragEnd = editableTopLeft + const Offset(85, 10);
  final dragGesture = await tester.startGesture(
    dragStart,
    kind: PointerDeviceKind.mouse,
  );
  await tester.pump();
  await dragGesture.moveTo(dragEnd);
  await tester.pump();
  await dragGesture.up();
  await tester.pumpAndSettle();

  expect(
    editableText.controller.selection.isValid,
    isTrue,
    reason: 'Selection must be valid after mouse drag',
  );
  expect(
    editableText.controller.selection.isCollapsed,
    isFalse,
    reason: 'Dragging mouse across text must highlight a non-empty selection',
  );
  final selected = editableText.controller.selection.textInside(
    editableText.controller.text,
  );
  expect(selected.isNotEmpty, isTrue);
}

void main() {
  testWidgets(
    'AddServerDialog text input supports mouse caret placement and drag selection',
    (tester) async {
      await tester.pumpWidget(_wrapWithAppShell(const AddServerDialog()));
      await tester.pumpAndSettle();

      await _verifyCaretAndDragSelection(
        tester,
        find.byType(TextField).first,
        sampleText: 'https://emby.example.com:8920',
      );
    },
  );

  testWidgets(
    'LoginDialog username text input supports mouse caret placement and drag selection',
    (tester) async {
      final server = DiscoveredServer(
        kind: ServerKind.emby,
        name: 'Home Cinema',
        version: '4.8.0',
        serverId: 'srv-1',
        apiBaseUri: Uri.parse('http://192.168.1.20:8096'),
      );
      await tester.pumpWidget(_wrapWithAppShell(LoginDialog(server: server)));
      await tester.pumpAndSettle();

      await _verifyCaretAndDragSelection(
        tester,
        find.byType(TextField).first,
        sampleText: 'administrator_account',
      );
    },
  );

  testWidgets(
    'DanmakuSettingsSheet text inputs support mouse caret placement and drag selection',
    (tester) async {
      await tester.pumpWidget(
        _wrapWithAppShell(
          Dialog(
            backgroundColor: Colors.transparent,
            child: DanmakuSettingsSheet(
              preferences: const DanmakuPreferences(),
              onPreferencesChanged: (_) {},
              onSendDanmaku: (text, {int color = 0xFFFFFFFF, int type = 1}) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final blockField = find.byType(TextField).at(0);
      await tester.ensureVisible(blockField);
      await tester.pumpAndSettle();
      await _verifyCaretAndDragSelection(
        tester,
        blockField,
        sampleText: '剧透警告关键词测试',
      );

      final liveField = find.byType(TextField).at(1);
      await tester.ensureVisible(liveField);
      await tester.pumpAndSettle();
      await _verifyCaretAndDragSelection(
        tester,
        liveField,
        sampleText: '前方高能弹幕测试文本',
      );
    },
  );

  testWidgets(
    'BangumiBindingSheet text input supports mouse caret placement and drag selection when visible',
    (tester) async {
      await tester.pumpWidget(
        _wrapWithAppShell(
          Dialog(
            backgroundColor: Colors.transparent,
            child: BangumiBindingSheet(bangumiStore: _FakeBangumiStore()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final visibilityBtn = find.byIcon(Icons.visibility_rounded);
      expect(visibilityBtn, findsOneWidget);
      await tester.tap(visibilityBtn);
      await tester.pumpAndSettle();

      await _verifyCaretAndDragSelection(
        tester,
        find.byType(TextField).first,
        sampleText: 'bgm_token_1234567890abcdef',
      );
    },
  );

  testWidgets(
    'IdentifyDialog text inputs support mouse caret placement and drag selection',
    (tester) async {
      final account = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.jellyfin,
          name: 'Living Room',
          version: '10.11.6',
          serverId: 'server-id',
          apiBaseUri: Uri.parse('http://192.168.1.20:8096'),
        ),
        userId: 'user-id',
        userName: 'tester',
        deviceId: 'device-id',
        accessToken: 'token',
      );
      const item = MediaItem(
        id: 'movie-1',
        name: 'Inception',
        kind: MediaItemKind.movie,
        productionYear: 2010,
      );

      await tester.pumpWidget(
        _wrapWithAppShell(IdentifyDialog(account: account, item: item)),
      );
      await tester.pumpAndSettle();

      await _verifyCaretAndDragSelection(
        tester,
        find.byType(TextField).first,
        sampleText: 'Interstellar Extended Cut',
      );
    },
  );
}
