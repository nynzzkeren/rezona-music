import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../../domain/models/anime_models.dart';
import '../repositories/anime_repository.dart';
import 'offline_download_service.dart';
import 'system_pip_island_service.dart';
import 'watch_party_service.dart';

enum VideoFitMode { fit, fill }

/// Singleton root playback manager:
/// - Keeps video playing across in-app navigation (in-app mini floating window)
/// - Bridges to Native Android Outside-APK Dynamic Island + Floating Video Window when user exits APK
/// - Synchronizes live Play / Pause / Seek / Episode with Watch Party ("Nonton Bareng") rooms
/// - Saves exact watched timestamp every 4 seconds & auto-resumes
/// - Supports Offline MP4 playback & Hold-for-2x Speed
class ActivePlaybackManager extends ChangeNotifier {
  ActivePlaybackManager({
    required this.animeRepo,
    required this.downloadService,
    required this.watchPartyService,
    required this.pipIslandService,
  }) {
    watchPartyService.getLocalPlaybackSnapshot = _buildSnapshot;
    watchPartyService.onRemoteSync = _handleRemoteWatchPartySync;
    pipIslandService.onOverlayReturnedToApp = _handleOverlayReturnedToApp;
  }

  final AnimeRepository animeRepo;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;

  VideoPlayerController? _controller;
  AnimeSeries? _series;
  List<AnimeEpisode> _episodes = const [];
  AnimeEpisode? _currentEpisode;
  AnimeStreamQuality? _selectedQuality;
  AnimeStreamSource? _selectedSource;
  String _activeOfflineFilePath = '';

  bool _isInitializing = false;
  bool _isFullWatchOpen = false;
  bool _isFloatingWindowVisible = false;
  bool _isPlayingOffline = false;
  bool _autoNextEnabled = true;
  bool _isHolding2x = false;

  double _normalSpeed = 1.0;
  double _volume = 1.0;
  VideoFitMode _fitMode = VideoFitMode.fit;
  String? _error;
  String? _resumedNotice;

  Timer? _progressSaveTimer;
  int _lastNativeSyncMs = 0;
  VoidCallback? onEpisodeEndedAutoNext;

  VideoPlayerController? get controller => _controller;
  AnimeSeries? get series => _series;
  List<AnimeEpisode> get episodes => _episodes;
  AnimeEpisode? get currentEpisode => _currentEpisode;
  AnimeStreamQuality? get selectedQuality => _selectedQuality;
  AnimeStreamSource? get selectedSource => _selectedSource;

  bool get hasActiveVideo => _series != null && _currentEpisode != null;
  bool get isInitializing => _isInitializing;
  bool get isFullWatchOpen => _isFullWatchOpen;
  bool get isFloatingWindowVisible => _isFloatingWindowVisible;
  bool get isPlayingOffline => _isPlayingOffline;
  bool get autoNextEnabled => _autoNextEnabled;
  bool get isHolding2x => _isHolding2x;
  bool get isPlaying => _controller?.value.isPlaying ?? false;

  double get playbackSpeed => _isHolding2x ? 2.0 : _normalSpeed;
  double get normalSpeed => _normalSpeed;
  double get volume => _volume;
  VideoFitMode get fitMode => _fitMode;
  String? get error => _error;
  String? get resumedNotice => _resumedNotice;

  WatchPartySyncPayload? _buildSnapshot() {
    if (!hasActiveVideo) return null;
    return WatchPartySyncPayload(
      action: 'sync_state',
      series: _series,
      episodeNumber: _currentEpisode!.episode,
      positionMs: _controller?.value.position.inMilliseconds ?? 0,
      isPlaying: isPlaying,
      senderName: watchPartyService.nickname,
    );
  }

