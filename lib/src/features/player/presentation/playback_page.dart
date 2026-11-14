import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:embyplayer/src/app/app_chrome.dart';
import 'package:embyplayer/src/app/glass.dart';
import 'package:embyplayer/src/app/theme.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:embyplayer/src/core/network/network_providers.dart';
import 'package:embyplayer/src/core/presentation/peek_motion.dart';
import 'package:embyplayer/src/core/presentation/peek_smooth_scroll.dart';
import 'package:embyplayer/src/core/presentation/peek_border_beam.dart';
import 'package:embyplayer/src/features/player/data/external_player_service.dart';
import 'package:embyplayer/src/features/player/data/playback_diagnostic_log.dart';
import 'package:embyplayer/src/features/player/data/playback_diagnostics_service.dart';
import 'package:embyplayer/src/features/player/data/playback_service.dart';
import 'package:embyplayer/src/features/player/data/windows_media_session.dart';
import 'package:embyplayer/src/features/player/domain/playback_diagnostics.dart';
import 'package:embyplayer/src/features/player/domain/playback_plan.dart';
import 'package:embyplayer/src/features/player/domain/playback_queue.dart';
import 'package:embyplayer/src/features/player/domain/playback_settings.dart';
import 'package:embyplayer/src/features/player/domain/playback_source_transition.dart';
import 'package:embyplayer/src/features/player/presentation/playback_controls.dart';
import 'package:embyplayer/src/features/player/presentation/playback_diagnostics_panel.dart';
import 'package:embyplayer/src/features/player/presentation/playback_interaction_coordinator.dart';
import 'package:embyplayer/src/features/player/presentation/playback_quality_sheet.dart';
import 'package:embyplayer/src/features/player/presentation/playback_runtime.dart';
import 'package:embyplayer/src/features/player/presentation/online_subtitle_dialog.dart';
import 'package:embyplayer/src/features/player/presentation/playback_drop_target.dart';
import 'package:embyplayer/src/features/player/domain/audio_enhancement_settings.dart';
import 'package:embyplayer/src/features/player/domain/audio_equalizer_settings.dart';
import 'package:embyplayer/src/features/player/domain/video_shader_preset.dart';
import 'package:embyplayer/src/features/player/data/shader_manager_service.dart';
import 'package:embyplayer/src/features/player/presentation/audio_enhancement_sheet.dart';
import 'package:embyplayer/src/features/player/presentation/playback_pip_controller.dart';
import 'package:embyplayer/src/features/player/presentation/global_playback_coordinator.dart';
import 'package:embyplayer/src/features/analytics/data/viewing_history_store.dart';
import 'package:embyplayer/src/features/danmaku/data/dandanplay_service.dart';
import 'package:embyplayer/src/features/danmaku/presentation/danmaku_overlay.dart';
import 'package:embyplayer/src/features/danmaku/presentation/danmaku_settings_sheet.dart';
import 'package:embyplayer/src/features/scrobble/data/bangumi_scrobble_service.dart';
import 'package:embyplayer/src/features/scrobble/data/bangumi_store.dart';
import 'package:embyplayer/src/features/scrobble/domain/bangumi_profile.dart';
import 'package:embyplayer/src/features/player/domain/smart_intro_skipper.dart';
import 'package:embyplayer/src/features/player/presentation/skip_intro_overlay.dart';
import 'package:embyplayer/src/features/servers/data/media_library_service.dart';
import 'package:embyplayer/src/features/servers/domain/media_item.dart';
import 'package:embyplayer/src/features/servers/domain/server.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

class PlaybackPage extends ConsumerStatefulWidget {
  const PlaybackPage({
    super.key,
    required this.account,
    required this.item,
    required this.plan,
    this.queue,
    this.hardwareDecodingMode = HardwareDecodingMode.automatic,
    this.maxStreamingBitrate = PlaybackBitrate.original,
    this.subtitlePreferences = const SubtitlePreferences(),
    this.skipIntroPreferences = const SkipIntroPreferences(),
    this.danmakuPreferences = const DanmakuPreferences(),
    this.runtime,
    this.isResumingFromMini = false,
    this.enableMiniPlayer = true,
    this.longPressSpeed = 2.0,
    this.onProgressUpdated,
    this.onItemChanged,
    this.onWindowClosed,
    this.onMinimize,
    this.onMinimizeToMini,
    this.onToggleMaximize,
    this.onToggleAlwaysOnTop,
    this.isAlwaysOnTop = false,
    this.isMaximized = false,
  });

  final AuthenticatedServer? account;
  final MediaItem item;
  final PlaybackPlan plan;
  final PlaybackQueue? queue;
  final HardwareDecodingMode hardwareDecodingMode;
  final PlaybackBitrate maxStreamingBitrate;
  final SubtitlePreferences subtitlePreferences;
  final SkipIntroPreferences skipIntroPreferences;
  final DanmakuPreferences danmakuPreferences;
  final PlaybackRuntime? runtime;
  final bool isResumingFromMini;
  final bool enableMiniPlayer;
  final double longPressSpeed;
  final void Function(Duration position, Duration duration, bool playing)?
  onProgressUpdated;
  final void Function(MediaItem item, PlaybackPlan plan)? onItemChanged;
  final VoidCallback? onWindowClosed;
  final VoidCallback? onMinimize;
  final VoidCallback? onMinimizeToMini;
  final VoidCallback? onToggleMaximize;
  final VoidCallback? onToggleAlwaysOnTop;
  final bool isAlwaysOnTop;
  final bool isMaximized;

  @override
  ConsumerState<PlaybackPage> createState() => PlaybackPageState();
}

class PlaybackPageState extends ConsumerState<PlaybackPage> {
  late final PlaybackRuntime _runtime =
      widget.runtime ??
      MediaKitPlaybackRuntime(decodingMode: widget.hardwareDecodingMode);
  late final PlaybackInteractionCoordinator _interactions;
  late PlaybackPlan _plan = widget.plan;
  late MediaItem _item = widget.item;
  late PlaybackQueue? _queue = widget.queue;

  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _progressTimer;
  Timer? _nextEpisodeTimer;
  Timer? _diagnosticsTimer;
  Timer? _subtitleSettingsTimer;
  Timer? _systemTimelineTimer;
  Timer? _systemVolumeRetryTimer;
  late final PlaybackDiagnosticLog _diagnosticLog;
  late final SystemMediaSession _systemMediaSession;
  late final PlaybackService _playbackService;
  late final GlobalPlaybackCoordinator _playbackCoordinator;
  late final MediaLibraryService _mediaLibrary;
  final PlaybackDiagnosticsService _diagnosticsService =
      const PlaybackDiagnosticsService();
  bool _minimized = false;

  Duration _position = Duration.zero;

  Duration get currentPosition =>
      _position > Duration.zero ? _position : _runtime.position;
  MediaItem get currentItem => _item;
  PlaybackPlan get currentPlan => _plan;
  PlaybackQueue? get currentQueue => _queue;
  bool get isPlaying => _playing;
  PlaybackBitrate get maxStreamingBitrate => _maxStreamingBitrate;
  SubtitlePreferences get subtitlePreferences => _subtitlePreferences;
  SkipIntroPreferences get skipIntroPreferences => _skipIntroPreferences;
  DanmakuPreferences get danmakuPreferences => _danmakuPreferences;
  Future<void> pause() => _runtime.pause();
  Future<void> resume() => _runtime.play();
  Future<void> seek(Duration position) => _seek(position);
  Future<void> disposePlayer() => _disposePlayer();
  Duration _duration = Duration.zero;
  Duration _buffer = Duration.zero;
  Duration? _previewPosition;
  late final ValueNotifier<_PlaybackTimeline> _timelineNotifier;
  Tracks _tracks = const Tracks();
  Track _track = const Track();
  double _volume = 100;
  double _lastAudibleVolume = 100;
  double _rate = 1;
  int? _selectedAudioStreamIndex;
  int? _selectedSubtitleStreamIndex;
  bool _subtitlesDisabled = false;
  bool _playing = false;
  bool _buffering = false;
  bool _reportedStarted = false;
  bool _reportedStopped = false;
  bool _playerDisposed = false;
  bool _systemMediaAvailable = false;
  bool _systemVolumeLinked = false;
  bool _systemMediaDisposed = false;
  bool _closing = false;
  bool _changingSource = false;
  String _sourceChangeLabel = '正在切换媒体';
  bool _fullScreen = false;
  bool _wasMaximizedBeforeFullscreen = false;
  bool _diagnosticsVisible = false;
  bool _diagnosticsLoading = false;
  bool _diagnosticsReading = false;
  String? _error;
  PlaybackDiagnosticsSnapshot? _diagnostics;
  int? _nextEpisodeCountdown;
  int _systemVolumeBindAttempts = 0;
  late PlaybackBitrate _maxStreamingBitrate = widget.maxStreamingBitrate;
  late SubtitlePreferences _subtitlePreferences = widget.subtitlePreferences;
  late SkipIntroPreferences _skipIntroPreferences = widget.skipIntroPreferences;
  late DanmakuPreferences _danmakuPreferences = widget.danmakuPreferences;
  late bool _enableMiniPlayer = widget.enableMiniPlayer;
  late double _longPressSpeed = widget.longPressSpeed;
  IntroOutroRange? _currentIntroOutro;
  IntroOutroKind? _dismissedKindForCurrentEpisode;
  Timer? _autoSkipTimer;
  int? _autoSkipCountdown;
  Timer? _danmakuSettingsTimer;
  bool _speedModeActive = false;
  bool _speedForward = true;
  double _savedNormalRate = 1.0;
  Timer? _keyHoldTimer;
  Timer? _rewindTimer;
  LogicalKeyboardKey? _holdingKey;
  bool _wokeControlsOnPointerDown = false;
  bool _cursorMoving = false;
  Timer? _cursorHideTimer;
  late final FocusNode _pageFocusNode = FocusNode(
    debugLabel: 'PlaybackPageFocus',
  );

  static const _autoNextSeconds = 8;

  bool get _controlsVisible => _interactions.controlsVisible;

  bool get _effectiveCursorVisible =>
      _controlsVisible || _diagnosticsVisible || _cursorMoving;

  bool get _remotePlayback => widget.account != null && !_item.isLocal;

  Duration get _effectiveDuration {
    if (_duration > Duration.zero) return _duration;
    return _plan.duration ?? Duration.zero;
  }

  void _ensureFocused() {
    if (!mounted || _closing) return;
    if (!_pageFocusNode.hasFocus) {
      _pageFocusNode.requestFocus();
    }
  }

  @override
  void initState() {
    super.initState();
    _pageFocusNode.requestFocus();
    _diagnosticLog = ref.read(playbackDiagnosticLogProvider);
    _systemMediaSession = ref.read(windowsMediaSessionProvider)();
    _playbackService = ref.read(playbackServiceProvider);
    _playbackCoordinator = ref.read(globalPlaybackCoordinatorProvider.notifier);
    _mediaLibrary = ref.read(mediaLibraryProvider);
    AppChrome.enterImmersive();
    unawaited(_fetchDanmaku());
    unawaited(_initBangumi());
    _duration = widget.plan.duration ?? Duration.zero;
    _position =
        widget.isResumingFromMini &&
            widget.runtime != null &&
            widget.runtime!.position > Duration.zero
        ? widget.runtime!.position
        : widget.plan.startPosition;
    _playing = widget.isResumingFromMini
        ? (widget.runtime?.playing ?? false)
        : false;
    _reportedStarted = widget.isResumingFromMini;
    _timelineNotifier = ValueNotifier(
      _PlaybackTimeline(
        position: _position,
        duration: _effectiveDuration,
        buffer: _buffer,
      ),
    );
    _selectedAudioStreamIndex = widget.plan.audioStreamIndex;
    _selectedSubtitleStreamIndex = widget.plan.subtitleStreamIndex;
    _subtitlesDisabled = widget.plan.subtitleStreamIndex == null;
    _interactions = PlaybackInteractionCoordinator(
      canShowControls: () => !_diagnosticsVisible,
      canAutoHideControls: () =>
          _playing &&
          !_changingSource &&
          _error == null &&
          !_diagnosticsVisible,
      isActive: () => mounted && !_closing && !_playerDisposed,
      onControlsShown: () => _publishTimeline(force: true),
      onControlsVisibilityChanged: () {
        if (mounted) {
          if (!_interactions.controlsVisible) {
            _cursorMoving = false;
            _cursorHideTimer?.cancel();
          }
          setState(() {});
          _ensureFocused();
        }
      },
    );
    _listenToPlayer();
    Future<void>.microtask(_initializeSystemMedia);
    Future<void>.microtask(_loadPlaybackSettings);
    Future<void>.microtask(_openInitialMedia);
    Future<void>.microtask(() {
      if (mounted) {
        _playbackCoordinator.registerActivePlayback(
          account: widget.account,
          item: widget.item,
          plan: widget.plan,
          queue: widget.queue,
          runtime: _runtime,
          initialPosition: _position,
        );
      }
    });
  }

  Future<void> _loadPlaybackSettings() async {
    try {
      final settings = await ref.read(playbackSettingsStoreProvider).read();
      if (mounted) {
        setState(() {
          _enableMiniPlayer = settings.enableMiniPlayer;
          _skipIntroPreferences = settings.skipIntroPreferences;
          _danmakuPreferences = settings.danmakuPreferences;
          _longPressSpeed = settings.longPressSpeed;
        });
      }
    } catch (_) {}
  }

  DateTime _lastProgressUpdatedTime = DateTime.fromMillisecondsSinceEpoch(0);

