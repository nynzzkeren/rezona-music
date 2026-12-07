import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../vault/views/key_vault_screen.dart';

enum _VideoFitMode { fit, fill }

/// YouTube-Style Anime Watch Screen & Pro Video Player:
/// - Portrait: 16:9 Player pinned at top + scrollable Title, Action Bar, Episode Grid, & Synopsis below.
/// - Fullscreen Landscape: Edge-to-edge player with Double-Tap ±10s, Vertical Volume Swipe,
///   Skip Opening (+85s), Screen Lock, Fit/Fill Zoom, Speed (0.5x–2.0x), Quality/Mirror Switcher, & Auto-Next.
class AnimePlayerScreen extends StatefulWidget {
  const AnimePlayerScreen({
    super.key,
    required this.series,
    required this.episodes,
    required this.initialEpisode,
    required this.animeRepo,
    required this.keyVault,
  });

  final AnimeSeries series;
  final List<AnimeEpisode> episodes;
  final AnimeEpisode initialEpisode;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;

  @override
  State<AnimePlayerScreen> createState() => _AnimePlayerScreenState();
}

class _AnimePlayerScreenState extends State<AnimePlayerScreen> {
  late AnimeEpisode _currentEpisode;
  VideoPlayerController? _controller;
  AnimeStreamQuality? _selectedQuality;
  AnimeStreamSource? _selectedSource;

  bool _isInitializing = true;
  bool _showHud = true;
  bool _isFullscreen = false;
  bool _isLocked = false;
  bool _autoNextEnabled = true;
  bool _synopsisExpanded = false;
  double _playbackSpeed = 1.0;
  double _volume = 1.0;
  _VideoFitMode _fitMode = _VideoFitMode.fit;

  String? _error;
  String? _seekFeedbackText;
  double? _activeVolumeHud;
  Timer? _hudTimer;
  Timer? _feedbackTimer;
  bool _autoNextTriggered = false;

  @override
  void initState() {
    super.initState();
    _currentEpisode = widget.initialEpisode;
    _initEpisodeStreams(_currentEpisode);
  }