  Future<void> _handleRemoteWatchPartySync(WatchPartySyncPayload payload) async {
    final targetSeries = payload.series ?? _series;
    if (targetSeries == null) return;

    final sameEp = _series?.id == targetSeries.id &&
        _currentEpisode?.episode == payload.episodeNumber &&
        _controller != null &&
        _controller!.value.isInitialized;

    if (!sameEp) {
      try {
        final eps = await animeRepo.getEpisodesWithStreams(targetSeries.id);
        final match = eps.cast<AnimeEpisode?>().firstWhere(
              (e) => e != null && e.episode == payload.episodeNumber,
              orElse: () => eps.isNotEmpty ? eps.first : null,
            );
        if (match != null) {
          _series = targetSeries;
          _episodes = eps;
          _isFullWatchOpen = true;
          _isFloatingWindowVisible = false;
          notifyListeners();
          await _loadAndPlayEpisode(
            match,
            overrideResumeAt: Duration(milliseconds: payload.positionMs),
            autoPlay: payload.isPlaying,
          );
        }
      } catch (_) {}
      return;
    }

    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    final driftMs = (ctrl.value.position.inMilliseconds - payload.positionMs).abs();
    if (driftMs > 2600 || payload.action == 'seek') {
      await ctrl.seekTo(Duration(milliseconds: payload.positionMs));
    }
    if (payload.isPlaying && !ctrl.value.isPlaying) {
      await ctrl.play();
    } else if (!payload.isPlaying && ctrl.value.isPlaying) {
      await ctrl.pause();
    }
    _pushStateToNativeIsland(force: true);
    notifyListeners();
  }

  void _handleOverlayReturnedToApp(
    String returnedEpisode,
    int positionMs,
    bool shouldPlay,
    bool wasClosed,
  ) {
    if (wasClosed) {
      stopAndClose();
      return;
    }
    // If user tapped Next Episode inside Outside-APK Dynamic Island, switch to that episode!
    if (returnedEpisode.isNotEmpty &&
        _currentEpisode != null &&
        returnedEpisode != _currentEpisode!.episode) {
      final match = _episodes.cast<AnimeEpisode?>().firstWhere(
            (e) => e != null && e.episode == returnedEpisode,
            orElse: () => null,
          );
      if (match != null) {
        _loadAndPlayEpisode(
          match,
          overrideResumeAt: Duration(milliseconds: positionMs),
          autoPlay: shouldPlay,
        );
        return;
      }
    }

    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (positionMs > 0 && positionMs < ctrl.value.duration.inMilliseconds) {
      ctrl.seekTo(Duration(milliseconds: positionMs));
    }
    if (shouldPlay && !ctrl.value.isPlaying) {
      ctrl.play();
    } else if (!shouldPlay && ctrl.value.isPlaying) {
      ctrl.pause();
    }
    notifyListeners();
  }

  void _pushStateToNativeIsland({bool force = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastNativeSyncMs < 1500) return;
    _lastNativeSyncMs = now;

    if (!hasActiveVideo) {
      pipIslandService.clearActiveStream();
      return;
    }

    final s = _series;
    final nativePlaylist = <NativeIslandEpisodeItem>[];
    if (s != null) {
      for (final item in _episodes) {
        final offRec = downloadService.getRecord(s.id, item.episode);
        final offPath = (offRec != null && File(offRec.filePath).existsSync()) ? offRec.filePath : '';
        String bestUrl = '';
        if (item.streams.isNotEmpty) {
          final prefQ = item.streams.firstWhere(
            (q) => q.resolution.contains('720') || q.resolution.contains('480'),
            orElse: () => item.streams.first,
          );
          if (prefQ.sources.isNotEmpty) {
            final prefSrc = prefQ.sources.firstWhere(
              (src) => src.url.contains('animekita') || src.url.endsWith('.mp4'),
              orElse: () => prefQ.sources.first,
            );
            bestUrl = prefSrc.url;
          }
        }
        if (bestUrl.isNotEmpty || offPath.isNotEmpty) {
          nativePlaylist.add(
            NativeIslandEpisodeItem(
              episode: item.episode,
              streamUrl: bestUrl,
              offlinePath: offPath,
            ),
          );
        }
      }
    }

    pipIslandService.updateActiveStreamForExit(
      hasActiveVideo: true,
      title: _series?.title ?? 'AetherAni',
      studio: _series?.studio ?? 'Sub Indo',
      coverUrl: _series?.cover ?? '',
      episode: _currentEpisode?.episode ?? '1',
      streamUrl: _isPlayingOffline ? '' : (_selectedSource?.url ?? ''),
      offlineFilePath: _isPlayingOffline ? _activeOfflineFilePath : '',
      positionMs: _controller?.value.position.inMilliseconds ?? 0,
      isPlaying: isPlaying,
      playlist: nativePlaylist,
    );
  }

