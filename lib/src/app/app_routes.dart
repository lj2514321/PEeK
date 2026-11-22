import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:embyplayer/src/app/peek_detail_prewarm.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/playback_plan.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/core/presentation/peek_media_image.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/features/dedupe/presentation/media_dedupe_page.dart';
import 'package:embyplayer/src/features/home/presentation/home_hero_vignette.dart';
import 'package:embyplayer/src/features/details/presentation/detail_hero_layout.dart';
import 'package:embyplayer/src/features/details/presentation/media_detail_page.dart';
import 'package:embyplayer/src/features/people/presentation/person_works_page.dart';
import 'package:embyplayer/src/features/player/domain/playback_queue.dart';
import 'package:embyplayer/src/features/player/domain/player_window_payload.dart';
import 'package:embyplayer/src/features/player/presentation/playback_page.dart';
import 'package:embyplayer/src/features/player/presentation/playback_runtime.dart';
import 'package:embyplayer/src/features/player/presentation/player_window_coordinator.dart';

/// Centralized, type-safe navigation facade to decouple inter-feature presentation dependencies.
abstract final class AppRoutes {
  /// Opens the media detail view for a given item.
  /// If the item is a person/actor, automatically redirects to [openPersonWorks].
  /// Returns the updated [MediaItem] if any changes were made (e.g. favorite/played status).
  static Future<MediaItem?> openMediaDetail(
    BuildContext context, {
    required MediaItem item,
    AuthenticatedServer? account,
    bool heroVignette = false,
  }) {
    PeekDetailPrewarm.cancelAll();
    if (item.kind == MediaItemKind.person && account != null) {
      openPersonWorks(
        context,
        account: account,
        person: MediaPerson(
          id: item.id,
          name: item.name,
          type: 'Actor',
          imageUri: item.imageUri,
          imageHeaders: item.imageHeaders,
        ),
        onOpen: (work) =>
            openMediaDetail(context, item: work, account: account),
      );
      return Future.value(null);
    }
    return Navigator.of(context).push<MediaItem>(
      Peek3DPageRoute(
        // The anchor transformation starts on this rectangle (recorded on
        // pointer down by Peek3DCard) and lands on the rectangle the detail hero
        // reserved for its own poster, so the card's artwork becomes the page's
        // poster instead of being thrown away.
        originRect: PeekMotionOrigin.lastTapRect,
        originClipFractions: PeekMotionOrigin.lastTapClipFractions,
        originCardToken: PeekMotionOrigin.lastTapCardToken,
        destination: (screen) => DetailHeroLayout.of(screen).posterRect,
        sharedPoster: item.imageUri == null && item.backdropUri == null
            ? null
            : DetailPosterArt(item: item, decorated: false),
        // The card's own look. The hero carousel darkens its edges by default and
        // passes that on; rails (continue watching) draw the bare still, so they
        // must not get the vignette or the flight would end up darker than the
        // card it is landing on.
        sourceArtwork: (item.backdropUri ?? item.imageUri) == null
            ? null
            : Stack(
                fit: StackFit.expand,
                children: [
                  DetailPosterArt(
                    item: item,
                    decorated: false,
                    uri: item.backdropUri ?? item.imageUri,
                    kind: item.backdropUri != null
                        ? PeekMediaImageKind.backdrop
                        : PeekMediaImageKind.poster,
                  ),
                  if (heroVignette) const HomeHeroVignette(),
                ],
              ),
        transitionDuration: const Duration(milliseconds: 440),
        reverseTransitionDuration: const Duration(milliseconds: 340),
        builder: (_) => MediaDetailPage(initialItem: item, account: account),
      ),
    );
  }

