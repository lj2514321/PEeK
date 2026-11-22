import 'package:embyplayer/src/app/theme.dart';
import 'package:embyplayer/src/core/presentation/peek_keycap_badge.dart';
import 'package:embyplayer/src/features/player/domain/audio_enhancement_settings.dart';
import 'package:embyplayer/src/features/player/domain/audio_equalizer_settings.dart';
import 'package:embyplayer/src/core/domain/playback_plan.dart';
import 'package:embyplayer/src/core/domain/playback_settings.dart';
import 'package:embyplayer/src/features/player/domain/video_shader_preset.dart';
import 'package:embyplayer/src/features/player/presentation/audio_enhancement_sheet.dart';
import 'package:embyplayer/src/features/player/presentation/playback_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PeekKeycapBadge & PeekKeycapTooltip', () {
    testWidgets('renders keycap badge with Cascadia Mono styling', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(body: Center(child: PeekKeycapBadge('Space'))),
        ),
      );

      final textFinder = find.text('Space');
      expect(textFinder, findsOneWidget);
      final textWidget = tester.widget<Text>(textFinder);
      expect(textWidget.style?.fontFamily, 'Cascadia Mono');
      expect(textWidget.style?.fontWeight, FontWeight.w700);
    });

    testWidgets('auto-detects shortcut from message in PeekKeycapTooltip', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: Center(
              child: PeekKeycapTooltip(
                message: '播放（Space）',
                child: const Icon(Icons.play_arrow),
              ),
            ),
          ),
        ),
      );

      final tooltipFinder = find.byType(Tooltip);
      expect(tooltipFinder, findsOneWidget);
      final tooltip = tester.widget<Tooltip>(tooltipFinder);
      // When shortcut is present, richMessage is used
      expect(tooltip.richMessage, isNotNull);
      final span = tooltip.richMessage as TextSpan;
      expect(
        span.children?.any((c) => c is TextSpan && c.text == '播放'),
        isTrue,
      );
    });
  });

  group('PlaybackControls keycap tooltips', () {
    testWidgets('provides keycap tooltips for playback actions', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: PlaybackControls(
              title: '测试影片',
              method: PlaybackMethod.directPlay,
              quality: PlaybackBitrate.original,
              visible: true,
              playing: true,
              buffering: false,
              changingSource: false,
              sourceChangeLabel: '切换画质中',
              position: const Duration(minutes: 10),
              duration: const Duration(hours: 1),
              buffer: const Duration(minutes: 20),
              volume: 80,
              rate: 1,
              fullScreen: false,
              audioLabel: '英语',
              subtitleLabel: '关闭',
              chapters: const [],
              queueAvailable: false,
              canPrevious: false,
              canNext: false,
              onBack: () {},
              onPlayPause: () {},
              onSeekPreview: (_) {},
              onSeek: (_) {},
              onSeekBack: () {},
              onSeekForward: () {},
              onVolumeChanged: (_) {},
              onMute: () {},
              onRateChanged: (_) {},
              onAudio: () {},
              onSubtitle: () {},
              onChapters: () {},
              onPrevious: () {},
              onNext: () {},
              onEpisodes: () {},
              onAudioEnhancement: () {},
              onDiagnostics: () {},
              onQuality: () {},
              onFullScreen: () {},
            ),
          ),
        ),
      );

      // Verify tooltips with keycaps are wrapped with PeekKeycapTooltip
      expect(find.byType(PeekKeycapTooltip), findsWidgets);
      expect(find.byKey(const ValueKey('player-play-pause')), findsOneWidget);
      expect(find.byKey(const ValueKey('player-fullscreen')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('player-audio-enhancement')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('player-diagnostics')), findsOneWidget);
    });
  });

  group('AudioEnhancementSheet keycap header', () {
    testWidgets('renders keycap C badge and close tooltip in header', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: AudioEnhancementSheet(
              currentAudioMode: AudioEnhancementMode.off,
              currentToneMapping: ToneMappingAlgorithm.auto,
              currentShaderPreset: VideoShaderPreset.off,
              currentEqualizerSettings: AudioEqualizerSettings.initial(),
              onAudioModeChanged: (_) {},
              onToneMappingChanged: (_) {},
              onShaderPresetChanged: (_) {},
              onEqualizerSettingsChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('音画升维与调音控制台'), findsOneWidget);
      expect(find.widgetWithText(PeekKeycapBadge, 'C'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    });
  });
}