  /// Called when app moves to background (`paused`) while outside-APK overlay permission is active
  /// so the in-app audio doesn't double-play on top of the outside-APK Dynamic Island overlay!
  void pauseForOutsideOverlayHandoff() {
    if (!hasActiveVideo) return;
    _pushStateToNativeIsland(force: true);
    if (pipIslandService.hasOverlayPermission && (_controller?.value.isPlaying ?? false)) {
      _controller?.pause();
    }
  }

  /// Starts or resumes an episode and opens the full YouTube-style Watch Screen.
  Future<void> openEpisode({
    required AnimeSeries series,
    required List<AnimeEpisode> episodes,
    required AnimeEpisode episode,
  }) async {
    final isSameEpisode = _series?.id == series.id &&
        _currentEpisode?.episode == episode.episode &&
        _controller != null &&
        _controller!.value.isInitialized;

    _series = series;
    _episodes = episodes;
    _isFullWatchOpen = true;
    _isFloatingWindowVisible = false;
    notifyListeners();

    if (isSameEpisode) {
      if (!isPlaying) await _controller?.play();
      _pushStateToNativeIsland(force: true);
      notifyListeners();
      return;
    }

    await _loadAndPlayEpisode(episode);
    watchPartyService.broadcastCurrentSnapshot(action: 'episode');
  }

  /// Minimizes the full Watch Screen into the in-app floating mini-player WITHOUT closing the video.
  void minimizeToFloatingWindow() {
    _isFullWatchOpen = false;
    _isFloatingWindowVisible = true;
    notifyListeners();
  }

  /// Re-expands from Floating Window back into the Full Watch Screen.
  void expandToFullWatch() {
    if (!hasActiveVideo) return;
    _isFloatingWindowVisible = false;
    _isFullWatchOpen = true;
    notifyListeners();
  }

  /// Completely stops playback and closes all mini/overlay players.
  Future<void> stopAndClose() async {
    await _saveCurrentProgress();
    _progressSaveTimer?.cancel();
    final old = _controller;
    _controller = null;
    old?.removeListener(_onControllerTick);
    await old?.dispose();

    _series = null;
    _currentEpisode = null;
    _episodes = const [];
    _selectedQuality = null;
    _selectedSource = null;
    _activeOfflineFilePath = '';
    _isFullWatchOpen = false;
    _isFloatingWindowVisible = false;
    _isPlayingOffline = false;
    _error = null;
    pipIslandService.clearActiveStream();
    notifyListeners();
  }