  void _notifyProgressUpdated({bool immediate = false}) {
    if (widget.onProgressUpdated == null) return;
    final now = DateTime.now();
    if (immediate ||
        now.difference(_lastProgressUpdatedTime) >=
            const Duration(milliseconds: 500)) {
      _lastProgressUpdatedTime = now;
      widget.onProgressUpdated!(_position, _effectiveDuration, _playing);
    }
  }

  void _listenToPlayer() {
    _subscriptions.addAll([
      _runtime.playingStream.listen(_playingChanged),
      _runtime.positionStream.listen((value) {
        if (mounted && _previewPosition == null) {
          if (value > Duration.zero || _position == Duration.zero) {
            _position = value;
          }
          _publishTimeline();
          _scheduleSystemTimelineSync();
          _checkIntroOutro(_position);
          _checkBangumiScrobble(_position);
          _notifyProgressUpdated();
        }
      }),
      _runtime.durationStream.listen((value) {
        if (mounted && value > Duration.zero) {
          _duration = value;
          _publishTimeline();
          _scheduleSystemTimelineSync(immediate: true);
          _notifyProgressUpdated(immediate: true);
        }
      }),
      _runtime.bufferStream.listen((value) {
        if (mounted) {
          _buffer = value;
          _publishTimeline();
        }
      }),
      _runtime.bufferingStream.listen((value) {
        if (mounted) {
          setState(() => _buffering = value);
          _syncSystemPlayback();
        }
      }),
      _runtime.volumeStream.listen((value) {
        if (!mounted || _systemVolumeLinked) return;
        if (value > 0) _lastAudibleVolume = value;
        setState(() => _volume = value);
      }),
      _runtime.rateStream.listen((value) {
        if (mounted) setState(() => _rate = value);
      }),
      _runtime.tracksStream.listen((value) {
        if (mounted) setState(() => _tracks = value);
      }),
      _runtime.trackStream.listen((value) {
        if (mounted) setState(() => _track = value);
      }),
      _runtime.completedStream.listen((completed) {
        if (completed) _finishCompletedPlayback();
      }),
      _runtime.errorStream.listen((message) {
        if (mounted && message.isNotEmpty) {
          _writeDiagnosticLog('player_error', fields: {'message': message});
          setState(() => _error = '播放器无法继续播放：$message');
          _showControls();
        }
      }),
    ]);
  }

  Future<void> _initializeSystemMedia() async {
    final available = await _systemMediaSession.initialize(
      onCommand: _handleSystemMediaCommand,
      onVolumeChanged: _handleSystemVolumeChanged,
      onVolumeSessionDisconnected: _handleSystemVolumeDisconnected,
    );
    if (!mounted || _closing || _systemMediaDisposed) {
      await _systemMediaSession.dispose();
      return;
    }
    _systemMediaAvailable = available;
    if (!available) return;
    _syncSystemMetadata();
    _syncSystemPlayback();
    _scheduleSystemTimelineSync(immediate: true);
    unawaited(_bindSystemVolume(resetAttempts: true));
  }

  Future<void> _handleSystemMediaCommand(SystemMediaCommand command) async {
    if (!mounted || _closing || _playerDisposed) return;
    switch (command.type) {
      case SystemMediaCommandType.play:
        if (!_playing) await _runtime.play();
      case SystemMediaCommandType.pause:
        if (_playing) await _runtime.pause();
      case SystemMediaCommandType.next:
        final queue = _queue;
        if (queue != null && queue.hasNext) {
          await _playQueueIndex(queue.currentIndex + 1);
        }
      case SystemMediaCommandType.previous:
        final queue = _queue;
        if (queue != null && queue.hasPrevious) {
          await _playQueueIndex(queue.currentIndex - 1);
        }
      case SystemMediaCommandType.stop:
        await _close();
      case SystemMediaCommandType.seek:
        final position = command.position;
        if (position != null) await _seek(position, showControls: false);
    }
  }

  void _handleSystemVolumeChanged(SystemAudioVolume volume) {
    if (!mounted || _closing || !_systemVolumeLinked) return;
    final effective = volume.effectiveLevel;
    if (effective > 0) _lastAudibleVolume = volume.level;
    setState(() => _volume = effective);
  }