  Future<void> _initEpisodeStreams(AnimeEpisode ep) async {
    _autoNextTriggered = false;
    setState(() {
      _isInitializing = true;
      _error = null;
    });

    AnimeEpisode resolved = ep;
    if (resolved.streams.isEmpty) {
      try {
        final refreshed = await widget.animeRepo.getEpisodesWithStreams(
          widget.series.id,
          forceRefresh: true,
        );
        final match = refreshed.cast<AnimeEpisode?>().firstWhere(
              (item) => item != null && item.episode == ep.episode,
              orElse: () => null,
            );
        if (match != null) resolved = match;
      } catch (_) {}
    }

    if (resolved.streams.isEmpty) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _error = 'Link video belum tersedia untuk Episode ${resolved.episode}.';
      });
      return;
    }

    final preferredQuality = resolved.streams.firstWhere(
      (q) => q.resolution.contains('720') || q.resolution.contains('480'),
      orElse: () => resolved.streams.first,
    );
    final preferredSource = preferredQuality.sources.firstWhere(
      (s) => s.url.contains('animekita') || s.url.endsWith('.mp4'),
      orElse: () => preferredQuality.sources.first,
    );

    _currentEpisode = resolved;
    _selectedQuality = preferredQuality;
    _selectedSource = preferredSource;

    await _startVideoSource(preferredSource);
  }

  Future<void> _startVideoSource(AnimeStreamSource source, {Duration? resumeAt}) async {
    final old = _controller;
    _controller = null;
    old?.removeListener(_onPlayerTick);
    await old?.dispose();

    setState(() {
      _isInitializing = true;
      _error = null;
      _selectedSource = source;
    });

    try {
      final ctrl = VideoPlayerController.networkUrl(
        Uri.parse(source.url),
        httpHeaders: const {
          'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0',
        },
      );
      await ctrl.initialize();
      await ctrl.setPlaybackSpeed(_playbackSpeed);
      await ctrl.setVolume(_volume);
      if (resumeAt != null && resumeAt < ctrl.value.duration) {
        await ctrl.seekTo(resumeAt);
      }
      await ctrl.play();
      ctrl.addListener(_onPlayerTick);
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _controller = ctrl;
        _isInitializing = false;
      });
      _scheduleHideHud();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _error = 'Gagal memutar server ${source.serverLabel}. Coba ganti server/resolusi.';
      });
    }
  }

  void _onPlayerTick() {
    if (!mounted) return;
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      final dur = ctrl.value.duration;
      final pos = ctrl.value.position;
      if (_autoNextEnabled &&
          !_autoNextTriggered &&
          dur.inSeconds > 15 &&
          pos >= dur - const Duration(milliseconds: 500)) {
        _autoNextTriggered = true;
        _switchToNextEpisode();
      }
    }
    setState(() {});
  }

  void _scheduleHideHud() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showHud = false);
      }
    });
  }

  void _flashSeekFeedback(String text) {
    _feedbackTimer?.cancel();
    setState(() => _seekFeedbackText = text);
    _feedbackTimer = Timer(const Duration(milliseconds: 850), () {
      if (mounted) setState(() => _seekFeedbackText = null);
    });
  }

  void _seekRelative(int seconds) {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final target = ctrl.value.position + Duration(seconds: seconds);
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > ctrl.value.duration ? ctrl.value.duration : target);
    ctrl.seekTo(clamped);
    _flashSeekFeedback(seconds > 0 ? '+${seconds}s' : '${seconds}s');
    _scheduleHideHud();
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    if (_isFullscreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _selectEpisode(AnimeEpisode ep) async {
    if (ep.episode == _currentEpisode.episode) return;
    final outcome = await widget.keyVault.unlockEpisode(widget.series.id, ep.episode);
    if (!mounted) return;

    if (!outcome.canWatch) {
      _controller?.pause();
      await showKeyVaultBottomSheet(
        context: context,
        keyVault: widget.keyVault,
        reasonMessage:
            'Key habis untuk Episode ${ep.episode}. Tonton 1 iklan (+5 Key) atau 2 iklan (+7 Key).',
      );
      return;
    }

    if (outcome.status == UnlockEpisodeStatus.unlockedWithKeyPlusBonus) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: LiquidGlassColors.slateSurface,
          content: Text(
            '1 Key terpakai — Bonus 3 Episode Gratis aktif.',
            style: TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    await widget.animeRepo.recordWatchHistory(widget.series, ep.episode);
    await _initEpisodeStreams(ep);
  }

  Future<void> _switchToNextEpisode() async {
    final idx = widget.episodes.indexWhere((e) => e.episode == _currentEpisode.episode);
    if (idx < 0 || idx + 1 >= widget.episodes.length) return;
    await _selectEpisode(widget.episodes[idx + 1]);
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
    _feedbackTimer?.cancel();
    _controller?.removeListener(_onPlayerTick);
    _controller?.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  Widget _buildVideoStage() {
    final ctrl = _controller;
    final pos = ctrl?.value.position ?? Duration.zero;
    final dur = ctrl?.value.duration ?? Duration.zero;
    final playing = ctrl?.value.isPlaying ?? false;

    return Container(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() => _showHud = !_showHud);
              if (_showHud) _scheduleHideHud();
            },
            onDoubleTapDown: (details) {
              if (_isLocked) return;
              final isRight = details.localPosition.dx > constraints.maxWidth * 0.5;
              _seekRelative(isRight ? 10 : -10);
            },
            onVerticalDragUpdate: (details) {
              if (_isLocked || ctrl == null) return;
              final delta = -details.delta.dy / 160.0;
              final nextVol = (_volume + delta).clamp(0.0, 1.0);
              _volume = nextVol;
              ctrl.setVolume(nextVol);
              setState(() => _activeVolumeHud = nextVol);
            },
            onVerticalDragEnd: (_) {
              setState(() => _activeVolumeHud = null);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Actual Video Surface with Fit / Fill Zoom Mode
                if (_isInitializing)
                  const Center(
                    child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                  )
                else if (_error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed: _showQualityPicker,
                            child: const Text('Ganti Server / Kualitas'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (ctrl != null && ctrl.value.isInitialized)
                  ClipRect(
                    child: FittedBox(
                      fit: _fitMode == _VideoFitMode.fill ? BoxFit.cover : BoxFit.contain,
                      child: SizedBox(
                        width: ctrl.value.size.width,
                        height: ctrl.value.size.height,
                        child: VideoPlayer(ctrl),
                      ),
                    ),
                  ),

                // Double-Tap Seek Feedback Badge
                if (_seekFeedbackText != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.68),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Text(
                        _seekFeedbackText!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),

                // Vertical Swipe Volume HUD Pill
                if (_activeVolumeHud != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.volume_up_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            '${(_activeVolumeHud! * 100).round()}%',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ),

                // Locked Screen Minimal Unlock Button
                if (_showHud && _isLocked)
                  Positioned(
                    left: 16,
                    bottom: 16,
                    child: LiquidGlassPill(
                      isActive: true,
                      onTap: () {
                        setState(() => _isLocked = false);
                        _scheduleHideHud();
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_open_rounded, color: Colors.white, size: 15),
                          SizedBox(width: 6),
                          Text('Buka Kunci', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),

                // Main Video Controls HUD
                if (_showHud && !_isLocked)
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.72),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.80),
                        ],
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Top Video Overlay Bar
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  _isFullscreen ? Icons.keyboard_arrow_down_rounded : Icons.arrow_back_ios_new_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                onPressed: () {
                                  if (_isFullscreen) {
                                    _toggleFullscreen();
                                  } else {
                                    Navigator.of(context).pop();
                                  }
                                },
                              ),
                              Expanded(
                                child: Text(
                                  'Ep ${_currentEpisode.episode} · ${widget.series.title}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 19),
                                tooltip: 'Kunci Layar',
                                onPressed: () => setState(() => _isLocked = true),
                              ),
                              IconButton(
                                icon: Icon(
                                  _fitMode == _VideoFitMode.fill
                                      ? Icons.fit_screen_rounded
                                      : Icons.aspect_ratio_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                tooltip: 'Zoom Fit / Fill',
                                onPressed: () {
                                  setState(() {
                                    _fitMode = _fitMode == _VideoFitMode.fit
                                        ? _VideoFitMode.fill
                                        : _VideoFitMode.fit;
                                  });
                                  _flashSeekFeedback(_fitMode == _VideoFitMode.fill ? 'Zoom Fill' : 'Normal Fit');
                                },
                              ),
                              LiquidGlassPill(
                                isActive: true,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                onTap: _showQualityPicker,
                                child: Text(
                                  _selectedQuality?.resolution ?? 'HD',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Center Play / Pause / ±10s
                        if (ctrl != null && ctrl.value.isInitialized)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 28),
                                onPressed: () => _seekRelative(-10),
                              ),
                              const SizedBox(width: 24),
                              GestureDetector(
                                onTap: () {
                                  if (playing) {
                                    ctrl.pause();
                                  } else {
                                    ctrl.play();
                                    _scheduleHideHud();
                                  }
                                },
                                child: Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black.withValues(alpha: 0.48),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
                                  ),
                                  child: Icon(
                                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 32,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 24),
                              IconButton(
                                icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 28),
                                onPressed: () => _seekRelative(10),
                              ),
                            ],
                          ),

                        // Bottom Progress + Skip OP +85s + Speed + Fullscreen
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (dur.inMilliseconds > 0)
                                Row(
                                  children: [
                                    Text(
                                      _formatDuration(pos),
                                      style: const TextStyle(color: Colors.white, fontSize: 11),
                                    ),
                                    Expanded(
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          trackHeight: 2.8,
                                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                        ),
                                        child: Slider(
                                          value: pos.inMilliseconds.clamp(0, dur.inMilliseconds).toDouble(),
                                          max: dur.inMilliseconds.toDouble(),
                                          activeColor: LiquidGlassColors.cyanPrism,
                                          inactiveColor: Colors.white24,
                                          onChanged: (v) {
                                            ctrl?.seekTo(Duration(milliseconds: v.round()));
                                            _scheduleHideHud();
                                          },
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _formatDuration(dur),
                                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () => _seekRelative(85),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.16),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Text(
                                          'Skip OP +85s',
                                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        _isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      onPressed: _toggleFullscreen,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Fullscreen Landscape Mode
    if (_isFullscreen) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _buildVideoStage(),
      );
    }

    // YouTube-Style Portrait Watch Screen (16:9 Player pinned on top + scrollable panel below!)
    return Scaffold(
      backgroundColor: LiquidGlassColors.obsidianBlack,
      body: SafeArea(
        child: Column(
          children: [
            // 1. Pinned 16:9 Video Player (Zero giant vertical black space!)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: _buildVideoStage(),
            ),

            // 2. Scrollable Watch Sheet Below Player (Title, Controls, Episodes, Synopsis)
            Expanded(
              child: LiquidGlassAmbientBackdrop(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                  children: [
                    // Title & Episode Metadata
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.series.title,
                                style: const TextStyle(
                                  color: LiquidGlassColors.pureWhite,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Episode ${_currentEpisode.episode} · ${widget.series.studio} · ★ ${widget.series.score}',
                                style: const TextStyle(
                                  color: LiquidGlassColors.softSilver,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ListenableBuilder(
                          listenable: widget.keyVault,
                          builder: (context, _) => KeyVaultStatusPill(
                            keys: widget.keyVault.keys,
                            bonusEpisodes: widget.keyVault.bonusEpisodes,
                            onTap: () => showKeyVaultBottomSheet(
                              context: context,
                              keyVault: widget.keyVault,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // YouTube-Style Horizontal Action Pills (Bookmark, Speed, Quality, Auto-Next, Skip OP)
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ListenableBuilder(
                            listenable: widget.animeRepo,
                            builder: (context, _) {
                              final saved = widget.animeRepo.isBookmarked(widget.series.id);
                              return LiquidGlassPill(
                                isActive: saved,
                                onTap: () => widget.animeRepo.toggleBookmark(widget.series),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                                      size: 15,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      saved ? 'Tersimpan' : 'Simpan',
                                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          LiquidGlassPill(
                            onTap: _showSpeedPicker,
                            child: Text(
                              'Speed ${_playbackSpeed}x',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LiquidGlassPill(
                            onTap: _showQualityPicker,
                            child: Text(
                              '${_selectedQuality?.resolution ?? "HD"} · ${_selectedSource?.serverLabel ?? "Server"}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LiquidGlassPill(
                            isActive: _autoNextEnabled,
                            onTap: () => setState(() => _autoNextEnabled = !_autoNextEnabled),
                            child: Text(
                              _autoNextEnabled ? 'Auto-Next: ON' : 'Auto-Next: OFF',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          LiquidGlassPill(
                            onTap: () => _seekRelative(85),
                            child: const Text(
                              'Skip OP +85s',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Episode Switcher Grid right below player (like YouTube Playlist / Bilibili!)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Episode (${widget.episodes.length})',
                          style: const TextStyle(
                            color: LiquidGlassColors.pureWhite,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextButton(
                          onPressed: _switchToNextEpisode,
                          child: const Text(
                            'Episode Berikutnya →',
                            style: TextStyle(
                              color: LiquidGlassColors.cyanPrism,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    ListenableBuilder(
                      listenable: widget.keyVault,
                      builder: (context, _) {
                        return Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: widget.episodes.map((ep) {
                            final isCurrent = ep.episode == _currentEpisode.episode;
                            final unlocked = widget.keyVault.isEpisodeUnlocked(widget.series.id, ep.episode);
                            final hasBonus = widget.keyVault.bonusEpisodes > 0;
                            return GestureDetector(
                              onTap: () => _selectEpisode(ep),
                              child: Container(
                                width: 64,
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? LiquidGlassColors.pureWhite
                                      : unlocked
                                          ? Colors.white.withValues(alpha: 0.12)
                                          : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isCurrent
                                        ? LiquidGlassColors.pureWhite
                                        : unlocked
                                            ? Colors.white.withValues(alpha: 0.25)
                                            : hasBonus
                                                ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.45)
                                                : Colors.white.withValues(alpha: 0.12),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      ep.episode,
                                      style: TextStyle(
                                        color: isCurrent
                                            ? LiquidGlassColors.obsidianBlack
                                            : LiquidGlassColors.pureWhite,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    if (!unlocked && !isCurrent)
                                      Text(
                                        hasBonus ? 'Bonus' : 'Key',
                                        style: TextStyle(
                                          color: hasBonus
                                              ? LiquidGlassColors.emeraldBonus
                                              : LiquidGlassColors.amberKey,
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                    const SizedBox(height: 18),

                    // Collapsible Synopsis Card
                    LiquidGlassCard(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(14),
                      onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SINOPSIS',
                            style: TextStyle(
                              color: LiquidGlassColors.smokySilver,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.series.synopsis,
                            maxLines: _synopsisExpanded ? 40 : 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: LiquidGlassColors.softSilver,
                              fontSize: 12.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSpeedPicker() {
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlassColors.deepSapphire,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Kecepatan Putar',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          ...speeds.map(
            (spd) => ListTile(
              title: Text(
                spd == 1.0 ? '1.0x (Normal)' : '${spd}x',
                style: TextStyle(
                  color: _playbackSpeed == spd ? LiquidGlassColors.cyanPrism : Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              trailing: _playbackSpeed == spd
                  ? const Icon(Icons.check_rounded, color: LiquidGlassColors.cyanPrism)
                  : null,
              onTap: () {
                setState(() => _playbackSpeed = spd);
                _controller?.setPlaybackSpeed(spd);
                Navigator.pop(ctx);
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showQualityPicker() {
    final currentPos = _controller?.value.position;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlassColors.deepSapphire,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Pilih Resolusi & Server Mirror',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            ..._currentEpisode.streams.expand((q) {
              return q.sources.map((src) {
                final selected = _selectedSource?.url == src.url;
                return ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  tileColor: selected ? LiquidGlassColors.cyanPrism.withValues(alpha: 0.16) : null,
                  leading: Icon(
                    selected ? Icons.check_circle_rounded : Icons.hd_rounded,
                    color: selected ? LiquidGlassColors.cyanPrism : LiquidGlassColors.softSilver,
                  ),
                  title: Text(
                    '${q.resolution} · ${src.serverLabel}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _selectedQuality = q;
                    _startVideoSource(src, resumeAt: currentPos);
                  },
                );
              });
            }),
          ],
        );
      },
    );
  }
}
