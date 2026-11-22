import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:embyplayer/src/core/domain/media_item.dart';
import 'package:embyplayer/src/core/domain/playback_plan.dart';
import 'package:embyplayer/src/core/domain/server.dart';
import 'package:embyplayer/src/features/player/domain/player_window_payload.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:embyplayer/src/features/player/presentation/player_window_coordinator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PlayerWindowPayload samplePayload() {
    final account = AuthenticatedServer(
      server: DiscoveredServer(
        kind: ServerKind.jellyfin,
        name: 'Home',
        version: '10.11.0',
        serverId: 'srv-1',
        apiBaseUri: Uri.parse('http://127.0.0.1:8096'),
      ),
      userId: 'usr-1',
      userName: 'Alice',
      deviceId: 'dev-1',
      accessToken: 'tok-1',
    );
    const item = MediaItem(
      id: 'movie-1',
      name: 'Test Movie',
      kind: MediaItemKind.movie,
    );
    final plan = PlaybackPlan(
      itemId: item.id,
      mediaSourceId: 'src-1',
      playSessionId: 'sess-1',
      streamUri: Uri.parse('http://127.0.0.1:8096/Videos/movie-1/stream'),
      method: PlaybackMethod.directPlay,
      startPosition: const Duration(seconds: 30),
    );
    return PlayerWindowPayload(account: account, item: item, plan: plan);
  }

  test(
    'openOrSwitch returns false on non-Windows without mutating state',
    () async {
      final container = ProviderContainer(
        overrides: [
          playerWindowCoordinatorProvider.overrideWith(
            (ref) => PlayerWindowCoordinator(
              ref,
              isWindowsOverride: false,
              registerChannel: false,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final instance = container.read(playerWindowCoordinatorProvider);
      final opened = await instance.openOrSwitch(samplePayload());

      expect(opened, isFalse);
      expect(instance.hasActivePlayerWindow, isFalse);
      expect(container.read(globalPlaybackCoordinatorProvider).item, isNull);
    },
  );

  test(
    'openOrSwitch clears optimistic playback state when window creation throws',
    () async {
      final container = ProviderContainer(
        overrides: [
          playerWindowCoordinatorProvider.overrideWith(
            (ref) => PlayerWindowCoordinator(
              ref,
              isWindowsOverride: true,
              registerChannel: false,
              windowCreator: (_) async => throw Exception('multi-window boom'),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final coordinator = container.read(playerWindowCoordinatorProvider);
      final opened = await coordinator.openOrSwitch(samplePayload());

      expect(opened, isFalse);
      expect(coordinator.hasActivePlayerWindow, isFalse);
      final playback = container.read(globalPlaybackCoordinatorProvider);
      expect(playback.mode, PlaybackPresentationMode.hidden);
      expect(playback.playing, isFalse);
    },
  );

  test(
    'openOrSwitch switches existing window, falls back to recreate on error, and clears on double failure',
    () async {
      var createCalls = 0;
      var failCreates = false;
      var failSwitches = false;
      final invokedMethods = <String>[];

      final container = ProviderContainer(
        overrides: [
          playerWindowCoordinatorProvider.overrideWith(
            (ref) => PlayerWindowCoordinator(
              ref,
              isWindowsOverride: true,
              registerChannel: false,
              windowCreator: (_) async {
                createCalls += 1;
                if (failCreates) throw Exception('create failed');
                return WindowController.fromWindowId('win-$createCalls');
              },
              windowShower: (_) async {},
              channelInvoker: (method, [args]) async {
                invokedMethods.add(method);
                if (method == PlayerWindowProtocol.methodSwitchMedia &&
                    failSwitches) {
                  throw Exception('window closed');
                }
                return true;
              },
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final coordinator = container.read(playerWindowCoordinatorProvider);

      // 1. Initial create succeeds
      expect(await coordinator.openOrSwitch(samplePayload()), isTrue);
      expect(createCalls, 1);
      expect(coordinator.hasActivePlayerWindow, isTrue);

      // 2. Switching reuses window
      expect(await coordinator.openOrSwitch(samplePayload()), isTrue);
      expect(createCalls, 1);
      expect(invokedMethods.last, PlayerWindowProtocol.methodSwitchMedia);

      // 3. Switch error falls back to recreating the window once
      failSwitches = true;
      expect(await coordinator.openOrSwitch(samplePayload()), isTrue);
      expect(createCalls, 2);

      // 4. Both switch and recreate failing clears state and returns false
      failCreates = true;
      expect(await coordinator.openOrSwitch(samplePayload()), isFalse);
      expect(coordinator.hasActivePlayerWindow, isFalse);
      final playback = container.read(globalPlaybackCoordinatorProvider);
      expect(playback.mode, PlaybackPresentationMode.hidden);
      expect(playback.playing, isFalse);
    },
  );
}