  void _handleSystemVolumeDisconnected() {
    if (!mounted || _closing) return;
    _systemVolumeLinked = false;
    _systemVolumeBindAttempts = 0;
    _systemVolumeRetryTimer?.cancel();
    _systemVolumeRetryTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(_bindSystemVolume()),
    );
  }

  Future<void> _bindSystemVolume({bool resetAttempts = false}) async {
    if (!_systemMediaAvailable || _systemMediaDisposed || _closing) return;
    if (resetAttempts) _systemVolumeBindAttempts = 0;
    _systemVolumeRetryTimer?.cancel();
    final volume = await _systemMediaSession.bindVolume();
    if (!mounted || _closing || _systemMediaDisposed) return;
    if (volume == null) {
      _systemVolumeLinked = false;
      if (_systemVolumeBindAttempts >= 5) return;
      _systemVolumeBindAttempts++;
      final delay = Duration(
        milliseconds: (350 * _systemVolumeBindAttempts).clamp(350, 1800),
      );
      _systemVolumeRetryTimer = Timer(
        delay,
        () => unawaited(_bindSystemVolume()),
      );
      return;
    }

    _systemVolumeLinked = true;
    _systemVolumeBindAttempts = 0;
    await _runtime.setVolume(100);
    if (!mounted || _closing) return;
    final effective = volume.effectiveLevel;
    if (effective > 0) _lastAudibleVolume = volume.level;
    setState(() => _volume = effective);
  }

  void _syncSystemMetadata() {
    if (!_systemMediaAvailable || _systemMediaDisposed) return;
    final episode = _item.parentIndexNumber != null && _item.indexNumber != null
        ? 'S${_item.parentIndexNumber!.toString().padLeft(2, '0')}'
              'E${_item.indexNumber!.toString().padLeft(2, '0')}'
        : null;
    final subtitle = [
      ?_item.seriesName,
      ?episode,
      if (_item.seriesName == null && _item.productionYear != null)
        '${_item.productionYear}',
    ].join(' · ');
    unawaited(
      _systemMediaSession.updateMetadata(
        SystemMediaMetadata(
          title: _item.name,
          subtitle: subtitle.isEmpty ? null : subtitle,
          artworkUri: _item.imageUri,
          artworkHeaders: _item.imageHeaders,
        ),
      ),
    );
  }

  void _syncSystemPlayback() {
    if (!_systemMediaAvailable || _systemMediaDisposed) return;
    final state = _changingSource || _buffering
        ? SystemMediaPlaybackState.changing
        : _playing
        ? SystemMediaPlaybackState.playing
        : SystemMediaPlaybackState.paused;
    final queue = _queue;
    unawaited(
      _systemMediaSession.updatePlayback(
        state: state,
        canPrevious: queue?.hasPrevious ?? false,
        canNext: queue?.hasNext ?? false,
      ),
    );
  }

  void _scheduleSystemTimelineSync({bool immediate = false}) {
    if (!_systemMediaAvailable || _systemMediaDisposed) return;
    if (immediate) {
      _systemTimelineTimer?.cancel();
      _syncSystemTimeline();
      return;
    }
    if (_systemTimelineTimer?.isActive ?? false) return;
    _systemTimelineTimer = Timer(
      const Duration(milliseconds: 750),
      _syncSystemTimeline,
    );
  }

  void _syncSystemTimeline() {
    if (!_systemMediaAvailable || _systemMediaDisposed) return;
    unawaited(
      _systemMediaSession.updateTimeline(
        position: _position,
        duration: _effectiveDuration,
        playbackRate: _rate,
      ),
    );
  }

  Future<void> _openInitialMedia() async {
    // If runtime was already created and active (e.g. expanding from floating mini-player),
    // DO NOT re-open the media or reset position! Just synchronize state!
    if (widget.isResumingFromMini) {
      _writeDiagnosticLog('playback_resumed_from_mini');
      if (_runtime.position > Duration.zero) {
        _position = _runtime.position;
      }
      _playing = _runtime.playing;
      _duration = widget.plan.duration ?? _effectiveDuration;
      _publishTimeline();
      if (_remotePlayback) _startProgressTimer();
      _syncSystemMetadata();
      _syncSystemPlayback();
      _scheduleSystemTimelineSync(immediate: true);
      unawaited(_bindSystemVolume(resetAttempts: true));
      return;
    }

    try {
      await _openMedia(_plan, play: true);
      _writeDiagnosticLog('playback_opened');
      await _safeReportStarted();
      if (_remotePlayback) _startProgressTimer();
      _syncSystemMetadata();
      _syncSystemPlayback();
      _scheduleSystemTimelineSync(immediate: true);
      unawaited(_bindSystemVolume(resetAttempts: true));
    } catch (error) {
      _writeDiagnosticLog(
        'playback_open_failed',
        fields: {'message': error.toString()},
      );
      if (mounted && _remotePlayback) {
        unawaited(_handlePlaybackNetworkError(error));
      } else if (mounted) {
        setState(() => _error = '无法打开媒体：$error');
      }
    }
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(
      const Duration(milliseconds: 3500),
      (_) => _safeReportProgress('TimeUpdate'),
    );
  }

  Future<void> _openMedia(
    PlaybackPlan plan, {
    required bool play,
    Duration? startPosition,
  }) async {
    await _runtime.open(plan, play: play, startPosition: startPosition);
    await _applySubtitleDelay();
    await _applyCombinedAudioFilters();
    await _runtime.setToneMapping(_toneMappingAlgorithm.mpvValue);
    if (_videoShaderPreset != VideoShaderPreset.off) {
      await _applyShaderPreset(_videoShaderPreset);
    }
  }

  void _playingChanged(bool playing) {
    if (!mounted) return;
    setState(() => _playing = playing);
    if (playing) {
      _scheduleControlsHide();
    } else {
      _interactions.cancelControlsHide();
      _interactions.showControls();
    }
    if (_reportedStarted && !_closing && !_changingSource) {
      _safeReportProgress(playing ? 'Unpause' : 'Pause');
    }
    _syncSystemPlayback();
    _notifyProgressUpdated(immediate: true);
  }

  void _showControls() {
    _cursorHideTimer?.cancel();
    _cursorMoving = false;
    _interactions.showControls();
  }

  void _toggleControlsVisibility() {
    _interactions.toggleControls(playing: _playing);
  }

  void _scheduleControlsHide() {
    _interactions.scheduleControlsHide();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons == kPrimaryMouseButton) {
      if (!_controlsVisible && !_diagnosticsVisible) {
        _wokeControlsOnPointerDown = true;
        _ensureFocused();
        _showControls();
      } else {
        _wokeControlsOnPointerDown = false;
      }
    }
  }

  void _onPointerEnter(PointerEnterEvent event) {
    _ensureFocused();
    _cursorHideTimer?.cancel();
    if (!_cursorMoving) {
      setState(() {
        _cursorMoving = true;
      });
    }
    if (!_controlsVisible && !_diagnosticsVisible) {
      _scheduleCursorHide();
    }
    if (_controlsVisible && !_diagnosticsVisible) {
      _scheduleControlsHide();
    }
  }

  void _onPointerHover(PointerHoverEvent event) {
    _ensureFocused();
    if (_diagnosticsVisible) return;

    // 鼠标指针在鼠标移动时取消隐身
    if (event.delta.distance > 0.5) {
      _cursorHideTimer?.cancel();
      if (!_cursorMoving) {
        setState(() {
          _cursorMoving = true;
        });
      }
      if (!_controlsVisible) {
        _scheduleCursorHide();
      }
    }

    if (!_controlsVisible) {
      // 移动鼠标不唤醒 UI 控制栏，仅左键单击唤醒
      return;
    }

    // 控制栏已处于显示状态时，指针移动正常维持显示（刷新自动隐藏计时器）
    if (event.delta.distance > 1.5) {
      _scheduleControlsHide();
    }
  }

  void _scheduleCursorHide() {
    _cursorHideTimer?.cancel();
    final delay = AppMotion.isTest
        ? const Duration(milliseconds: 100)
        : const Duration(milliseconds: 2500);
    _cursorHideTimer = Timer(delay, () {
      if (mounted && !_controlsVisible && !_diagnosticsVisible) {
        setState(() {
          _cursorMoving = false;
        });
      }
    });
  }

  void _onPointerExit(PointerExitEvent event) {
    _cursorHideTimer?.cancel();
    if (_cursorMoving) {
      setState(() {
        _cursorMoving = false;
      });
    }
  }

  Future<void> _togglePlayPause() async {
    _showControls();
    await _runtime.playOrPause();
  }

  void _previewSeek(Duration position) {
    _showControls();
    _previewPosition = _clampPosition(position);
    _publishTimeline();
  }

  Future<void> _seek(Duration position, {bool showControls = true}) async {
    _interactions.cancelPendingSeek();
    final target = _clampPosition(position);
    _position = target;
    _previewPosition = null;
    _publishTimeline();
    await _runtime.seek(target);
    await _safeReportProgress('TimeUpdate');
    _scheduleSystemTimelineSync(immediate: true);
    _notifyProgressUpdated(immediate: true);
    if (showControls) _showControls();
  }

  Future<void> _seekRelative(Duration offset) {
    final base =
        _interactions.pendingSeekTarget ?? _previewPosition ?? _position;
    final target = _interactions.queueRelativeSeek(
      base: base,
      offset: offset,
      duration: _effectiveDuration,
      commit: _runtime.seek,
      afterCommitted: () async {
        await _safeReportProgress('TimeUpdate');
        _scheduleSystemTimelineSync(immediate: true);
        _notifyProgressUpdated(immediate: true);
      },
    );
    _position = target;
    _previewPosition = null;
    _publishTimeline();
    _notifyProgressUpdated(immediate: true);
    return Future<void>.value();
  }

  void _publishTimeline({bool force = false}) {
    if (!force && _playing && !_controlsVisible) return;
    final next = _PlaybackTimeline(
      position: _previewPosition ?? _position,
      duration: _effectiveDuration,
      buffer: _buffer,
    );
    if (_timelineNotifier.value != next) {
      _timelineNotifier.value = next;
    }
  }

  Duration _clampPosition(Duration value) {
    final duration = _effectiveDuration;
    if (value < Duration.zero) return Duration.zero;
    if (duration > Duration.zero && value > duration) return duration;
    return value;
  }

  Future<void> _setVolume(double value) async {
    _showControls();
    final normalized = value.clamp(0, 100).toDouble();
    if (normalized > 0) _lastAudibleVolume = normalized;
    setState(() => _volume = normalized);
    if (_systemVolumeLinked) {
      await _systemMediaSession.setVolume(normalized);
    } else {
      await _runtime.setVolume(normalized);
    }
  }

  Future<void> _adjustVolume(double delta) {
    return _setVolume(_volume + delta);
  }

  Future<void> _toggleMute() {
    return _setVolume(_volume <= 0 ? _lastAudibleVolume.clamp(1, 100) : 0);
  }

  Future<void> _setRate(double value) async {
    _showControls();
    setState(() => _rate = value);
    await _runtime.setRate(value);
    await _safeReportProgress('PlaybackRateChange');
    _scheduleSystemTimelineSync(immediate: true);
  }

  void _startSpeedPlayback({required bool forward}) {
    if (_speedModeActive) return;
    _savedNormalRate = _rate;
    setState(() {
      _speedModeActive = true;
      _speedForward = forward;
    });

    if (forward) {
      _runtime.setRate(_longPressSpeed);
    } else {
      _rewindTimer?.cancel();
      _rewindTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!_speedModeActive || !mounted) {
          _rewindTimer?.cancel();
          return;
        }
        unawaited(_seekRelative(const Duration(seconds: -3)));
      });
    }
  }

  void _stopSpeedPlayback() {
    if (!_speedModeActive) return;
    _rewindTimer?.cancel();
    _rewindTimer = null;
    final restoreRate = _savedNormalRate;
    setState(() {
      _speedModeActive = false;
    });
    _runtime.setRate(restoreRate);
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isRight =
        key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyL;
    final isLeft =
        key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyJ;

    if (!isRight && !isLeft) {
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent) {
      if (_holdingKey != key) {
        _holdingKey = key;
        _keyHoldTimer?.cancel();
        _keyHoldTimer = Timer(const Duration(milliseconds: 300), () {
          _startSpeedPlayback(forward: isRight);
        });
      }
      return KeyEventResult.handled;
    } else if (event is KeyRepeatEvent) {
      if (_holdingKey == key &&
          !_speedModeActive &&
          (_keyHoldTimer == null || !_keyHoldTimer!.isActive)) {
        _startSpeedPlayback(forward: isRight);
      }
      return KeyEventResult.handled;
    } else if (event is KeyUpEvent) {
      if (_holdingKey == key) {
        _holdingKey = null;
        final timerWasPending = _keyHoldTimer?.isActive ?? false;
        _keyHoldTimer?.cancel();
        _keyHoldTimer = null;

        if (_speedModeActive) {
          _stopSpeedPlayback();
        } else if (timerWasPending) {
          unawaited(_seekRelative(Duration(seconds: isRight ? 10 : -10)));
        }
      }
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> _toggleFullScreen() async {
    _showControls();
    if (!Platform.isWindows) return;
    final next = !_fullScreen;
    try {
      await _setNativeFullScreen(next);
      if (mounted) setState(() => _fullScreen = next);
    } on Object catch (error) {
      try {
        await _restoreFramelessWindow();
      } on Object {
        // Keep the original fullscreen error as the actionable failure.
      }
      if (mounted) setState(() => _error = '无法切换全屏：$error');
    }
  }

  Future<void> _setNativeFullScreen(bool fullScreen) async {
    if (!Platform.isWindows) return;
    if (fullScreen) {
      final isMaximized = await windowManager.isMaximized();
      _wasMaximizedBeforeFullscreen = isMaximized;
      if (isMaximized) {
        // Unmaximize first so window_manager captures clean, unmaximized bounds
        // and does not leave flutter_view clipped in a broken maximized state when restoring.
        await windowManager.unmaximize();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      // window_manager does not resize an already-frameless window when its
      // fullscreen API is called. Temporarily restore its hidden-titlebar
      // mode so the plugin can capture the window bounds and fill the monitor.
      await windowManager.setTitleBarStyle(
        TitleBarStyle.hidden,
        windowButtonVisibility: false,
      );
      await windowManager.setFullScreen(true);
      await windowManager.setHasShadow(false);
      return;
    }
    await windowManager.setFullScreen(false);
    await _restoreFramelessWindow();
    if (_wasMaximizedBeforeFullscreen) {
      _wasMaximizedBeforeFullscreen = false;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await windowManager.maximize();
    }
  }

  Future<void> _restoreFramelessWindow() async {
    await windowManager.setAsFrameless();
    await windowManager.setHasShadow(false);
  }

  Future<void> _handleEscape() async {
    if (_diagnosticsVisible) {
      _closeDiagnostics();
      return;
    }
    if (_fullScreen) {
      await _toggleFullScreen();
      return;
    }
    if (_isPip || WindowPipController.instance.isPip) {
      await _togglePip();
      return;
    }
    if (_enableMiniPlayer) {
      await _minimize();
    } else {
      await _close();
    }
  }

  void _toggleDiagnostics() {
    if (_diagnosticsVisible) {
      _closeDiagnostics();
      return;
    }
    _interactions.cancelControlsHide();
    _interactions.hideControls(force: true);
    setState(() {
      _diagnosticsVisible = true;
    });
    _writeDiagnosticLog('diagnostics_opened');
    unawaited(_refreshDiagnostics());
    _diagnosticsTimer?.cancel();
    _diagnosticsTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => unawaited(_refreshDiagnostics()),
    );
  }

  void _closeDiagnostics() {
    _diagnosticsTimer?.cancel();
    _diagnosticsTimer = null;
    if (!mounted) return;
    setState(() {
      _diagnosticsVisible = false;
      _diagnosticsLoading = false;
    });
    _showControls();
  }

  Future<void> _refreshDiagnostics() async {
    if (!_diagnosticsVisible ||
        _diagnosticsReading ||
        _playerDisposed ||
        _closing) {
      return;
    }
    _diagnosticsReading = true;
    if (mounted) setState(() => _diagnosticsLoading = true);
    final video = _track.video;
    final audio = _track.audio;
    try {
      final snapshot = await _diagnosticsService.collect(
        readProperty: _readMpvProperty,
        plan: _plan,
        requestedDecodingMode: widget.hardwareDecodingMode,
        serverKind: widget.account?.server.kind.name ?? 'local',
        serverVersion: widget.account?.server.version ?? 'device',
        position: _position,
        bufferedUntil: _buffer,
        buffering: _buffering,
        videoCodec: video.codec,
        audioCodec: audio.codec,
        fallbackWidth: video.w,
        fallbackHeight: video.h,
        fallbackFrameRate: video.fps,
        fallbackVideoBitrate: video.bitrate,
        fallbackAudioBitrate: audio.bitrate,
      );
      if (mounted && _diagnosticsVisible) {
        setState(() => _diagnostics = snapshot);
      }
    } finally {
      _diagnosticsReading = false;
      if (mounted) setState(() => _diagnosticsLoading = false);
    }
  }

  Future<String?> _readMpvProperty(String property) async {
    if (_playerDisposed) return null;
    return _runtime.readNativeProperty(property);
  }

  Future<void> _applySubtitleDelay() async {
    if (_playerDisposed) return;
    try {
      await _runtime.setSubtitleDelay(_subtitlePreferences.delay);
    } on Object {
      // Subtitle styling remains available if the native delay is unsupported.
    }
  }

  void _updateSubtitlePreferences(SubtitlePreferences preferences) {
    if (_subtitlePreferences == preferences) return;
    setState(() => _subtitlePreferences = preferences);
    unawaited(_applySubtitleDelay());
    _subtitleSettingsTimer?.cancel();
    _subtitleSettingsTimer = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_persistPlaybackPreferences()),
    );
  }

  bool _isPip = false;
  final _dandanService = DandanPlayService();
  List<DanmakuItem> _danmakuItems = const [];
  AudioEnhancementMode _audioEnhancementMode = AudioEnhancementMode.off;
  ToneMappingAlgorithm _toneMappingAlgorithm = ToneMappingAlgorithm.auto;
  VideoShaderPreset _videoShaderPreset = VideoShaderPreset.off;
  AudioEqualizerSettings _equalizerSettings = AudioEqualizerSettings.initial();
  final _shaderManagerService = ShaderManagerService();
  bool _bangumiScrobbled = false;
  BangumiProfile? _bangumiProfile;
  int? _bangumiSubjectId;
  final _bangumiService = BangumiScrobbleService();
  final _bangumiStore = BangumiStore();

  Future<void> _initBangumi() async {
    try {
      _bangumiProfile = await _bangumiStore.readProfile();
      if (_bangumiProfile != null && _bangumiProfile!.autoScrobble) {
        final query = _item.seriesName ?? _item.name;
        _bangumiSubjectId = await _bangumiService.searchSubjectId(query);
      }
    } catch (_) {}
  }

  void _checkBangumiScrobble(Duration position) {
    if (_bangumiScrobbled ||
        _bangumiProfile == null ||
        !_bangumiProfile!.autoScrobble) {
      return;
    }
    if (_bangumiSubjectId == null || _duration <= Duration.zero) return;

    final progress = position.inMilliseconds / _duration.inMilliseconds;
    if (progress >= 0.8) {
      _bangumiScrobbled = true;
      final epNumber = _item.indexNumber ?? 1;
      _bangumiService
          .scrobbleEpisode(
            subjectId: _bangumiSubjectId!,
            episodeNumber: epNumber,
            accessToken: _bangumiProfile!.accessToken,
          )
          .then((ok) {
            if (ok && mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: const Color(
                    0xFFF09199,
                  ).withValues(alpha: 0.95),
                  shape: AppRadius.shape,
                  content: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '已在 Bangumi 同步打卡第 $epNumber 话 🎉',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  duration: const Duration(seconds: 4),
                ),
              );
            }
          });
    }
  }

  void _sendDanmaku(String text, {int color = 16777215, int type = 1}) {
    if (text.trim().isEmpty) return;
    final item = DanmakuItem(
      timeSeconds: _position.inMilliseconds / 1000.0,
      type: type,
      color: color,
      text: text.trim(),
    );
    setState(() {
      _danmakuItems = [..._danmakuItems, item];
    });
  }

  static String _combineAudioFilters(List<String> rawFilters) {
    if (rawFilters.isEmpty) return '';
    final inner = <String>[];
    for (final f in rawFilters) {
      if (f.startsWith('lavfi=[') && f.endsWith(']')) {
        inner.add(f.substring(7, f.length - 1));
      } else if (f.isNotEmpty) {
        inner.add(f);
      }
    }
    if (inner.isEmpty) return '';
    return 'lavfi=[${inner.join(',')}]';
  }

  Future<void> _applyCombinedAudioFilters() async {
    final filters = <String>[];
    if (_audioEnhancementMode != AudioEnhancementMode.off &&
        _audioEnhancementMode.mpvFilter.isNotEmpty) {
      filters.add(_audioEnhancementMode.mpvFilter);
    }
    final eqFilter = _equalizerSettings.toMpvFilter();
    if (eqFilter.isNotEmpty) {
      filters.add(eqFilter);
    }
    final afString = _combineAudioFilters(filters);
    try {
      await _runtime.setAudioFilter(afString);
    } catch (error) {
      _writeDiagnosticLog(
        'audio_filters_failed',
        fields: {'error': error.toString(), 'af': afString},
      );
    }
  }

  Future<void> _applyShaderPreset(VideoShaderPreset preset) async {
    setState(() => _videoShaderPreset = preset);
    try {
      final paths = await _shaderManagerService.getShaderPaths(preset);
      await _runtime.setGlslShaders(paths);
    } catch (error) {
      _writeDiagnosticLog(
        'shader_preset_failed',
        fields: {'preset': preset.id, 'error': error.toString()},
      );
    }
  }

  Future<void> _showAudioEnhancementSheet() async {
    await peekShow3DDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: AudioEnhancementSheet(
          currentAudioMode: _audioEnhancementMode,
          currentToneMapping: _toneMappingAlgorithm,
          currentShaderPreset: _videoShaderPreset,
          currentEqualizerSettings: _equalizerSettings,
          onAudioModeChanged: (mode) {
            setState(() => _audioEnhancementMode = mode);
            unawaited(_applyCombinedAudioFilters());
          },
          onToneMappingChanged: (algorithm) {
            setState(() => _toneMappingAlgorithm = algorithm);
            unawaited(_runtime.setToneMapping(algorithm.mpvValue));
          },
          onShaderPresetChanged: (preset) {
            unawaited(_applyShaderPreset(preset));
          },
          onEqualizerSettingsChanged: (settings) {
            setState(() => _equalizerSettings = settings);
            unawaited(_applyCombinedAudioFilters());
          },
        ),
      ),
    );
  }

  Future<void> _fetchDanmaku([String? customKeyword]) async {
    final searchName =
        customKeyword ??
        (_item.seriesName != null
            ? '${_item.seriesName} ${_item.name}'
            : _item.name);
    final epId =
        await _dandanService.searchEpisodeId(searchName) ??
        await _dandanService.searchEpisodeId(_item.name);
    if (epId != null) {
      final items = await _dandanService.fetchComments(epId);
      if (mounted) {
        setState(() {
          _danmakuItems = items;
        });
      }
    }
  }

  Future<void> _showDanmakuSettings() async {
    final searchHint = _item.seriesName ?? _item.name;
    await peekShow3DDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: DanmakuSettingsSheet(
          preferences: _danmakuPreferences,
          initialSearchKeyword: searchHint,
          onSendDanmaku: _sendDanmaku,
          onPreferencesChanged: (next) {
            setState(() => _danmakuPreferences = next);
            _danmakuSettingsTimer?.cancel();
            _danmakuSettingsTimer = Timer(
              const Duration(milliseconds: 350),
              () => unawaited(_persistPlaybackPreferences()),
            );
          },
          onEpisodeSelected: (match) async {
            final messenger = ScaffoldMessenger.maybeOf(context);
            final items = await _dandanService.fetchComments(match.episodeId);
            if (mounted) {
              setState(() {
                _danmakuItems = items;
              });
              messenger?.showSnackBar(
                SnackBar(
                  content: Text(
                    '已绑定弹幕源：${match.animeTitle} - ${match.episodeTitle} (${items.length}条弹幕)',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  void _checkIntroOutro(Duration pos) {
    if (!_skipIntroPreferences.enabled || _closing || _changingSource) return;

    final intro = SmartIntroSkipper.detectIntro(
      _plan.chapters,
      duration: _effectiveDuration,
      fallbackSeconds: _skipIntroPreferences.fallbackIntroSeconds,
      allowFallback: _item.kind == MediaItemKind.episode,
    );
    final outro = SmartIntroSkipper.detectOutro(
      _plan.chapters,
      _effectiveDuration,
      fallbackSeconds: _skipIntroPreferences.fallbackOutroSeconds,
      allowFallback: _item.kind == MediaItemKind.episode,
    );

    if (intro != null && intro.contains(pos)) {
      if (_dismissedKindForCurrentEpisode != IntroOutroKind.intro) {
        if (_currentIntroOutro?.kind != IntroOutroKind.intro) {
          setState(() {
            _currentIntroOutro = intro;
          });
          if (_skipIntroPreferences.autoSkip) {
            _startAutoSkipCountdown(intro);
          }
        }
      }
    } else if (outro != null && outro.contains(pos)) {
      if (_dismissedKindForCurrentEpisode != IntroOutroKind.outro) {
        if (_currentIntroOutro?.kind != IntroOutroKind.outro) {
          setState(() {
            _currentIntroOutro = outro;
          });
          if (_skipIntroPreferences.autoSkip) {
            _startAutoSkipCountdown(outro);
          }
        }
      }
    } else {
      if (_currentIntroOutro != null) {
        _autoSkipTimer?.cancel();
        setState(() {
          _currentIntroOutro = null;
          _autoSkipCountdown = null;
        });
      }
    }
  }

  void _startAutoSkipCountdown(IntroOutroRange range) {
    _autoSkipTimer?.cancel();
    setState(() {
      _autoSkipCountdown = _skipIntroPreferences.countdownSeconds;
    });
    _autoSkipTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _closing) {
        timer.cancel();
        return;
      }
      final remaining = (_autoSkipCountdown ?? 1) - 1;
      if (remaining <= 0) {
        timer.cancel();
        unawaited(_performSkipIntroOutro(range));
      } else {
        setState(() {
          _autoSkipCountdown = remaining;
        });
      }
    });
  }

  Future<void> _performSkipIntroOutro(IntroOutroRange range) async {
    _autoSkipTimer?.cancel();
    setState(() {
      _currentIntroOutro = null;
      _autoSkipCountdown = null;
    });

    if (range.kind == IntroOutroKind.intro) {
      await _seek(range.endPosition);
    } else {
      final queue = _queue;
      if (queue != null && queue.hasNext) {
        await _playQueueIndex(queue.currentIndex + 1);
      } else {
        await _seek(range.endPosition);
      }
    }
  }

  void _dismissCurrentIntroOutro() {
    _autoSkipTimer?.cancel();
    setState(() {
      _dismissedKindForCurrentEpisode = _currentIntroOutro?.kind;
      _currentIntroOutro = null;
      _autoSkipCountdown = null;
    });
  }

  Future<void> _togglePip() async {
    final success = await WindowPipController.instance.togglePip();
    if (success && mounted) {
      setState(() {
        _isPip = WindowPipController.instance.isPip;
      });
      _ensureFocused();
    }
  }

  Future<void> _persistPlaybackPreferences() async {
    try {
      final store = ref.read(playbackSettingsStoreProvider);
      final settings = await store.read();
      await store.write(
        settings.copyWith(
          maxStreamingBitrate: _maxStreamingBitrate,
          subtitlePreferences: _subtitlePreferences,
          skipIntroPreferences: _skipIntroPreferences,
          danmakuPreferences: _danmakuPreferences,
        ),
      );
    } on Object {
      // Playback must not be interrupted by an optional preference write.
    }
  }

  Future<void> _openInExternalPlayer() async {
    try {
      await _runtime.pause();
      final currentPos = _position;
      final settings = await ref.read(playbackSettingsStoreProvider).read();
      final service = ref.read(externalPlayerServiceProvider);
      final launched = await service.launch(
        _plan,
        executablePath: settings.externalPlayerPath,
        seekPosition: currentPos,
        title: _item.name,
      );
      if (!mounted) return;
      if (launched) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '已在外部播放器中打开，当前进度：${ExternalPlayerService.formatHms(currentPos)}',
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('唤起外部播放器失败，请在设置中检查播放器路径。')),
        );
      }
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('调用外部播放器出错：$error')));
      }
    }
  }

  Future<void> _copyDiagnostics() async {
    final snapshot = _diagnostics;
    if (snapshot == null) return;
    await Clipboard.setData(
      ClipboardData(
        text: snapshot.toClipboardText(platform: Platform.operatingSystem),
      ),
    );
    _writeDiagnosticLog('diagnostics_copied');
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已复制脱敏播放诊断信息。')));
  }

  void _writeDiagnosticLog(
    String event, {
    Map<String, Object?> fields = const {},
  }) {
    unawaited(
      _diagnosticLog.write(
        event,
        fields: {
          'serverKind': widget.account?.server.kind.name ?? 'local',
          'serverVersion': widget.account?.server.version ?? 'device',
          'playbackMethod': _plan.method.name,
          'sourceProtocol': _plan.streamUri.scheme,
          'hardwarePreference': widget.hardwareDecodingMode.name,
          ...fields,
        },
        secrets: [
          if (widget.account != null) widget.account!.accessToken,
          ..._plan.httpHeaders.values,
        ],
      ),
    );
  }

  Future<void> _showAudioTracks() {
    return _showTrackSheet(
      title: '选择音轨',
      icon: Icons.graphic_eq_rounded,
      options: _audioOptions(),
      emptyMessage: '当前媒体没有可切换的音轨。',
    );
  }

  Future<void> _showQualityOptions() async {
    if (!_remotePlayback || _changingSource || _closing) return;
    _interactions.cancelControlsHide();
    _showControls();
    final selected = await peekShow3DSheet<PlaybackBitrate>(
      context: context,
      builder: (context) =>
          PlaybackQualitySheet(selected: _maxStreamingBitrate),
    );
    if (selected != null && selected != _maxStreamingBitrate && mounted) {
      await _switchQuality(selected);
    }
    if (mounted) {
      _ensureFocused();
      _scheduleControlsHide();
    }
  }

  Future<void> _switchQuality(PlaybackBitrate bitrate) async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    final switched = await _replaceCurrentPlan(
      statusLabel: '正在切换至${bitrate.label}',
      actionLabel: '切换画质',
      successEvent: 'playback_quality_changed',
      committedBitrate: bitrate,
      createPlan: (position) => ref
          .read(playbackServiceProvider)
          .createPlan(
            account,
            _item,
            startPosition: position,
            audioStreamIndex: _selectedAudioStreamIndex,
            subtitleStreamIndex: _subtitlesDisabled
                ? -1
                : _selectedSubtitleStreamIndex,
            mediaSourceId: _plan.mediaSourceId,
            maxStreamingBitrate: bitrate,
          ),
    );
    if (!switched || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('画质上限已切换为${bitrate.label}')));
  }

  Future<void> _showSubtitleTracks() {
    _interactions.cancelControlsHide();
    _showControls();
    return peekShow3DSheet<void>(
      context: context,
      builder: (context) => _SubtitleSheet(
        preferences: _subtitlePreferences,
        options: _subtitleOptions(),
        onPreferencesChanged: _updateSubtitlePreferences,
        onPickLocalSubtitle: _pickLocalSubtitleFile,
        onOpenOnlineSubtitles: _remotePlayback
            ? _openOnlineSubtitleDialog
            : null,
      ),
    ).whenComplete(() {
      if (mounted) {
        _ensureFocused();
        _scheduleControlsHide();
      }
    });
  }

  bool _reconnecting = false;

  Future<void> _loadLocalSubtitleFile(File file) async {
    if (!await file.exists()) return;
    final uri = file.uri;
    final track = SubtitleTrack.uri(
      uri.toString(),
      title: uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '外部字幕',
    );
    await _runtime.setSubtitleTrack(track);
    if (mounted) {
      setState(() {
        _subtitlesDisabled = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已成功挂载外部字幕：${uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '字幕文件'}',
          ),
        ),
      );
      _ensureFocused();
    }
  }

  Future<void> _pickLocalSubtitleFile() async {
    const typeGroup = XTypeGroup(
      label: '字幕文件',
      extensions: <String>['srt', 'ass', 'vtt', 'sub', 'lrc'],
    );
    final file = await openFile(acceptedTypeGroups: <XTypeGroup>[typeGroup]);
    if (file != null) {
      await _loadLocalSubtitleFile(File(file.path));
    }
  }

  Future<void> _openOnlineSubtitleDialog() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    _interactions.cancelControlsHide();
    _showControls();
    final result = await peekShow3DDialog<RemoteSubtitleInfo>(
      context: context,
      builder: (context) => OnlineSubtitleDialog(
        account: account,
        itemId: _item.id,
        service: ref.read(mediaLibraryProvider),
      ),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('字幕“${result.name}”挂载成功')));
    }
    if (mounted) {
      _ensureFocused();
      _scheduleControlsHide();
    }
  }

  Future<void> _handlePlaybackNetworkError(Object error) async {
    if (_reconnecting || _closing || _playerDisposed || !mounted) return;
    final account = widget.account;
    if (account == null || _item.isLocal) return;

    setState(() {
      _reconnecting = true;
      _error = null;
    });

    _writeDiagnosticLog(
      'auto_reconnect_start',
      fields: {'error': error.toString()},
    );
    final currentPos = _position;

    try {
      if (error is MediaLibraryException && error.authenticationExpired) {
        final sessionStore = ref.read(secureTokenStoreProvider);
        await sessionStore.readSession();
      }

      final newPlan = await ref
          .read(playbackServiceProvider)
          .createPlan(
            account,
            _item,
            startPosition: currentPos,
            audioStreamIndex: _selectedAudioStreamIndex,
            subtitleStreamIndex: _subtitlesDisabled
                ? -1
                : _selectedSubtitleStreamIndex,
            maxStreamingBitrate: _maxStreamingBitrate,
          );

      if (!mounted || _closing) return;
      _plan = newPlan;
      await _openMedia(newPlan, play: true, startPosition: currentPos);
      if (mounted) {
        setState(() => _reconnecting = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('网络连接已恢复，正在自动断点续播')));
      }
    } catch (retryError) {
      if (mounted) {
        setState(() {
          _reconnecting = false;
          _error = '网络连接中断，恢复失败：$retryError';
        });
      }
    }
  }

  Future<void> _showTrackSheet({
    required String title,
    required IconData icon,
    required List<_TrackMenuOption> options,
    required String emptyMessage,
  }) async {
    _interactions.cancelControlsHide();
    _showControls();
    await peekShow3DSheet<void>(
      context: context,
      builder: (context) => _TrackSheet(
        title: title,
        icon: icon,
        options: options,
        emptyMessage: emptyMessage,
      ),
    );
    if (mounted) {
      _ensureFocused();
      _scheduleControlsHide();
    }
  }

  List<_TrackMenuOption> _audioOptions() {
    final engineTracks = _usableAudioTracks;
    if (_plan.audioTracks.isNotEmpty) {
      return [
        for (var index = 0; index < _plan.audioTracks.length; index++)
          _TrackMenuOption(
            title: _plan.audioTracks[index].label,
            detail: _trackDetail(_plan.audioTracks[index]),
            selected:
                _selectedAudioStreamIndex == _plan.audioTracks[index].index,
            onSelected: () => _selectServerAudio(
              _plan.audioTracks[index],
              index < engineTracks.length ? engineTracks[index] : null,
            ),
          ),
      ];
    }
    return [
      for (final track in engineTracks)
        _TrackMenuOption(
          title: _engineTrackLabel(track),
          detail: _engineTrackDetail(track),
          selected: _track.audio.id == track.id,
          onSelected: () => _selectEngineAudio(track),
        ),
    ];
  }

  List<_TrackMenuOption> _subtitleOptions() {
    final options = <_TrackMenuOption>[
      _TrackMenuOption(
        title: '关闭字幕',
        detail: '不显示任何字幕',
        selected: _subtitlesDisabled,
        onSelected: _disableSubtitles,
      ),
    ];
    final engineTracks = _usableSubtitleTracks;
    if (_plan.subtitleTracks.isNotEmpty) {
      final embeddedTracks = _plan.subtitleTracks
          .where((track) => !track.isExternal)
          .toList(growable: false);
      for (final info in _plan.subtitleTracks) {
        final embeddedIndex = embeddedTracks.indexOf(info);
        options.add(
          _TrackMenuOption(
            title: info.label,
            detail: _trackDetail(info),
            selected:
                !_subtitlesDisabled &&
                _selectedSubtitleStreamIndex == info.index,
            onSelected: () => _selectServerSubtitle(
              info,
              embeddedIndex >= 0 && embeddedIndex < engineTracks.length
                  ? engineTracks[embeddedIndex]
                  : null,
            ),
          ),
        );
      }
      return options;
    }
    options.addAll([
      for (final track in engineTracks)
        _TrackMenuOption(
          title: _engineTrackLabel(track),
          detail: _engineTrackDetail(track),
          selected: !_subtitlesDisabled && _track.subtitle.id == track.id,
          onSelected: () => _selectEngineSubtitle(track),
        ),
    ]);
    return options;
  }

  List<AudioTrack> get _usableAudioTracks => _tracks.audio
      .where((track) => track.id != 'auto' && track.id != 'no')
      .toList(growable: false);

  List<SubtitleTrack> get _usableSubtitleTracks => _tracks.subtitle
      .where((track) => track.id != 'auto' && track.id != 'no')
      .toList(growable: false);

  Future<void> _selectServerAudio(
    PlaybackTrackInfo info,
    AudioTrack? engineTrack,
  ) async {
    if (_plan.method != PlaybackMethod.transcode && engineTrack != null) {
      await _runtime.setAudioTrack(engineTrack);
      if (mounted) setState(() => _selectedAudioStreamIndex = info.index);
      await _safeReportProgress('AudioTrackChange');
      return;
    }
    await _rebuildPlan(
      audioStreamIndex: info.index,
      subtitleStreamIndex: _subtitlesDisabled
          ? -1
          : _selectedSubtitleStreamIndex,
    );
  }

  Future<void> _selectEngineAudio(AudioTrack track) async {
    await _runtime.setAudioTrack(track);
    if (mounted) setState(() => _selectedAudioStreamIndex = null);
    await _safeReportProgress('AudioTrackChange');
  }

  Future<void> _selectServerSubtitle(
    PlaybackTrackInfo info,
    SubtitleTrack? engineTrack,
  ) async {
    if (_plan.method != PlaybackMethod.transcode &&
        info.isExternal &&
        info.deliveryUri != null) {
      await _runtime.setSubtitleTrack(
        SubtitleTrack.uri(
          info.deliveryUri.toString(),
          title: info.label,
          language: info.language,
        ),
      );
      if (mounted) {
        setState(() {
          _selectedSubtitleStreamIndex = info.index;
          _subtitlesDisabled = false;
        });
      }
      await _safeReportProgress('SubtitleTrackChange');
      return;
    }
    if (_plan.method != PlaybackMethod.transcode && engineTrack != null) {
      await _runtime.setSubtitleTrack(engineTrack);
      if (mounted) {
        setState(() {
          _selectedSubtitleStreamIndex = info.index;
          _subtitlesDisabled = false;
        });
      }
      await _safeReportProgress('SubtitleTrackChange');
      return;
    }
    await _rebuildPlan(
      audioStreamIndex: _selectedAudioStreamIndex,
      subtitleStreamIndex: info.index,
    );
  }

  Future<void> _selectEngineSubtitle(SubtitleTrack track) async {
    await _runtime.setSubtitleTrack(track);
    if (mounted) {
      setState(() {
        _selectedSubtitleStreamIndex = null;
        _subtitlesDisabled = false;
      });
    }
    await _safeReportProgress('SubtitleTrackChange');
  }

  Future<void> _disableSubtitles() async {
    if (_plan.method == PlaybackMethod.transcode &&
        _selectedSubtitleStreamIndex != null) {
      await _rebuildPlan(
        audioStreamIndex: _selectedAudioStreamIndex,
        subtitleStreamIndex: -1,
      );
      return;
    }
    await _runtime.setSubtitleTrack(SubtitleTrack.no());
    if (mounted) {
      setState(() {
        _selectedSubtitleStreamIndex = null;
        _subtitlesDisabled = true;
      });
    }
    await _safeReportProgress('SubtitleTrackChange');
  }

  Future<void> _rebuildPlan({
    required int? audioStreamIndex,
    required int? subtitleStreamIndex,
  }) async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    await _replaceCurrentPlan(
      statusLabel: '正在切换媒体轨道',
      actionLabel: '切换轨道',
      successEvent: 'playback_tracks_rebuilt',
      subtitlesDisabledAfterSwitch: subtitleStreamIndex == -1,
      createPlan: (position) => ref
          .read(playbackServiceProvider)
          .createPlan(
            account,
            _item,
            startPosition: position,
            audioStreamIndex: audioStreamIndex,
            subtitleStreamIndex: subtitleStreamIndex,
            mediaSourceId: _plan.mediaSourceId,
            maxStreamingBitrate: _maxStreamingBitrate,
          ),
    );
  }

  Future<bool> _replaceCurrentPlan({
    required String statusLabel,
    required String actionLabel,
    required String successEvent,
    required Future<PlaybackPlan> Function(Duration position) createPlan,
    PlaybackBitrate? committedBitrate,
    bool? subtitlesDisabledAfterSwitch,
  }) async {
    if (_changingSource || _closing) return false;
    _interactions.cancelControlsHide();
    _progressTimer?.cancel();
    final oldPlan = _plan;
    final oldTrack = _track;
    final oldSubtitlesDisabled = _subtitlesDisabled;
    final wasPlaying = _playing;
    final position = _position;
    final preservedVolume = _volume;
    final preservedRate = _rate;
    final shouldReportOldStopped = _reportedStarted && !_reportedStopped;
    final oldSnapshot = PlaybackSessionSnapshot(
      plan: oldPlan,
      position: position,
      isPaused: !wasPlaying,
      volume: preservedVolume,
      audioStreamIndex: _selectedAudioStreamIndex,
      subtitleStreamIndex: _selectedSubtitleStreamIndex,
      subtitlesDisabled: oldSubtitlesDisabled,
      playbackRate: preservedRate,
      subtitleOffset: _subtitlePreferences.delay,
    );
    setState(() {
      _changingSource = true;
      _sourceChangeLabel = statusLabel;
      _error = null;
    });
    _interactions.showControls();

    try {
      try {
        await _runtime.pause();
      } on Object catch (error) {
        _reportRecoveredSourceChangeFailure(actionLabel, error);
        return false;
      }
      final transition = await const PlaybackSourceTransition()
          .execute<PlaybackPlan>(
            prepare: () => createPlan(position),
            open: (plan) => _openMedia(plan, play: wasPlaying),
            restore: () async {
              final restored = await _restorePreviousSource(
                oldPlan,
                oldTrack,
                position: position,
                play: wasPlaying,
                volume: preservedVolume,
                rate: preservedRate,
                subtitlesDisabled: oldSubtitlesDisabled,
              );
              if (!restored) {
                throw StateError('原播放源无法重新打开');
              }
            },
          );
      if (transition.status ==
          PlaybackSourceTransitionStatus.preparationFailed) {
        if (wasPlaying) await _resumeQuietly();
        _reportRecoveredSourceChangeFailure(actionLabel, transition.error!);
        return false;
      }
      if (transition.status == PlaybackSourceTransitionStatus.restored) {
        _reportRecoveredSourceChangeFailure(actionLabel, transition.error!);
        return false;
      }
      if (transition.status == PlaybackSourceTransitionStatus.restoreFailed) {
        if (mounted) {
          setState(
            () => _error = '$actionLabel失败，且原播放源无法恢复：${transition.error}',
          );
        }
        return false;
      }
      final nextPlan = transition.value!;

      final account = widget.account;
      if (shouldReportOldStopped && account != null) {
        try {
          await ref
              .read(playbackServiceProvider)
              .reportStopped(account, oldSnapshot);
        } on Object {
          // The newly opened source remains usable if the old check-in fails.
        }
      }

      _plan = nextPlan;
      _selectedAudioStreamIndex = nextPlan.audioStreamIndex;
      _selectedSubtitleStreamIndex = nextPlan.subtitleStreamIndex;
      _subtitlesDisabled = subtitlesDisabledAfterSwitch ?? oldSubtitlesDisabled;
      _reportedStarted = false;
      _reportedStopped = false;
      if (committedBitrate != null) {
        _maxStreamingBitrate = committedBitrate;
      }
      if (_diagnosticsVisible) _diagnostics = null;
      if (mounted) {
        setState(() {
          _duration = nextPlan.duration ?? _duration;
          _position = nextPlan.startPosition;
          _previewPosition = null;
          _buffer = Duration.zero;
          _error = null;
        });
        _publishTimeline();
      }
      await _restorePlanTracks(
        nextPlan,
        previousTrack: oldTrack,
        subtitlesDisabled: _subtitlesDisabled,
      );
      await _restoreRuntimeState(volume: preservedVolume, rate: preservedRate);
      _writeDiagnosticLog(
        successEvent,
        fields: {
          if (committedBitrate != null)
            'maxStreamingBitrate': committedBitrate.name,
        },
      );
      if (_diagnosticsVisible) unawaited(_refreshDiagnostics());
      await _safeReportStarted();
      if (committedBitrate != null) {
        await _persistPlaybackPreferences();
      }
      return true;
    } finally {
      if (mounted) {
        setState(() => _changingSource = false);
        if (!_closing) {
          _startProgressTimer();
          _scheduleControlsHide();
        }
      }
    }
  }

  Future<void> _resumeQuietly() async {
    try {
      await _runtime.play();
    } on Object {
      // The player error stream will surface a failure to resume.
    }
  }

  Future<bool> _restorePreviousSource(
    PlaybackPlan plan,
    Track previousTrack, {
    required Duration position,
    required bool play,
    required double volume,
    required double rate,
    required bool subtitlesDisabled,
  }) async {
    try {
      await _openMedia(plan, play: play, startPosition: position);
      await _restorePlanTracks(
        plan,
        previousTrack: previousTrack,
        subtitlesDisabled: subtitlesDisabled,
      );
      await _restoreRuntimeState(volume: volume, rate: rate);
      return true;
    } on Object catch (error) {
      _writeDiagnosticLog(
        'playback_source_restore_failed',
        fields: {'message': error.toString()},
      );
      return false;
    }
  }

  Future<void> _restoreRuntimeState({
    required double volume,
    required double rate,
  }) async {
    try {
      await _runtime.setVolume(volume);
    } on Object {
      // A media source switch should still succeed if volume restore fails.
    }
    try {
      await _runtime.setRate(rate);
    } on Object {
      // A media source switch should still succeed if rate restore fails.
    }
  }

  Future<void> _restorePlanTracks(
    PlaybackPlan plan, {
    required Track previousTrack,
    required bool subtitlesDisabled,
  }) async {
    if (plan.method == PlaybackMethod.transcode) return;
    final tracks = _runtime.tracks;
    final audioTracks = tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList(growable: false);
    final subtitleTracks = tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList(growable: false);
    try {
      final selectedAudioIndex = plan.audioTracks.indexWhere(
        (track) => track.index == plan.audioStreamIndex,
      );
      if (selectedAudioIndex >= 0 && selectedAudioIndex < audioTracks.length) {
        await _runtime.setAudioTrack(audioTracks[selectedAudioIndex]);
      } else {
        final previousAudioIndex = audioTracks.indexWhere(
          (track) => track.id == previousTrack.audio.id,
        );
        if (previousAudioIndex >= 0) {
          await _runtime.setAudioTrack(audioTracks[previousAudioIndex]);
        }
      }
    } on Object {
      // The server-selected audio track remains the safe fallback.
    }

    try {
      if (subtitlesDisabled) {
        await _runtime.setSubtitleTrack(SubtitleTrack.no());
        return;
      }
      PlaybackTrackInfo? selectedSubtitle;
      for (final track in plan.subtitleTracks) {
        if (track.index == plan.subtitleStreamIndex) {
          selectedSubtitle = track;
          break;
        }
      }
      if (selectedSubtitle?.isExternal == true &&
          selectedSubtitle?.deliveryUri != null) {
        await _runtime.setSubtitleTrack(
          SubtitleTrack.uri(
            selectedSubtitle!.deliveryUri.toString(),
            title: selectedSubtitle.label,
            language: selectedSubtitle.language,
          ),
        );
        return;
      }
      final embeddedTracks = plan.subtitleTracks
          .where((track) => !track.isExternal)
          .toList(growable: false);
      final embeddedIndex = embeddedTracks.indexWhere(
        (track) => track.index == plan.subtitleStreamIndex,
      );
      if (embeddedIndex >= 0 && embeddedIndex < subtitleTracks.length) {
        await _runtime.setSubtitleTrack(subtitleTracks[embeddedIndex]);
        return;
      }
      final previousSubtitleIndex = subtitleTracks.indexWhere(
        (track) => track.id == previousTrack.subtitle.id,
      );
      if (previousSubtitleIndex >= 0) {
        await _runtime.setSubtitleTrack(subtitleTracks[previousSubtitleIndex]);
      }
    } on Object {
      // The server-selected subtitle remains the safe fallback.
    }
  }

  void _reportRecoveredSourceChangeFailure(String actionLabel, Object error) {
    final message = error is PlaybackServiceException
        ? error.message
        : error.toString();
    _writeDiagnosticLog(
      'playback_source_change_failed',
      fields: {'action': actionLabel, 'message': message},
    );
    if (!mounted) return;
    setState(() => _error = null);
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$actionLabel失败，已继续原播放：$message')));
  }

  String get _currentAudioLabel {
    for (final track in _plan.audioTracks) {
      if (track.index == _selectedAudioStreamIndex) return track.label;
    }
    return _engineTrackLabel(_track.audio, fallback: '自动');
  }

  String get _currentSubtitleLabel {
    if (_subtitlesDisabled) return '关闭';
    for (final track in _plan.subtitleTracks) {
      if (track.index == _selectedSubtitleStreamIndex) return track.label;
    }
    return _engineTrackLabel(_track.subtitle, fallback: '自动');
  }

  String _trackDetail(PlaybackTrackInfo track) {
    final parts = <String>[
      if (track.language != null) track.language!.toUpperCase(),
      if (track.codec != null) track.codec!.toUpperCase(),
      if (track.channels != null) track.channels!,
      if (track.isDefault) '默认',
      if (track.isForced) '强制',
      if (track.isExternal) '外挂',
    ];
    return parts.isEmpty ? '媒体轨道 ${track.index}' : parts.join(' · ');
  }

  String _engineTrackLabel(dynamic track, {String fallback = '轨道'}) {
    final title = track.title as String?;
    final language = track.language as String?;
    if (title != null && title.isNotEmpty) return title;
    if (language != null && language.isNotEmpty) return language.toUpperCase();
    final id = track.id as String;
    return id == 'auto' ? fallback : '$fallback $id';
  }

  String _engineTrackDetail(dynamic track) {
    final parts = <String>[
      if (track.language != null && (track.language as String).isNotEmpty)
        (track.language as String).toUpperCase(),
      if (track.codec != null && (track.codec as String).isNotEmpty)
        (track.codec as String).toUpperCase(),
      if (track.channels != null && (track.channels as String).isNotEmpty)
        track.channels as String,
    ];
    return parts.isEmpty ? '播放器识别的媒体轨道' : parts.join(' · ');
  }

  Future<void> _safeReportStarted() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    try {
      await ref
          .read(playbackServiceProvider)
          .reportStarted(account, _snapshot());
      _reportedStarted = true;
    } catch (_) {
      // Playback remains available if presence reporting is unavailable.
    }
  }

  Future<void> _safeReportProgress(String eventName) async {
    if (!_reportedStarted || _reportedStopped) return;
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    try {
      await _playbackService.reportProgress(
        account,
        _snapshot(),
        eventName: eventName,
      );
    } catch (_) {
      // A later periodic update can recover from a transient failure.
    }
  }

  Future<void> _safeReportStopped() async {
    if (_reportedStopped) return;
    _reportedStopped = true;
    _notifyProgressUpdated(immediate: true);
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    _playbackCoordinator.recordPosition(_item.id, _position);
    unawaited(_mediaLibrary.invalidateCache());
    try {
      await _playbackService.reportStopped(account, _snapshot());
    } catch (_) {
      // Closing or rebuilding playback must not be blocked by reporting.
    }
  }

  Future<void> _safeMarkPlayed() async {
    final account = widget.account;
    if (account == null || _item.isLocal) return;
    try {
      await _playbackService.markPlayed(account, _item.id);
    } catch (_) {
      // The completed check-in can still mark the item on the server.
    }
  }

  Future<void> _showEpisodes() async {
    final queue = _queue;
    if (queue == null || queue.items.isEmpty) return;
    _interactions.cancelControlsHide();
    _showControls();
    final index = await peekShow3DSheet<int>(
      context: context,
      builder: (context) => _EpisodeSheet(queue: queue),
    );
    if (index != null && mounted) {
      await _playQueueIndex(index);
    }
    if (mounted) {
      _ensureFocused();
      _scheduleControlsHide();
    }
  }

  Future<void> _showChapters() async {
    if (_plan.chapters.isEmpty) return;
    _interactions.cancelControlsHide();
    _showControls();
    final target = await peekShow3DSheet<Duration>(
      context: context,
      builder: (context) =>
          _ChapterSheet(chapters: _plan.chapters, position: _position),
    );
    if (target != null && mounted) await _seek(target);
    if (mounted) {
      _ensureFocused();
      _scheduleControlsHide();
    }
  }

  void _startNextEpisodeCountdown() {
    final queue = _queue;
    if (queue == null || !queue.hasNext || _closing || _changingSource) return;
    _nextEpisodeTimer?.cancel();
    setState(() {
      _nextEpisodeCountdown = _autoNextSeconds;
    });
    _interactions.showControls();
    _nextEpisodeTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _closing) {
        timer.cancel();
        return;
      }
      final remaining = (_nextEpisodeCountdown ?? 1) - 1;
      if (remaining <= 0) {
        timer.cancel();
        setState(() => _nextEpisodeCountdown = null);
        final queue = _queue;
        if (queue != null) {
          unawaited(_playQueueIndex(queue.currentIndex + 1, automatic: true));
        }
      } else {
        setState(() => _nextEpisodeCountdown = remaining);
      }
    });
  }

  void _cancelNextEpisodeCountdown({bool showControls = true}) {
    _nextEpisodeTimer?.cancel();
    _nextEpisodeTimer = null;
    if (mounted && _nextEpisodeCountdown != null) {
      setState(() => _nextEpisodeCountdown = null);
    }
    if (showControls) _showControls();
  }

  Future<void> _playQueueIndex(int index, {bool automatic = false}) async {
    final account = widget.account;
    final queue = _queue;
    if (account == null ||
        queue == null ||
        index < 0 ||
        index >= queue.items.length ||
        index == queue.currentIndex ||
        _changingSource ||
        _closing) {
      return;
    }
    final target = queue.items[index];
    final wasPlaying = _playing;
    final preservedVolume = _volume;
    final preservedRate = _rate;
    _cancelNextEpisodeCountdown(showControls: false);
    _progressTimer?.cancel();
    _interactions.cancelControlsHide();
    setState(() {
      _changingSource = true;
      _sourceChangeLabel = automatic ? '正在播放下一集' : '正在切换剧集';
      _error = null;
    });
    _interactions.showControls();
    _syncSystemPlayback();
    await _runtime.pause();
    try {
      final nextPlan = await ref
          .read(playbackServiceProvider)
          .createPlan(
            account,
            target,
            startPosition: automatic ? Duration.zero : null,
            maxStreamingBitrate: _maxStreamingBitrate,
          );
      await _safeReportStopped();
      _plan = nextPlan;
      if (_diagnosticsVisible) _diagnostics = null;
      _item = target;
      _queue = queue.select(index);
      widget.onItemChanged?.call(target, nextPlan);
      _selectedAudioStreamIndex = nextPlan.audioStreamIndex;
      _selectedSubtitleStreamIndex = nextPlan.subtitleStreamIndex;
      _subtitlesDisabled = nextPlan.subtitleStreamIndex == null;
      _reportedStarted = false;
      _reportedStopped = false;
      _duration = nextPlan.duration ?? target.runTime ?? Duration.zero;
      _position = nextPlan.startPosition;
      _previewPosition = null;
      _buffer = Duration.zero;
      _publishTimeline();
      _syncSystemMetadata();
      _syncSystemPlayback();
      _scheduleSystemTimelineSync(immediate: true);
      await _openMedia(nextPlan, play: true);
      _writeDiagnosticLog('queue_item_opened');
      if (_diagnosticsVisible) unawaited(_refreshDiagnostics());
      await _runtime.setVolume(_systemVolumeLinked ? 100 : preservedVolume);
      await _runtime.setRate(preservedRate);
      unawaited(_bindSystemVolume(resetAttempts: true));
      await _safeReportStarted();
      _startProgressTimer();
      _dismissedKindForCurrentEpisode = null;
      _currentIntroOutro = null;
      _autoSkipCountdown = null;
      _autoSkipTimer?.cancel();
      _danmakuItems = const [];
      unawaited(_fetchDanmaku());
    } on PlaybackServiceException catch (error) {
      _writeDiagnosticLog(
        'queue_item_open_failed',
        fields: {'message': error.message},
      );
      if (mounted) setState(() => _error = '无法播放所选剧集：${error.message}');
      if (wasPlaying) await _runtime.play();
      _startProgressTimer();
    } on Object catch (error) {
      _writeDiagnosticLog(
        'queue_item_open_failed',
        fields: {'message': error.toString()},
      );
      if (mounted) setState(() => _error = '无法播放所选剧集：$error');
      if (wasPlaying) await _runtime.play();
      _startProgressTimer();
    } finally {
      if (mounted) {
        setState(() => _changingSource = false);
        _syncSystemPlayback();
        _scheduleSystemTimelineSync(immediate: true);
        _scheduleControlsHide();
      }
    }
  }

  Future<void> _finishCompletedPlayback() async {
    if (_closing || _changingSource || _nextEpisodeCountdown != null) return;

    // Validate that playback has ACTUALLY reached the end
    // (at least 90% or within 30 seconds of total duration).
    // Prevents premature completion events from falsely marking items as played
    // and removing them from "Continue Watching".
    final duration = _effectiveDuration;
    final isActuallyFinished = duration > const Duration(seconds: 30)
        ? (_position >= duration * 0.90 ||
              (duration - _position).inSeconds <= 30)
        : _position > Duration.zero;

    if (!isActuallyFinished) {
      // False-positive EOF / stream disconnect; report current progress without marking played
      unawaited(_safeReportProgress('TimeUpdate'));
      return;
    }

    _progressTimer?.cancel();
    await _safeReportStopped();
    unawaited(_safeMarkPlayed());
    if (!mounted || _closing) return;
    if (_queue?.hasNext ?? false) {
      _startNextEpisodeCountdown();
    } else {
      _showControls();
    }
  }

  PlaybackSessionSnapshot _snapshot() {
    final effectivePosition = _position > _runtime.position
        ? _position
        : _runtime.position;
    return PlaybackSessionSnapshot(
      plan: _plan,
      position: effectivePosition,
      isPaused: !_runtime.playing,
      volume: _volume,
      audioStreamIndex: _selectedAudioStreamIndex,
      subtitleStreamIndex: _selectedSubtitleStreamIndex,
      subtitlesDisabled: _subtitlesDisabled,
      playbackRate: _runtime.rate,
      subtitleOffset: _subtitlePreferences.delay,
    );
  }

  Future<void> _minimize() async {
    if (_closing || _minimized) return;
    if (widget.onMinimizeToMini != null) {
      widget.onMinimizeToMini!();
      return;
    }
    if (mounted) {
      setState(() => _minimized = true);
    }
    if (_fullScreen && Platform.isWindows) {
      try {
        await _setNativeFullScreen(false);
      } on Object {
        // Suppress failure during window restore
      }
      _fullScreen = false;
    }
    if ((_isPip || WindowPipController.instance.isPip) && Platform.isWindows) {
      try {
        await WindowPipController.instance.exitPip();
      } on Object {
        // Suppress failure during window restore
      }
      _isPip = false;
    }
    _progressTimer?.cancel();
    _interactions.cancelControlsHide();
    _nextEpisodeTimer?.cancel();
    _diagnosticsTimer?.cancel();
    _subtitleSettingsTimer?.cancel();
    _systemTimelineTimer?.cancel();
    _systemVolumeRetryTimer?.cancel();
    _interactions.cancelPendingSeek();

    _playbackCoordinator.registerActivePlayback(
      account: widget.account,
      item: _item,
      plan: _plan,
      queue: _queue,
      runtime: _runtime,
      initialPosition: _position,
    );
    _playbackCoordinator.minimize();
    if (_remotePlayback) {
      await _safeReportProgress('TimeUpdate');
    }
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> close() => _close();

  Future<void> _close() async {
    if (_closing) return;
    setState(() => _closing = true);
    if (_position == Duration.zero && _runtime.position > Duration.zero) {
      _position = _runtime.position;
    }
    _playbackCoordinator.recordPosition(_item.id, _position);
    unawaited(_playbackCoordinator.close(disposeRuntime: false));
    _progressTimer?.cancel();
    _interactions.cancelControlsHide();
    _nextEpisodeTimer?.cancel();
    _diagnosticsTimer?.cancel();
    _subtitleSettingsTimer?.cancel();
    _systemTimelineTimer?.cancel();
    _systemVolumeRetryTimer?.cancel();
    _interactions.cancelPendingSeek();
    try {
      await _persistPlaybackPreferences();
    } catch (_) {}
    _writeDiagnosticLog('playback_closed');
    final watchMinutes = (_position.inSeconds / 60).round();
    if (watchMinutes > 0) {
      unawaited(
        ViewingHistoryStore().recordViewing(
          minutes: watchMinutes,
          kind: _item.kind.name,
        ),
      );
    }
    try {
      await _safeReportStopped().timeout(const Duration(milliseconds: 2500));
    } catch (_) {}
    try {
      await _disposeSystemMedia();
    } catch (_) {}
    if (widget.onWindowClosed == null) {
      if (_fullScreen && Platform.isWindows) {
        try {
          await _setNativeFullScreen(false);
        } on Object {
          // The page still needs to close if the native window is unavailable.
        }
        _fullScreen = false;
      }
      if ((_isPip || WindowPipController.instance.isPip) &&
          Platform.isWindows) {
        try {
          await WindowPipController.instance.exitPip();
        } on Object {
          // The page still needs to close if the native window is unavailable.
        }
        _isPip = false;
      }
    }
    try {
      await _disposePlayer();
    } catch (_) {}
    widget.onWindowClosed?.call();
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _disposePlayer() async {
    if (_playerDisposed) return;
    _playerDisposed = true;
    try {
      await _runtime.pause().timeout(const Duration(milliseconds: 300));
    } catch (_) {}
    unawaited(_runtime.dispose().catchError((_) {}));
  }

  Future<void> _disposeSystemMedia() async {
    if (_systemMediaDisposed) return;
    _systemMediaDisposed = true;
    _systemTimelineTimer?.cancel();
    _systemVolumeRetryTimer?.cancel();
    _systemMediaAvailable = false;
    _systemVolumeLinked = false;
    await _systemMediaSession.clear();
    await _systemMediaSession.dispose();
  }

  @override
  void dispose() {
    _cursorHideTimer?.cancel();
    AppChrome.leaveImmersive();
    _progressTimer?.cancel();
    _nextEpisodeTimer?.cancel();
    _diagnosticsTimer?.cancel();
    _subtitleSettingsTimer?.cancel();
    _danmakuSettingsTimer?.cancel();
    _autoSkipTimer?.cancel();
    _systemTimelineTimer?.cancel();
    _systemVolumeRetryTimer?.cancel();
    _keyHoldTimer?.cancel();
    _rewindTimer?.cancel();
    _interactions.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    if (widget.onWindowClosed == null) {
      if (_fullScreen && Platform.isWindows) {
        unawaited(_setNativeFullScreen(false));
      }
      if ((_isPip || WindowPipController.instance.isPip) &&
          Platform.isWindows) {
        unawaited(WindowPipController.instance.exitPip());
        _isPip = false;
      }
    }
    if (!_minimized) {
      if (!_reportedStopped) unawaited(_safeReportStopped());
      if (!_systemMediaDisposed) unawaited(_disposeSystemMedia());
      if (!_playerDisposed) unawaited(_disposePlayer());
    }
    _timelineNotifier.dispose();
    _pageFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleEscape());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.space): () {
              unawaited(_togglePlayPause());
            },
            const SingleActivator(LogicalKeyboardKey.keyK): () {
              unawaited(_togglePlayPause());
            },
            const SingleActivator(LogicalKeyboardKey.arrowUp): () {
              unawaited(_adjustVolume(5));
            },
            const SingleActivator(LogicalKeyboardKey.arrowDown): () {
              unawaited(_adjustVolume(-5));
            },
            const SingleActivator(LogicalKeyboardKey.keyM): () {
              unawaited(_toggleMute());
            },
            const SingleActivator(LogicalKeyboardKey.keyF): () {
              unawaited(_toggleFullScreen());
            },
            const SingleActivator(LogicalKeyboardKey.keyC): () {
              unawaited(_showAudioEnhancementSheet());
            },
            const SingleActivator(LogicalKeyboardKey.keyD, control: true):
                _toggleDiagnostics,
            const SingleActivator(LogicalKeyboardKey.keyP): () {
              final queue = _queue;
              if (queue != null && queue.hasPrevious) {
                unawaited(_playQueueIndex(queue.currentIndex - 1));
              }
            },
            const SingleActivator(LogicalKeyboardKey.keyN): () {
              final queue = _queue;
              if (queue != null && queue.hasNext) {
                unawaited(_playQueueIndex(queue.currentIndex + 1));
              }
            },
            const SingleActivator(LogicalKeyboardKey.escape): () {
              unawaited(_handleEscape());
            },
          },
          child: Focus(
            focusNode: _pageFocusNode,
            autofocus: true,
            canRequestFocus: true,
            onKeyEvent: _handleKeyEvent,
            onFocusChange: (focused) {
              if (!focused && mounted && !_closing) {
                Future.microtask(_ensureFocused);
              }
            },
            child: PlaybackDropTarget(
              onSubtitleDropped: _loadLocalSubtitleFile,
              child: MouseRegion(
                key: const ValueKey('playback-page-mouse-region'),
                cursor: _effectiveCursorVisible
                    ? SystemMouseCursors.basic
                    : SystemMouseCursors.none,
                onEnter: _onPointerEnter,
                onHover: _onPointerHover,
                onExit: _onPointerExit,
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: _onPointerDown,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _ensureFocused();
                      if (_wokeControlsOnPointerDown) {
                        _wokeControlsOnPointerDown = false;
                        return;
                      }
                      _toggleControlsVisibility();
                    },
                    onDoubleTap: () {
                      _ensureFocused();
                      unawaited(_toggleFullScreen());
                    },
                    onLongPressStart: (details) {
                      _ensureFocused();
                      final width = MediaQuery.sizeOf(context).width;
                      final isRight = details.globalPosition.dx >= width / 2;
                      _startSpeedPlayback(forward: isRight);
                    },
                    onLongPressEnd: (_) => _stopSpeedPlayback(),
                    onLongPressCancel: () => _stopSpeedPlayback(),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: _minimized
                              ? const ColoredBox(color: Colors.black)
                              : _runtime.buildVideoSurface(
                                  subtitleConfiguration:
                                      SubtitleViewConfiguration(
                                        style: TextStyle(
                                          height: 1.35,
                                          fontSize:
                                              _subtitlePreferences.fontSize,
                                          color: _subtitleForeground(
                                            _subtitlePreferences.appearance,
                                          ),
                                          backgroundColor: _subtitleBackground(
                                            _subtitlePreferences.appearance,
                                          ),
                                          fontWeight: FontWeight.w600,
                                          shadows: _subtitleShadows(
                                            _subtitlePreferences.appearance,
                                          ),
                                        ),
                                        padding: EdgeInsets.fromLTRB(
                                          32,
                                          24,
                                          32,
                                          _subtitlePreferences.bottomPadding,
                                        ),
                                      ),
                                ),
                        ),
                        DanmakuOverlay(
                          items: _danmakuItems,
                          position: _position,
                          preferences: _danmakuPreferences,
                        ),
                        ValueListenableBuilder<_PlaybackTimeline>(
                          valueListenable: _timelineNotifier,
                          builder: (context, timeline, _) {
                            return RepaintBoundary(
                              child: PlaybackControls(
                                title: _item.name,
                                method: _plan.method,
                                quality: _maxStreamingBitrate,
                                visible:
                                    (_controlsVisible || !_playing) &&
                                    !_diagnosticsVisible,
                                playing: _playing,
                                buffering: _buffering,
                                changingSource: _changingSource,
                                sourceChangeLabel: _sourceChangeLabel,
                                position: timeline.position,
                                duration: timeline.duration,
                                buffer: timeline.buffer,
                                volume: _volume,
                                rate: _rate,
                                fullScreen: _fullScreen,
                                danmakuEnabled: _danmakuPreferences.enabled,
                                onDanmaku: () =>
                                    unawaited(_showDanmakuSettings()),
                                audioLabel: _currentAudioLabel,
                                subtitleLabel: _currentSubtitleLabel,
                                chapters: _plan.chapters,
                                queueAvailable: (_queue?.items.length ?? 0) > 1,
                                canPrevious: _queue?.hasPrevious ?? false,
                                canNext: _queue?.hasNext ?? false,
                                backTooltip: _enableMiniPlayer
                                    ? '缩小为悬浮画中画（Esc）'
                                    : '退出播放（Esc）',
                                onBack: () => unawaited(
                                  _enableMiniPlayer ? _minimize() : _close(),
                                ),
                                onClose: () => unawaited(_close()),
                                onPlayPause: () =>
                                    unawaited(_togglePlayPause()),
                                onSeekPreview: _previewSeek,
                                onSeek: (value) => unawaited(_seek(value)),
                                onSeekBack: () => unawaited(
                                  _seekRelative(const Duration(seconds: -10)),
                                ),
                                onSeekForward: () => unawaited(
                                  _seekRelative(const Duration(seconds: 10)),
                                ),
                                onVolumeChanged: (value) =>
                                    unawaited(_setVolume(value)),
                                onMute: () => unawaited(_toggleMute()),
                                onRateChanged: (value) =>
                                    unawaited(_setRate(value)),
                                onAudio: () => unawaited(_showAudioTracks()),
                                onSubtitle: () =>
                                    unawaited(_showSubtitleTracks()),
                                onChapters: () => unawaited(_showChapters()),
                                onPrevious: () {
                                  final queue = _queue;
                                  if (queue != null && queue.hasPrevious) {
                                    unawaited(
                                      _playQueueIndex(queue.currentIndex - 1),
                                    );
                                  }
                                },
                                onNext: () {
                                  final queue = _queue;
                                  if (queue != null && queue.hasNext) {
                                    unawaited(
                                      _playQueueIndex(queue.currentIndex + 1),
                                    );
                                  }
                                },
                                onEpisodes: () => unawaited(_showEpisodes()),
                                onDiagnostics: _toggleDiagnostics,
                                onQuality: _remotePlayback
                                    ? () => unawaited(_showQualityOptions())
                                    : null,
                                onFullScreen: () =>
                                    unawaited(_toggleFullScreen()),
                                isPip: _isPip,
                                onPip: Platform.isWindows
                                    ? () => unawaited(_togglePip())
                                    : null,
                                onAudioEnhancement: () =>
                                    unawaited(_showAudioEnhancementSheet()),
                                onOpenExternalPlayer: () =>
                                    unawaited(_openInExternalPlayer()),
                                onMinimize: widget.onMinimize,
                                onToggleMaximize: widget.onToggleMaximize,
                                onToggleAlwaysOnTop: widget.onToggleAlwaysOnTop,
                                isAlwaysOnTop: widget.isAlwaysOnTop,
                                isMaximized: widget.isMaximized,
                              ),
                            );
                          },
                        ),
                        if (_currentIntroOutro != null)
                          Positioned(
                            bottom: _controlsVisible ? 120 : 36,
                            right: 28,
                            child: SkipIntroOverlay(
                              label:
                                  _currentIntroOutro!.kind ==
                                      IntroOutroKind.intro
                                  ? (_currentIntroOutro!.label ?? '跳过片头')
                                  : (_queue?.hasNext ?? false
                                        ? '跳过片尾 (下一集)'
                                        : (_currentIntroOutro!.label ??
                                              '跳过片尾')),
                              countdownSeconds: _autoSkipCountdown,
                              onSkip: () => unawaited(
                                _performSkipIntroOutro(_currentIntroOutro!),
                              ),
                              onClose: _dismissCurrentIntroOutro,
                            ),
                          ),
                        SafeArea(
                          child: Align(
                            alignment: const Alignment(0.0, -0.72),
                            child:
                                ValueListenableBuilder<
                                  PlaybackSeekFeedbackState?
                                >(
                                  valueListenable: _interactions.seekFeedback,
                                  builder: (context, feedback, _) {
                                    return AnimatedSwitcher(
                                      duration: AppMotion.responsive(
                                        context,
                                        const Duration(milliseconds: 140),
                                      ),
                                      reverseDuration: AppMotion.responsive(
                                        context,
                                        const Duration(milliseconds: 100),
                                      ),
                                      switchInCurve: const Cubic(
                                        0.16,
                                        1.0,
                                        0.3,
                                        1.0,
                                      ),
                                      switchOutCurve: Curves.easeInCubic,
                                      child:
                                          feedback == null || _speedModeActive
                                          ? const SizedBox.shrink(
                                              key: ValueKey(
                                                'seek-feedback-hidden',
                                              ),
                                            )
                                          : PlaybackSeekFeedback(
                                              key: const ValueKey(
                                                'player-seek-feedback',
                                              ),
                                              deltaSeconds:
                                                  feedback.deltaSeconds,
                                              position: feedback.position,
                                            ),
                                    );
                                  },
                                ),
                          ),
                        ),
                        if (_speedModeActive)
                          SafeArea(
                            child: Align(
                              alignment: const Alignment(0.0, -0.72),
                              child: _SpeedPlaybackIndicator(
                                forward: _speedForward,
                                speed: _longPressSpeed,
                              ),
                            ),
                          ),
                        if (_diagnosticsVisible)
                          Positioned.fill(
                            child: SafeArea(
                              child: LayoutBuilder(
                                builder: (context, constraints) {
                                  final compact = constraints.maxWidth < 720;
                                  final maxHeight = (constraints.maxHeight - 24)
                                      .clamp(220.0, 680.0)
                                      .toDouble();
                                  return Align(
                                    alignment: Alignment.topRight,
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        compact ? 12 : 24,
                                        12,
                                        compact ? 12 : 24,
                                        12,
                                      ),
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: compact ? 520 : 470,
                                          maxHeight: maxHeight,
                                        ),
                                        child: GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () {},
                                          onDoubleTap: () {},
                                          child: PlaybackDiagnosticsPanel(
                                            snapshot: _diagnostics,
                                            loading: _diagnosticsLoading,
                                            onCopy: () =>
                                                unawaited(_copyDiagnostics()),
                                            onRefresh: () => unawaited(
                                              _refreshDiagnostics(),
                                            ),
                                            onClose: _closeDiagnostics,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        if (_nextEpisodeCountdown != null &&
                            _queue?.next != null)
                          NextEpisodeCountdown(
                            item: _queue!.next!,
                            secondsRemaining: _nextEpisodeCountdown!,
                            totalSeconds: _autoNextSeconds,
                            onPlayNow: () {
                              final queue = _queue;
                              if (queue == null || !queue.hasNext) return;
                              _cancelNextEpisodeCountdown(showControls: false);
                              unawaited(
                                _playQueueIndex(
                                  queue.currentIndex + 1,
                                  automatic: true,
                                ),
                              );
                            },
                            onCancel: _cancelNextEpisodeCountdown,
                          ),
                        if (_reconnecting)
                          Positioned(
                            top: 24,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                decoration: AppGlass.decoration(radius: 99),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.spotlight,
                                      ),
                                    ),
                                    SizedBox(width: 10),
                                    Text(
                                      '网络连接恢复中，正在无缝断点续播...',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (_error != null)
                          Center(
                            child: _PlaybackError(
                              message: _error!,
                              onBack: () => unawaited(_close()),
                              onDismiss: () {
                                setState(() => _error = null);
                                _scheduleControlsHide();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlaybackTimeline {
  const _PlaybackTimeline({
    required this.position,
    required this.duration,
    required this.buffer,
  });

  final Duration position;
  final Duration duration;
  final Duration buffer;

  @override
  bool operator ==(Object other) {
    return other is _PlaybackTimeline &&
        other.position == position &&
        other.duration == duration &&
        other.buffer == buffer;
  }

  @override
  int get hashCode => Object.hash(position, duration, buffer);
}

class _EpisodeSheet extends StatelessWidget {
  const _EpisodeSheet({required this.queue});

  final PlaybackQueue queue;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: 28,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620, maxHeight: 640),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.video_collection_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '选集',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${queue.items.length} 集 · 当前第 ${queue.currentIndex + 1} 集',
                                style: const TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                        itemCount: queue.items.length,
                        itemBuilder: (context, index) {
                          final item = queue.items[index];
                          final selected = index == queue.currentIndex;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Material(
                              color: selected
                                  ? AppColors.glassSelected
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                key: ValueKey('episode-$index'),
                                borderRadius: BorderRadius.circular(14),
                                onTap: selected
                                    ? null
                                    : () => Navigator.of(context).pop(index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 30,
                                        child: selected
                                            ? const Icon(
                                                Icons.play_arrow_rounded,
                                                color: AppColors.spotlight,
                                              )
                                            : Text(
                                                '${index + 1}',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  color: AppColors.textTertiary,
                                                  fontFamily: 'Cascadia Mono',
                                                  fontSize: 11,
                                                ),
                                              ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _queueItemTitle(item),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _queueItemStatus(item, selected),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.textTertiary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _queueItemTitle(MediaItem item) {
  final season = item.parentIndexNumber;
  final episode = item.indexNumber;
  final prefix = season == 0
      ? '特别篇${episode == null ? '' : ' ${episode.toString().padLeft(2, '0')}'}'
      : season == null && episode == null
      ? ''
      : 'S${(season ?? 0).toString().padLeft(2, '0')}'
            'E${(episode ?? 0).toString().padLeft(2, '0')}';
  return prefix.isEmpty ? item.name : '$prefix · ${item.name}';
}

String _queueItemStatus(MediaItem item, bool selected) {
  if (selected) return '正在播放';
  if (item.resumePosition > Duration.zero) {
    return '上次看到 ${_queueTime(item.resumePosition)}';
  }
  if (item.played) return '已播放';
  return item.runTime == null ? '未播放' : '时长 ${_queueTime(item.runTime!)}';
}

String _queueTime(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes.remainder(60);
  final seconds = value.inSeconds.remainder(60);
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

Color _subtitleForeground(SubtitleAppearance appearance) {
  return switch (appearance) {
    SubtitleAppearance.cinema => Colors.white,
    SubtitleAppearance.warm => const Color(0xFFFFE79A),
    SubtitleAppearance.highContrast => Colors.white,
  };
}

Color _subtitleBackground(SubtitleAppearance appearance) {
  return appearance == SubtitleAppearance.highContrast
      ? const Color(0xC4000000)
      : Colors.transparent;
}

List<Shadow> _subtitleShadows(SubtitleAppearance appearance) {
  if (appearance == SubtitleAppearance.highContrast) return const [];
  return const [
    Shadow(color: Colors.black, blurRadius: 5, offset: Offset(0, 2)),
    Shadow(color: Colors.black, blurRadius: 10),
  ];
}

String _subtitleDelayLabel(int milliseconds) {
  if (milliseconds == 0) return '0.0 秒';
  final seconds = milliseconds / 1000;
  return '${seconds > 0 ? '+' : ''}${seconds.toStringAsFixed(1)} 秒';
}

class _SubtitleSheet extends StatefulWidget {
  const _SubtitleSheet({
    required this.preferences,
    required this.options,
    required this.onPreferencesChanged,
    this.onPickLocalSubtitle,
    this.onOpenOnlineSubtitles,
  });

  final SubtitlePreferences preferences;
  final List<_TrackMenuOption> options;
  final ValueChanged<SubtitlePreferences> onPreferencesChanged;
  final VoidCallback? onPickLocalSubtitle;
  final VoidCallback? onOpenOnlineSubtitles;

  @override
  State<_SubtitleSheet> createState() => _SubtitleSheetState();
}

class _SubtitleSheetState extends State<_SubtitleSheet> {
  late SubtitlePreferences _preferences = widget.preferences;

  void _update(SubtitlePreferences preferences) {
    setState(() => _preferences = preferences);
    widget.onPreferencesChanged(preferences);
  }

  void _adjustDelay(int delta) {
    _update(
      _preferences.copyWith(
        delayMilliseconds: (_preferences.delayMilliseconds + delta).clamp(
          -10000,
          10000,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: 28,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 640,
                maxHeight: height * 0.88,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.subtitles_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '字幕与显示',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                '调整会即时应用，并自动用于下次播放',
                                style: TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  if (widget.onPickLocalSubtitle != null ||
                      widget.onOpenOnlineSubtitles != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          if (widget.onPickLocalSubtitle != null)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onPickLocalSubtitle!();
                                },
                                icon: const Icon(
                                  Icons.folder_open_rounded,
                                  size: 17,
                                ),
                                label: const Text('加载本地字幕'),
                              ),
                            ),
                          if (widget.onPickLocalSubtitle != null &&
                              widget.onOpenOnlineSubtitles != null)
                            const SizedBox(width: 10),
                          if (widget.onOpenOnlineSubtitles != null)
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  widget.onOpenOnlineSubtitles!();
                                },
                                icon: const Icon(
                                  Icons.cloud_download_rounded,
                                  size: 17,
                                ),
                                label: const Text('在线搜索字幕'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                        children: [
                          Container(
                            key: const ValueKey('subtitle-preview'),
                            height: 92,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFF1D2230), Color(0xFF090B10)],
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              '在光影之间，故事正在发生。',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                height: 1.35,
                                fontSize: _preferences.fontSize.clamp(18, 32),
                                color: _subtitleForeground(
                                  _preferences.appearance,
                                ),
                                backgroundColor: _subtitleBackground(
                                  _preferences.appearance,
                                ),
                                fontWeight: FontWeight.w600,
                                shadows: _subtitleShadows(
                                  _preferences.appearance,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          const _SheetLabel('字幕风格'),
                          const SizedBox(height: 9),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final appearance
                                  in SubtitleAppearance.values)
                                ChoiceChip(
                                  key: ValueKey(
                                    'subtitle-style-${appearance.name}',
                                  ),
                                  label: Text(appearance.label),
                                  selected:
                                      _preferences.appearance == appearance,
                                  onSelected: (_) => _update(
                                    _preferences.copyWith(
                                      appearance: appearance,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _PreferenceSlider(
                            label: '字号',
                            valueLabel: '${_preferences.fontSize.round()} px',
                            value: _preferences.fontSize,
                            min: 18,
                            max: 42,
                            divisions: 12,
                            onChanged: (value) =>
                                _update(_preferences.copyWith(fontSize: value)),
                          ),
                          _PreferenceSlider(
                            label: '垂直位置',
                            valueLabel:
                                '距底部 ${_preferences.bottomPadding.round()} px',
                            value: _preferences.bottomPadding,
                            min: 48,
                            max: 180,
                            divisions: 11,
                            onChanged: (value) => _update(
                              _preferences.copyWith(bottomPadding: value),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '字幕延迟',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 3),
                                    Text(
                                      '正值延后，负值提前',
                                      style: TextStyle(
                                        color: AppColors.textTertiary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton.outlined(
                                key: const ValueKey('subtitle-delay-minus'),
                                tooltip: '字幕提前 0.1 秒',
                                onPressed: () => _adjustDelay(-100),
                                icon: const Icon(Icons.remove_rounded),
                              ),
                              SizedBox(
                                width: 82,
                                child: TextButton(
                                  key: const ValueKey('subtitle-delay-reset'),
                                  onPressed: () => _update(
                                    _preferences.copyWith(delayMilliseconds: 0),
                                  ),
                                  child: Text(
                                    _subtitleDelayLabel(
                                      _preferences.delayMilliseconds,
                                    ),
                                    style: const TextStyle(
                                      fontFamily: 'Cascadia Mono',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                              IconButton.outlined(
                                key: const ValueKey('subtitle-delay-plus'),
                                tooltip: '字幕延后 0.1 秒',
                                onPressed: () => _adjustDelay(100),
                                icon: const Icon(Icons.add_rounded),
                              ),
                            ],
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 18),
                            child: Divider(height: 1),
                          ),
                          const _SheetLabel('字幕轨道'),
                          const SizedBox(height: 8),
                          for (final option in widget.options)
                            Material(
                              color: option.selected
                                  ? AppColors.glassSelected
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  unawaited(option.onSelected());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 28,
                                        child: option.selected
                                            ? const Icon(
                                                Icons.check_rounded,
                                                color: AppColors.spotlight,
                                                size: 20,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              option.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              option.detail,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.textTertiary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        color: AppColors.textTertiary,
        fontFamily: 'Cascadia Mono',
        fontSize: 9,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _PreferenceSlider extends StatelessWidget {
  const _PreferenceSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              valueLabel,
              style: const TextStyle(
                color: AppColors.textTertiary,
                fontFamily: 'Cascadia Mono',
                fontSize: 10,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ChapterSheet extends StatelessWidget {
  const _ChapterSheet({required this.chapters, required this.position});

  final List<MediaChapter> chapters;
  final Duration position;

  @override
  Widget build(BuildContext context) {
    var currentIndex = 0;
    for (var index = 0; index < chapters.length; index++) {
      if (chapters[index].startPosition <= position) currentIndex = index;
    }
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: 28,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 600,
                maxHeight: MediaQuery.sizeOf(context).height * 0.78,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.bookmarks_rounded,
                          color: AppColors.spotlight,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '章节导航',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '共 ${chapters.length} 个章节',
                                style: const TextStyle(
                                  color: AppColors.textTertiary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: PeekSmoothScroll(
                      child: ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                        itemCount: chapters.length,
                        itemBuilder: (context, index) {
                          final chapter = chapters[index];
                          final selected = index == currentIndex;
                          return Material(
                            color: selected
                                ? AppColors.glassSelected
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              key: ValueKey('chapter-option-$index'),
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.of(
                                context,
                              ).pop(chapter.startPosition),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 48,
                                      child: Text(
                                        'CH ${(index + 1).toString().padLeft(2, '0')}',
                                        style: TextStyle(
                                          color: selected
                                              ? AppColors.spotlight
                                              : AppColors.textTertiary,
                                          fontFamily: 'Cascadia Mono',
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Text(
                                        chapter.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      _queueTime(chapter.startPosition),
                                      style: const TextStyle(
                                        color: AppColors.textTertiary,
                                        fontFamily: 'Cascadia Mono',
                                        fontSize: 10,
                                      ),
                                    ),
                                    if (selected) ...[
                                      const SizedBox(width: 10),
                                      const Icon(
                                        Icons.graphic_eq_rounded,
                                        color: AppColors.spotlight,
                                        size: 18,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackSheet extends StatelessWidget {
  const _TrackSheet({
    required this.title,
    required this.icon,
    required this.options,
    required this.emptyMessage,
  });

  final String title;
  final IconData icon;
  final List<_TrackMenuOption> options;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: GlassSurface(
            radius: 24,
            blur: 28,
            tint: AppColors.glassStrong,
            elevated: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 20, 14, 12),
                    child: Row(
                      children: [
                        Icon(icon, color: AppColors.spotlight),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: '关闭',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: options.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(28),
                            child: Text(
                              emptyMessage,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textTertiary,
                              ),
                            ),
                          )
                        : PeekSmoothScroll(
                            child: ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final option = options[index];
                                return Material(
                                  color: option.selected
                                      ? AppColors.glassSelected
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      unawaited(option.onSelected());
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 13,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 28,
                                            child: option.selected
                                                ? const Icon(
                                                    Icons.check_rounded,
                                                    color: AppColors.spotlight,
                                                    size: 20,
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  option.title,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  option.detail,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color:
                                                        AppColors.textTertiary,
                                                    fontSize: 11,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackMenuOption {
  const _TrackMenuOption({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final String detail;
  final bool selected;
  final Future<void> Function() onSelected;
}

class _PlaybackError extends StatelessWidget {
  const _PlaybackError({
    required this.message,
    required this.onBack,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onBack;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      radius: 20,
      blur: 26,
      tint: AppColors.glassStrong,
      elevated: true,
      padding: const EdgeInsets.all(28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.error),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton(onPressed: onDismiss, child: const Text('关闭提示')),
                FilledButton(onPressed: onBack, child: const Text('返回详情')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedPlaybackIndicator extends StatelessWidget {
  const _SpeedPlaybackIndicator({required this.forward, this.speed = 2.0});

  final bool forward;
  final double speed;

  @override
  Widget build(BuildContext context) {
    final themeColor = forward ? AppColors.spotlight : AppColors.cyan;

    final indicator = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.42),
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.16),
                Colors.white.withValues(alpha: 0.04),
                Colors.black.withValues(alpha: 0.38),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: themeColor.withValues(alpha: 0.22),
                blurRadius: 18,
                spreadRadius: 1,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                forward
                    ? Icons.fast_forward_rounded
                    : Icons.fast_rewind_rounded,
                color: themeColor,
                size: 15,
              ),
              const SizedBox(width: 6),
              Text(
                forward ? '${speed.toStringAsFixed(1)}X 倍速播放中' : '快速倒退中',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (AppMotion.isTest) return indicator;
    final beamed = PeekBorderBeam(
      borderRadius: BorderRadius.circular(20),
      beamColor: themeColor,
      secondaryColor: forward ? AppColors.spotlightLight : AppColors.cyanLight,
      duration: const Duration(seconds: 3),
      child: indicator,
    );
    return beamed
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 140))
        .slideY(
          begin: -0.12,
          end: 0,
          duration: const Duration(milliseconds: 160),
          curve: PeekCurves.spatialEnter,
        );
  }
}