  /// Opens the full-screen media playback page.
  static Future<void> openPlayback(
    BuildContext context, {
    required AuthenticatedServer? account,
    required MediaItem item,
    required PlaybackPlan plan,
    PlaybackQueue? queue,
    HardwareDecodingMode hardwareDecodingMode = HardwareDecodingMode.automatic,
    PlaybackBitrate maxStreamingBitrate = PlaybackBitrate.original,
    SubtitlePreferences subtitlePreferences = const SubtitlePreferences(),
    SkipIntroPreferences skipIntroPreferences = const SkipIntroPreferences(),
    DanmakuPreferences danmakuPreferences = const DanmakuPreferences(),
    PlaybackRuntime? runtime,
    bool isResumingFromMini = false,
    bool enableMiniPlayer = true,
    double longPressSpeed = 2.0,
    WidgetRef? ref,
  }) async {
    // On Windows desktop, when starting fresh playback (not resuming from floating mini player),
    // launch or switch to the dedicated independent Player Window.
    if (!kIsWeb && Platform.isWindows && runtime == null && !AppMotion.isTest) {
      try {
        final coordinator = ref != null
            ? ref.read(playerWindowCoordinatorProvider)
            : ProviderScope.containerOf(
                context,
                listen: false,
              ).read(playerWindowCoordinatorProvider);
        final payload = PlayerWindowPayload(
          account: account,
          item: item,
          plan: plan,
          queue: queue,
          hardwareDecodingMode: hardwareDecodingMode,
          maxStreamingBitrate: maxStreamingBitrate,
          subtitlePreferences: subtitlePreferences,
          skipIntroPreferences: skipIntroPreferences,
          danmakuPreferences: danmakuPreferences,
        );
        if (await coordinator.openOrSwitch(payload)) return;
        // The window could not be created. Fall through to the in-window page
        // below instead of returning: "Play did nothing" is the one failure
        // this path must never produce.
        debugPrint(
          '[AppRoutes] Player window unavailable, playing in the main window.',
        );
        if (context.mounted) {
          ScaffoldMessenger.maybeOf(
            context,
          )?.showSnackBar(const SnackBar(content: Text('独立播放窗口打不开，已在主窗口播放。')));
        }
      } catch (e) {
        debugPrint(
          '[AppRoutes] Failed to open playback in dedicated window, falling back: $e',
        );
      }
    }

    if (!context.mounted) return;
    return Navigator.of(context).push<void>(
      TheatricalIrisPageRoute(
        builder: (_) => PlaybackPage(
          account: account,
          item: item,
          plan: plan,
          queue: queue,
          hardwareDecodingMode: hardwareDecodingMode,
          maxStreamingBitrate: maxStreamingBitrate,
          subtitlePreferences: subtitlePreferences,
          skipIntroPreferences: skipIntroPreferences,
          danmakuPreferences: danmakuPreferences,
          runtime: runtime,
          isResumingFromMini: isResumingFromMini,
          enableMiniPlayer: enableMiniPlayer,
          longPressSpeed: longPressSpeed,
        ),
      ),
    );
  }

  /// Opens the works listing page for an actor/person.
  static Future<void> openPersonWorks(
    BuildContext context, {
    required AuthenticatedServer account,
    required MediaPerson person,
    required ValueChanged<MediaItem> onOpen,
  }) {
    final originRect = PeekMotionOrigin.lastTapRect;
    final avatarFlight = originRect == null
        ? null
        : PeekAvatarFlightConfig(
            originRect: originRect,
            destination: PersonWorksPage.avatarRectFor,
            originCornerRadius: PeekMotionOrigin.lastTapCornerRadius,
            destinationCornerRadius: AppRadius.value,
            originCardToken: PeekMotionOrigin.lastTapCardToken,
            allowReverseFlight: PeekMotionOrigin.lastTapAllowReverseFlight,
            avatar: PeekMediaImage(
              uri: person.imageUri,
              headers: person.imageHeaders,
              kind: PeekMediaImageKind.person,
              placeholderBackground: AppColors.surfaceHigh,
            ),
          );
    return Navigator.of(context).push<void>(
      PeekPageRoute(
        avatarFlight: avatarFlight,
        builder: (_) =>
            PersonWorksPage(account: account, person: person, onOpen: onOpen),
      ),
    );
  }

  /// Opens the duplicate media detection & cleaning page.
  static Future<void> openDedupe(
    BuildContext context, {
    required AuthenticatedServer? account,
    List<MediaItem> initialItems = const [],
    String? libraryId,
    String? libraryName,
  }) {
    return Navigator.of(context).push<void>(
      PeekPageRoute(
        builder: (_) => MediaDedupePage(
          account: account,
          initialItems: initialItems,
          libraryId: libraryId,
          libraryName: libraryName,
        ),
      ),
    );
  }
}
