import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/peek_glass_dialog.dart';
import 'package:embyplayer/src/core/presentation/peek_media_poster_card.dart';
import 'package:embyplayer/src/core/presentation/peek_page_header.dart';
import 'package:embyplayer/src/features/dedupe/presentation/media_dedupe_page.dart';
import 'package:embyplayer/src/features/people/presentation/person_works_page.dart';
import 'package:embyplayer/src/features/scrobble/data/bangumi_store.dart';
import 'package:embyplayer/src/features/scrobble/domain/bangumi_profile.dart';
import 'package:embyplayer/src/features/scrobble/presentation/bangumi_binding_sheet.dart';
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

void main() {
  testWidgets('PeekPageHeader renders eyebrow, title, subtitle, and icon box', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: PeekPageHeader(
            eyebrow: 'YOUR COLLECTION',
            title: '我的收藏',
            subtitle: '12 项内容 · Living Room',
            leadingIcon: Icons.favorite_rounded,
            trailing: IconButton(
              onPressed: () {},
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        ),
      ),
    );

    expect(find.text('YOUR COLLECTION'), findsOneWidget);
    expect(find.text('我的收藏'), findsOneWidget);
    expect(find.text('12 项内容 · Living Room'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
  });

  testWidgets(
    'PeekGlassDialog uses PeekGlassDialogSurface with stage radius and blur',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: PeekGlassDialog(
              child: PeekGlassDialogHeader(
                icon: Icons.auto_fix_high_rounded,
                title: '测试弹窗',
                subtitle: '副标题',
                onClose: () {},
              ),
            ),
          ),
        ),
      );

      expect(find.byType(PeekGlassDialogSurface), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.byType(GlassSheet), findsNothing);
      expect(find.text('测试弹窗'), findsOneWidget);

      final clip = tester.widget<ClipRRect>(
        find.descendant(
          of: find.byType(PeekGlassDialogSurface),
          matching: find.byType(ClipRRect),
        ),
      );
      expect(clip.borderRadius, AppRadius.borderStage);
    },
  );

  testWidgets(
    'BangumiBindingSheet uses PeekGlassDialogSurface instead of GlassSheet',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Center(
              child: Dialog(
                backgroundColor: Colors.transparent,
                child: BangumiBindingSheet(bangumiStore: _FakeBangumiStore()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PeekGlassDialogSurface), findsOneWidget);
      expect(find.byType(GlassSheet), findsNothing);
    },
  );

  testWidgets(
    'PeekMediaPosterCard is borderless when unselected and spotlight-bordered when selected',
    (tester) async {
      const item = MediaItem(
        id: 'movie-1',
        name: 'Interstellar',
        kind: MediaItemKind.movie,
        played: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 180,
              height: 280,
              child: PeekMediaPosterCard(
                item: item,
                cardKey: const ValueKey('test-poster-card'),
                semanticLabel: 'Interstellar',
                subtitle: '电影 · 2014',
                onTap: () {},
                topRightOverlay: const PeekPlayedBadge(),
                artwork: const ColoredBox(color: Colors.black26),
              ),
            ),
          ),
        ),
      );

      final unselectedMaterial = tester.widget<Material>(
        find.byKey(const ValueKey('test-poster-card')),
      );
      final unselectedShape =
          unselectedMaterial.shape! as RoundedRectangleBorder;
      expect(unselectedShape.side, BorderSide.none);
      expect(find.byType(PeekPlayedBadge), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SizedBox(
              width: 180,
              height: 280,
              child: PeekMediaPosterCard(
                item: item,
                cardKey: const ValueKey('test-poster-card'),
                semanticLabel: 'Interstellar',
                subtitle: '电影 · 2014',
                selected: true,
                onTap: () {},
                topLeftOverlay: const PeekSelectionBadge(selected: true),
                artwork: const ColoredBox(color: Colors.black26),
              ),
            ),
          ),
        ),
      );

      final selectedMaterial = tester.widget<Material>(
        find.byKey(const ValueKey('test-poster-card')),
      );
      final selectedShape = selectedMaterial.shape! as RoundedRectangleBorder;
      expect(selectedShape.side.color, AppColors.spotlight);
      expect(selectedShape.side.width, 2);
    },
  );

  testWidgets(
    'MediaDedupePage and PersonWorksPage avoid duplicate AmbientBackdrop when hosted under global backdrop',
    (tester) async {
      final account = AuthenticatedServer(
        server: DiscoveredServer(
          kind: ServerKind.jellyfin,
          name: 'Living Room',
          version: '10.11.6',
          serverId: 'server-id',
          apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
        ),
        userId: 'user-id',
        userName: 'tester',
        deviceId: 'device-id',
        accessToken: 'token',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: AmbientBackdrop(
              child: PersonWorksPage(
                account: account,
                person: const MediaPerson(
                  id: 'person-1',
                  name: 'Christopher Nolan',
                  type: 'Director',
                ),
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AmbientBackdrop), findsOneWidget);
      expect(find.byType(SliverAppBar), findsNothing);
      expect(
        find.byKey(const ValueKey('actor-favorite-button')),
        findsOneWidget,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: AmbientBackdrop(
              child: MediaDedupePage(account: null, initialItems: const []),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(AmbientBackdrop), findsOneWidget);
    },
  );
}