  Future<void> _loadAndPlayEpisode(
    AnimeEpisode ep, {
    Duration? overrideResumeAt,
    bool autoPlay = true,
  }) async {
    await _saveCurrentProgress();
    _isInitializing = true;
    _error = null;
    _resumedNotice = null;
    _currentEpisode = ep;
    notifyListeners();

    final s = _series;
    if (s == null) return;

    // 1. Check Offline Download First!
    final offlineRec = downloadService.getRecord(s.id, ep.episode);
    if (offlineRec != null && File(offlineRec.filePath).existsSync()) {
      _isPlayingOffline = true;
      _activeOfflineFilePath = offlineRec.filePath;
      await _initControllerFromFile(
        File(offlineRec.filePath),
        resumeAt: overrideResumeAt,
        autoPlay: autoPlay,
      );
      return;
    }

    _isPlayingOffline = false;
    _activeOfflineFilePath = '';
    AnimeEpisode resolved = ep;
    if (resolved.streams.isEmpty) {
      try {
        final refreshed = await animeRepo.getEpisodesWithStreams(s.id, forceRefresh: true);
        _episodes = refreshed;
        final match = refreshed.cast<AnimeEpisode?>().firstWhere(
              (item) => item != null && item.episode == ep.episode,
              orElse: () => null,
            );
        if (match != null) resolved = match;
      } catch (_) {}
    }

    if (resolved.streams.isEmpty) {
      _isInitializing = false;
      _error = 'Link video belum tersedia untuk Episode ${resolved.episode}.';
      notifyListeners();
      return;
    }

    final preferredQuality = resolved.streams.firstWhere(
      (q) => q.resolution.contains('720') || q.resolution.contains('480'),
      orElse: () => resolved.streams.first,
    );
    final preferredSource = preferredQuality.sources.firstWhere(
      (src) => src.url.contains('animekita') || src.url.endsWith('.mp4'),
      orElse: () => preferredQuality.sources.first,
    );

    _currentEpisode = resolved;
    _selectedQuality = preferredQuality;
    _selectedSource = preferredSource;

    await switchSource(
      preferredSource,
      resumeAt: overrideResumeAt,
      checkSavedResume: overrideResumeAt == null,
      autoPlay: autoPlay,
    );
  }

