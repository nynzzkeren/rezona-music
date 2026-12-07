import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../../domain/models/anime_models.dart';
import '../repositories/anime_repository.dart';
import 'offline_download_service.dart';

enum VideoFitMode { fit, fill }

/// Singleton root playback manager so video NEVER closes when navigating back to Home!
/// Powers:
/// - Full Watch Screen (YouTube-style portrait & fullscreen landscape)
/// - Top Dynamic Island live capsule (tap to toggle Draggable Floating Mini-Video Window)
/// - Watch Progress Memory (auto-saves exact timestamp every 4 seconds)
/// - Offline File playback when episode is downloaded
/// - Hold-for-2x Speed & Subtitle customization state
class ActivePlaybackManager extends ChangeNotifier {
  ActivePlaybackManager({
    required this.animeRepo,
    required this.downloadService,
  });

  final AnimeRepository animeRepo;
  final OfflineDownloadService downloadService;

  VideoPlayerController? _controller;
  AnimeSeries? _series;
  List<AnimeEpisode> _episodes = const [];
  AnimeEpisode? _currentEpisode;
  AnimeStreamQuality? _selectedQuality;
  AnimeStreamSource? _selectedSource;

  bool _isInitializing = false;
  bool _isFullWatchOpen = false;
  bool _isFloatingWindowVisible = false;
  bool _isPlayingOffline = false;
  bool _autoNextEnabled = true;
  bool _isHolding2x = false;

  // Subtitle preferences (works with Hardsub Indo + optional clean caption overlay / custom style)
  bool _subtitleOverlayEnabled = true;
  String _subtitleLanguage = 'Indonesia (Sub Indo)';
  double _subtitleFontSize = 14.0;
  bool _subtitleBgEnabled = true;

  double _normalSpeed = 1.0;
  double _volume = 1.0;
  VideoFitMode _fitMode = VideoFitMode.fit;
  String? _error;
  String? _resumedNotice;

  Timer? _progressSaveTimer;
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

  bool get subtitleOverlayEnabled => _subtitleOverlayEnabled;
  String get subtitleLanguage => _subtitleLanguage;
  double get subtitleFontSize => _subtitleFontSize;
  bool get subtitleBgEnabled => _subtitleBgEnabled;

  double get playbackSpeed => _isHolding2x ? 2.0 : _normalSpeed;
  double get normalSpeed => _normalSpeed;
  double get volume => _volume;
  VideoFitMode get fitMode => _fitMode;
  String? get error => _error;
  String? get resumedNotice => _resumedNotice;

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
      notifyListeners();
      return;
    }

    await _loadAndPlayEpisode(episode);
  }

  /// Minimizes the full Watch Screen into the Draggable Floating Video Window + Dynamic Island
  /// WITHOUT stopping or closing the video!
  void minimizeToFloatingWindow() {
    _isFullWatchOpen = false;
    _isFloatingWindowVisible = true;
    notifyListeners();
  }

  /// Toggles the Draggable Floating Video Window when user taps the Dynamic Island pill.
  void toggleFloatingWindowFromIsland() {
    if (!hasActiveVideo) return;
    _isFloatingWindowVisible = !_isFloatingWindowVisible;
    notifyListeners();
  }

  /// Re-expands from Floating Window or Dynamic Island back into the Full Watch Screen.
  void expandToFullWatch() {
    if (!hasActiveVideo) return;
    _isFloatingWindowVisible = false;
    _isFullWatchOpen = true;
    notifyListeners();
  }

  /// Completely stops playback and closes the floating window + Dynamic Island.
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
    _isFullWatchOpen = false;
    _isFloatingWindowVisible = false;
    _isPlayingOffline = false;
    _error = null;
    notifyListeners();
  }

  Future<void> _loadAndPlayEpisode(AnimeEpisode ep) async {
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
      await _initControllerFromFile(File(offlineRec.filePath));
      return;
    }

    _isPlayingOffline = false;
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

    await switchSource(preferredSource, checkSavedResume: true);
  }

  Future<void> _initControllerFromFile(File file) async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onControllerTick);
    await old?.dispose();

    try {
      final ctrl = VideoPlayerController.file(file);
      await _finishControllerSetup(ctrl, checkSavedResume: true);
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
  }) async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onControllerTick);
    await old?.dispose();

    _isInitializing = true;
    _error = null;
    _isPlayingOffline = false;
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
      await _finishControllerSetup(ctrl, resumeAt: resumeAt, checkSavedResume: checkSavedResume);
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

    await ctrl.play();
    ctrl.addListener(_onControllerTick);
    _controller = ctrl;
    _isInitializing = false;
    _startProgressSaver();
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
    }
    notifyListeners();
  }

  void togglePlayPause() {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    if (ctrl.value.isPlaying) {
      ctrl.pause();
    } else {
      ctrl.play();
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
    notifyListeners();
  }

  void seekTo(Duration position) {
    _controller?.seekTo(position);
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

  void updateSubtitleSettings({
    bool? enabled,
    String? language,
    double? fontSize,
    bool? bgEnabled,
  }) {
    if (enabled != null) _subtitleOverlayEnabled = enabled;
    if (language != null) _subtitleLanguage = language;
    if (fontSize != null) _subtitleFontSize = fontSize;
    if (bgEnabled != null) _subtitleBgEnabled = bgEnabled;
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