  Future<void> _initControllerFromFile(
    File file, {
    Duration? resumeAt,
    bool autoPlay = true,
  }) async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onControllerTick);
    await old?.dispose();

    try {
      final ctrl = VideoPlayerController.file(file);
      await _finishControllerSetup(
        ctrl,
        resumeAt: resumeAt,
        checkSavedResume: resumeAt == null,
        autoPlay: autoPlay,
      );
    } catch (_) {
      _isInitializing = false;
      _error = 'Gagal memutar file offline.';
      notifyListeners();
    }
  }

  Future<void> switchSource(
    AnimeStreamSource source, {
    AnimeStreamQuality? quality,
    Duration? resumeAt,
    bool checkSavedResume = false,
    bool autoPlay = true,
  }) async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onControllerTick);
    await old?.dispose();

    _isInitializing = true;
    _error = null;
    _isPlayingOffline = false;
    _activeOfflineFilePath = '';
    _selectedSource = source;
    if (quality != null) _selectedQuality = quality;
    notifyListeners();

    try {
      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(source.url),
        httpHeaders: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0',
        },
      );
      await _finishControllerSetup(
        ctrl,
        resumeAt: resumeAt,
        checkSavedResume: checkSavedResume,
        autoPlay: autoPlay,
      );
    } catch (_) {
      _isInitializing = false;
      _error = 'Gagal memutar server ${source.serverLabel}. Coba ganti server/resolusi.';
      notifyListeners();
    }
  }

  Future<void> _finishControllerSetup(
    VideoPlayerController ctrl, {
    Duration? resumeAt,
    bool checkSavedResume = false,
    bool autoPlay = true,
  }) async {
    await ctrl.initialize();
    await ctrl.setPlaybackSpeed(_normalSpeed);
    await ctrl.setVolume(_volume);

    Duration? targetPos = resumeAt;
    if (targetPos == null && checkSavedResume && _series != null && _currentEpisode != null) {
      final savedMs = animeRepo.getSavedPositionMs(_series!.id, _currentEpisode!.episode);
      if (savedMs > 5000 && savedMs < ctrl.value.duration.inMilliseconds - 10000) {
        targetPos = Duration(milliseconds: savedMs);
        final m = targetPos.inMinutes.toString().padLeft(2, '0');
        final s = targetPos.inSeconds.remainder(60).toString().padLeft(2, '0');
        _resumedNotice = 'Melanjutkan dari $m:$s';
      }
    }

    if (targetPos != null && targetPos < ctrl.value.duration) {
      await ctrl.seekTo(targetPos);
    }

    if (autoPlay) {
      await ctrl.play();
    }
    ctrl.addListener(_onControllerTick);
    _controller = ctrl;
    _isInitializing = false;
    _startProgressSaver();
    _pushStateToNativeIsland(force: true);
    notifyListeners();
  }

  void _startProgressSaver() {
    _progressSaveTimer?.cancel();
    _progressSaveTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      _saveCurrentProgress();
    });
  }

  Future<void> _saveCurrentProgress() async {
    final s = _series;
    final ep = _currentEpisode;
    final ctrl = _controller;
    if (s == null || ep == null || ctrl == null || !ctrl.value.isInitialized) return;
    await animeRepo.recordWatchHistory(
      s,
      ep.episode,
      positionMs: ctrl.value.position.inMilliseconds,
      durationMs: ctrl.value.duration.inMilliseconds,
    );
  }

  bool _endedDispatched = false;

  void _onControllerTick() {
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      final dur = ctrl.value.duration;
      final pos = ctrl.value.position;
      if (_autoNextEnabled &&
          !_endedDispatched &&
          dur.inSeconds > 15 &&
          pos >= dur - const Duration(milliseconds: 600)) {
        _endedDispatched = true;
        onEpisodeEndedAutoNext?.call();
      } else if (pos < dur - const Duration(seconds: 3)) {
        _endedDispatched = false;
      }
      _pushStateToNativeIsland();
    }
    notifyListeners();
  }

  void togglePlayPause() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      ctrl.pause();
      _pushStateToNativeIsland(force: true);
      watchPartyService.broadcastCurrentSnapshot(action: 'pause');
    } else {
      ctrl.play();
      _pushStateToNativeIsland(force: true);
      watchPartyService.broadcastCurrentSnapshot(action: 'play');
    }
    notifyListeners();
  }

  void seekRelative(int seconds) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final target = ctrl.value.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > ctrl.value.duration ? ctrl.value.duration : target);
    ctrl.seekTo(clamped);
    _pushStateToNativeIsland(force: true);
    watchPartyService.broadcastPlaybackSync(
      action: 'seek',
      series: _series,
      episodeNumber: _currentEpisode?.episode ?? '1',
      positionMs: clamped.inMilliseconds,
      isPlaying: ctrl.value.isPlaying,
    );
    notifyListeners();
  }

  void seekTo(Duration position) {
    _controller?.seekTo(position);
    _pushStateToNativeIsland(force: true);
    watchPartyService.broadcastPlaybackSync(
      action: 'seek',
      series: _series,
      episodeNumber: _currentEpisode?.episode ?? '1',
      positionMs: position.inMilliseconds,
      isPlaying: _controller?.value.isPlaying ?? false,
    );
    notifyListeners();
  }

  void setNormalSpeed(double speed) {
    _normalSpeed = speed;
    if (!_isHolding2x) {
      _controller?.setPlaybackSpeed(speed);
    }
    notifyListeners();
  }

  /// Long-press anywhere on video to temporarily boost speed to 2.0x!
  void setHold2xSpeed(bool holding) {
    if (_isHolding2x == holding) return;
    _isHolding2x = holding;
    _controller?.setPlaybackSpeed(holding ? 2.0 : _normalSpeed);
    notifyListeners();
  }

  void setVolume(double nextVol) {
    _volume = nextVol.clamp(0.0, 1.0);
    _controller?.setVolume(_volume);
    notifyListeners();
  }

  void toggleFitMode() {
    _fitMode = _fitMode == VideoFitMode.fit ? VideoFitMode.fill : VideoFitMode.fit;
    notifyListeners();
  }

  void toggleAutoNext() {
    _autoNextEnabled = !_autoNextEnabled;
    notifyListeners();
  }

  @override
  void dispose() {
    _progressSaveTimer?.cancel();
    _controller?.removeListener(_onControllerTick);
    _controller?.dispose();
    super.dispose();
  }
}
