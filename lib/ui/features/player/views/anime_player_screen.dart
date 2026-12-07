import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/active_playback_manager.dart';
import '../../../../data/services/offline_download_service.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../vault/views/key_vault_screen.dart';

/// YouTube-Style Anime Watch Overlay driven by [ActivePlaybackManager].
/// - Pressing Back or Minimize NEVER closes the video: it smoothly docks into
///   the Draggable Floating Video Window + Top Dynamic Island!
/// - Hold anywhere on the video for instant 2.0x Fast Forward (release to return to normal).
/// - Subtitle settings sheet, Offline MP4 Download button, Quality/Mirror switcher,
///   Double-Tap ±10s, Vertical Volume swipe, Fit/Fill zoom, Screen Lock, & Auto-Next.
/// - Zero Skip OP / Skip Intro clutter.
class AnimePlayerOverlay extends StatefulWidget {
  const AnimePlayerOverlay({
    super.key,
    required this.playbackManager,
    required this.animeRepo,
    required this.keyVault,
    required this.downloadService,
  });

  final ActivePlaybackManager playbackManager;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final OfflineDownloadService downloadService;

  @override
  State<AnimePlayerOverlay> createState() => _AnimePlayerOverlayState();
}

class _AnimePlayerOverlayState extends State<AnimePlayerOverlay> {
  bool _showHud = true;
  bool _isFullscreen = false;
  bool _isLocked = false;
  bool _synopsisExpanded = false;

  String? _seekFeedbackText;
  double? _activeVolumeHud;
  Timer? _hudTimer;
  Timer? _feedbackTimer;

  @override
  void initState() {
    super.initState();
    widget.playbackManager.onEpisodeEndedAutoNext = _handleAutoNextEpisode;
    _scheduleHideHud();
  }

  @override
  void dispose() {
    if (widget.playbackManager.onEpisodeEndedAutoNext == _handleAutoNextEpisode) {
      widget.playbackManager.onEpisodeEndedAutoNext = null;
    }
    _hudTimer?.cancel();
    _feedbackTimer?.cancel();
    _restorePortraitSystemUi();
    super.dispose();
  }

  void _restorePortraitSystemUi() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _scheduleHideHud() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && widget.playbackManager.isPlaying && !widget.playbackManager.isHolding2x) {
        setState(() => _showHud = false);
      }
    });
  }

  void _flashFeedback(String text) {
    _feedbackTimer?.cancel();
    setState(() => _seekFeedbackText = text);
    _feedbackTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() => _seekFeedbackText = null);
    });
  }

  void _seekRelative(int seconds) {
    widget.playbackManager.seekRelative(seconds);
    _flashFeedback(seconds > 0 ? '+${seconds}s' : '${seconds}s');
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
      _restorePortraitSystemUi();
    }
  }

  void _handleMinimizeToHome() {
    if (_isFullscreen) {
      _toggleFullscreen();
      return;
    }
    _restorePortraitSystemUi();
    widget.playbackManager.minimizeToFloatingWindow();
  }

  Future<void> _selectEpisode(AnimeEpisode ep) async {
    final pm = widget.playbackManager;
    final series = pm.series;
    final current = pm.currentEpisode;
    if (series == null || current == null || ep.episode == current.episode) return;

    // Offline downloaded episodes can always be played right away
    final isOffline = widget.downloadService.isDownloaded(series.id, ep.episode);
    if (!isOffline) {
      final outcome = await widget.keyVault.unlockEpisode(series.id, ep.episode);
      if (!mounted) return;

      if (!outcome.canWatch) {
        pm.controller?.pause();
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
    }

    await pm.openEpisode(
      series: series,
      episodes: pm.episodes,
      episode: ep,
    );
  }

  Future<void> _handleAutoNextEpisode() async {
    final pm = widget.playbackManager;
    final current = pm.currentEpisode;
    if (current == null) return;
    final idx = pm.episodes.indexWhere((e) => e.episode == current.episode);
    if (idx < 0 || idx + 1 >= pm.episodes.length) return;
    await _selectEpisode(pm.episodes[idx + 1]);
  }

  Future<void> _startOfflineDownload() async {
    final pm = widget.playbackManager;
    final series = pm.series;
    final ep = pm.currentEpisode;
    final source = pm.selectedSource;
    if (series == null || ep == null) return;

    if (widget.downloadService.isDownloaded(series.id, ep.episode)) {
      _flashFeedback('Sudah tersimpan offline');
      return;
    }

    if (source == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: LiquidGlassColors.slateSurface,
          content: Text(
            'Tunggu video selesai dimuat sebelum download offline.',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          'Mengunduh Episode ${ep.episode} (${source.resolution}) untuk nonton offline...',
          style: const TextStyle(color: LiquidGlassColors.cyanPrism, fontWeight: FontWeight.w700),
        ),
      ),
    );

    final ok = await widget.downloadService.downloadEpisode(
      series: series,
      episodeNumber: ep.episode,
      source: source,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          ok
              ? 'Episode ${ep.episode} tersimpan di Koleksi > Unduhan Offline.'
              : 'Gagal mengunduh Episode ${ep.episode}. Coba ganti server dulu.',
          style: TextStyle(
            color: ok ? LiquidGlassColors.emeraldBonus : LiquidGlassColors.roseAlert,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  Widget _buildVideoStage(ActivePlaybackManager pm) {
    final ctrl = pm.controller;
    final pos = ctrl?.value.position ?? Duration.zero;
    final dur = ctrl?.value.duration ?? Duration.zero;
    final playing = pm.isPlaying;
    final series = pm.series;
    final ep = pm.currentEpisode;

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
            onLongPressStart: (_) {
              if (_isLocked) return;
              pm.setHold2xSpeed(true);
            },
            onLongPressEnd: (_) {
              pm.setHold2xSpeed(false);
            },
            onVerticalDragUpdate: (details) {
              if (_isLocked || ctrl == null) return;
              final delta = -details.delta.dy / 160.0;
              final nextVol = (pm.volume + delta).clamp(0.0, 1.0);
              pm.setVolume(nextVol);
              setState(() => _activeVolumeHud = nextVol);
            },
            onVerticalDragEnd: (_) {
              setState(() => _activeVolumeHud = null);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Video Surface
                if (pm.isInitializing)
                  const Center(
                    child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                  )
                else if (pm.error != null)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            pm.error!,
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
                      fit: pm.fitMode == VideoFitMode.fill ? BoxFit.cover : BoxFit.contain,
                      child: SizedBox(
                        width: ctrl.value.size.width,
                        height: ctrl.value.size.height,
                        child: VideoPlayer(ctrl),
                      ),
                    ),
                  ),

                // 2. Hold-for-2x Speed Top-Center Indicator Pill
                if (pm.isHolding2x)
                  Positioned(
                    top: 14,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.78),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.8)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.fast_forward_rounded, color: LiquidGlassColors.cyanPrism, size: 16),
                            SizedBox(width: 6),
                            Text(
                              '2.0x Fast Forward',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // 3. Subtle Subtitle Status / Resume Pill (when HUD hidden or resumed)
                if (!pm.isHolding2x && pm.resumedNotice != null && _showHud)
                  Positioned(
                    top: 46,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          pm.resumedNotice!,
                          style: const TextStyle(
                            color: LiquidGlassColors.cyanPrism,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),

                // 4. Double-Tap Seek Feedback Badge
                if (_seekFeedbackText != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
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

                // 5. Vertical Swipe Volume HUD Pill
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

                // 6. Locked Screen Unlock Pill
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
                          Text(
                            'Buka Kunci',
                            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),

                // 7. Main Video Controls HUD (NO Skip OP / Skip Intro!)
                if (_showHud && !_isLocked && !pm.isHolding2x)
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
                        // Top Video Overlay Bar (Minimize to Floating Window, Title, Subtitle, Lock, Zoom, Quality)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  _isFullscreen
                                      ? Icons.keyboard_arrow_down_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
                                tooltip: _isFullscreen ? 'Keluar Fullscreen' : 'Kecilkan ke Layar Melayang',
                                onPressed: _handleMinimizeToHome,
                              ),
                              Expanded(
                                child: Text(
                                  'Ep ${ep?.episode ?? ""} · ${series?.title ?? ""}',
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
                                icon: Icon(
                                  Icons.subtitles_rounded,
                                  color: pm.subtitleOverlayEnabled
                                      ? LiquidGlassColors.cyanPrism
                                      : Colors.white70,
                                  size: 20,
                                ),
                                tooltip: 'Pengaturan Subtitle',
                                onPressed: _showSubtitleSheet,
                              ),
                              IconButton(
                                icon: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 19),
                                tooltip: 'Kunci Layar',
                                onPressed: () => setState(() => _isLocked = true),
                              ),
                              IconButton(
                                icon: Icon(
                                  pm.fitMode == VideoFitMode.fill
                                      ? Icons.fit_screen_rounded
                                      : Icons.aspect_ratio_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                tooltip: 'Zoom Fit / Fill',
                                onPressed: () {
                                  pm.toggleFitMode();
                                  _flashFeedback(pm.fitMode == VideoFitMode.fill ? 'Zoom Fill' : 'Normal Fit');
                                },
                              ),
                              LiquidGlassPill(
                                isActive: true,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                onTap: _showQualityPicker,
                                child: Text(
                                  pm.isPlayingOffline
                                      ? 'OFFLINE'
                                      : (pm.selectedQuality?.resolution ?? 'HD'),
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
                                  pm.togglePlayPause();
                                  if (pm.isPlaying) _scheduleHideHud();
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

                        // Bottom Progress + Fullscreen (Clean, no Skip OP!)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 8, 6),
                          child: dur.inMilliseconds > 0
                              ? Row(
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
                                            pm.seekTo(Duration(milliseconds: v.round()));
                                            _scheduleHideHud();
                                          },
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _formatDuration(dur),
                                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        _isFullscreen
                                            ? Icons.fullscreen_exit_rounded
                                            : Icons.fullscreen_rounded,
                                        color: Colors.white,
                                        size: 22,
                                      ),
                                      onPressed: _toggleFullscreen,
                                    ),
                                  ],
                                )
                              : const SizedBox(height: 8),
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
    return ListenableBuilder(
      listenable: widget.playbackManager,
      builder: (context, _) {
        final pm = widget.playbackManager;
        if (!pm.hasActiveVideo || !pm.isFullWatchOpen) {
          return const SizedBox.shrink();
        }

        final series = pm.series!;
        final currentEp = pm.currentEpisode!;

        if (_isFullscreen) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _toggleFullscreen();
            },
            child: Scaffold(
              backgroundColor: Colors.black,
              body: _buildVideoStage(pm),
            ),
          );
        }

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _handleMinimizeToHome();
          },
          child: Scaffold(
            backgroundColor: LiquidGlassColors.obsidianBlack,
            body: SafeArea(
              child: Column(
                children: [
                  // 1. Pinned 16:9 YouTube-style Video Stage
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _buildVideoStage(pm),
                  ),

                  // 2. Scrollable Watch Sheet Below Player
                  Expanded(
                    child: LiquidGlassAmbientBackdrop(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                        children: [
                          // Title & Key Pill
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      series.title,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        height: 1.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Episode ${currentEp.episode} · ${series.studio} · ★ ${series.score} · Tahan layar untuk 2x',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.softSilver,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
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

                          // YouTube-Style Horizontal Action Pills:
                          // Bookmark | Download Offline | Subtitle | Speed | Quality | Auto-Next | Minimize PiP
                          SizedBox(
                            height: 38,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                // Bookmark
                                ListenableBuilder(
                                  listenable: widget.animeRepo,
                                  builder: (context, _) {
                                    final saved = widget.animeRepo.isBookmarked(series.id);
                                    return LiquidGlassPill(
                                      isActive: saved,
                                      onTap: () => widget.animeRepo.toggleBookmark(series),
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
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),

                                // Download Offline
                                ListenableBuilder(
                                  listenable: widget.downloadService,
                                  builder: (context, _) {
                                    final progress = widget.downloadService.progressFor(series.id, currentEp.episode);
                                    final downloaded = widget.downloadService.isDownloaded(series.id, currentEp.episode);
                                    return LiquidGlassPill(
                                      isActive: downloaded || progress != null,
                                      onTap: _startOfflineDownload,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            downloaded
                                                ? Icons.download_done_rounded
                                                : Icons.download_rounded,
                                            size: 15,
                                            color: downloaded
                                                ? LiquidGlassColors.emeraldBonus
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            progress != null
                                                ? '${(progress * 100).round()}%'
                                                : (downloaded ? 'Offline Siap' : 'Download'),
                                            style: TextStyle(
                                              color: downloaded
                                                  ? LiquidGlassColors.emeraldBonus
                                                  : Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),

                                // Subtitle
                                LiquidGlassPill(
                                  isActive: pm.subtitleOverlayEnabled,
                                  onTap: _showSubtitleSheet,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.subtitles_rounded, size: 15, color: Colors.white),
                                      const SizedBox(width: 5),
                                      Text(
                                        pm.subtitleOverlayEnabled ? 'Sub Indo' : 'Sub: OFF',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Speed
                                LiquidGlassPill(
                                  onTap: _showSpeedPicker,
                                  child: Text(
                                    'Speed ${pm.normalSpeed}x',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Quality & Mirror
                                LiquidGlassPill(
                                  onTap: _showQualityPicker,
                                  child: Text(
                                    pm.isPlayingOffline
                                        ? 'Putar Offline'
                                        : '${pm.selectedQuality?.resolution ?? "HD"} · ${pm.selectedSource?.serverLabel ?? "Server"}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Auto-Next
                                LiquidGlassPill(
                                  isActive: pm.autoNextEnabled,
                                  onTap: pm.toggleAutoNext,
                                  child: Text(
                                    pm.autoNextEnabled ? 'Auto-Next: ON' : 'Auto-Next: OFF',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Floating Mini-Player button
                                LiquidGlassPill(
                                  onTap: _handleMinimizeToHome,
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.picture_in_picture_alt_rounded, size: 15, color: Colors.white),
                                      SizedBox(width: 5),
                                      Text(
                                        'Melayang',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Episode Switcher Grid
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Episode (${pm.episodes.length})',
                                style: const TextStyle(
                                  color: LiquidGlassColors.pureWhite,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              TextButton(
                                onPressed: _handleAutoNextEpisode,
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
                            listenable: Listenable.merge([widget.keyVault, widget.downloadService]),
                            builder: (context, _) {
                              return Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: pm.episodes.map((ep) {
                                  final isCurrent = ep.episode == currentEp.episode;
                                  final unlocked = widget.keyVault.isEpisodeUnlocked(series.id, ep.episode);
                                  final downloaded = widget.downloadService.isDownloaded(series.id, ep.episode);
                                  final hasBonus = widget.keyVault.bonusEpisodes > 0;
                                  return GestureDetector(
                                    onTap: () => _selectEpisode(ep),
                                    child: Container(
                                      width: 68,
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: isCurrent
                                            ? LiquidGlassColors.pureWhite
                                            : LiquidGlassColors.glassElevated,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isCurrent
                                              ? LiquidGlassColors.pureWhite
                                              : downloaded
                                                  ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.65)
                                                  : unlocked
                                                      ? LiquidGlassColors.cyanPrism.withValues(alpha: 0.5)
                                                      : LiquidGlassColors.borderSubtle,
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Ep ${ep.episode}',
                                            style: TextStyle(
                                              color: isCurrent
                                                  ? LiquidGlassColors.obsidianBlack
                                                  : LiquidGlassColors.pureWhite,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            isCurrent
                                                ? 'PLAYING'
                                                : downloaded
                                                    ? 'OFFLINE'
                                                    : unlocked
                                                        ? 'OPEN'
                                                        : (hasBonus ? 'BONUS' : '1 KEY'),
                                            style: TextStyle(
                                              color: isCurrent
                                                  ? LiquidGlassColors.obsidianBlack.withValues(alpha: 0.7)
                                                  : downloaded
                                                      ? LiquidGlassColors.emeraldBonus
                                                      : unlocked
                                                          ? LiquidGlassColors.cyanPrism
                                                          : (hasBonus
                                                              ? LiquidGlassColors.emeraldBonus
                                                              : LiquidGlassColors.amberKey),
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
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
                                    color: LiquidGlassColors.softSilver,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  series.synopsis,
                                  maxLines: _synopsisExpanded ? 40 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.softSilver,
                                    fontSize: 12.5,
                                    height: 1.5,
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
          ),
        );
      },
    );
  }

  void _showSubtitleSheet() {
    final pm = widget.playbackManager;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlassColors.obsidianSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return ListenableBuilder(
          listenable: pm,
          builder: (context, _) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Pengaturan Subtitle',
                      style: TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Stream AnimeLovers sudah menyertakan Hardsub Bahasa Indonesia. Atur preferensi track & ukuran tampilan di sini.',
                      style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: LiquidGlassColors.cyanPrism,
                      title: const Text(
                        'Aktifkan Track Subtitle',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      subtitle: Text(
                        pm.subtitleLanguage,
                        style: const TextStyle(color: LiquidGlassColors.cyanPrism, fontSize: 12),
                      ),
                      value: pm.subtitleOverlayEnabled,
                      onChanged: (v) => pm.updateSubtitleSettings(enabled: v),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        'Indonesia (Sub Indo)',
                        'Indonesia (Karaoke OP/ED)',
                        'Nonaktif (Raw)',
                      ].map((lang) {
                        final selected = pm.subtitleLanguage == lang;
                        return LiquidGlassPill(
                          isActive: selected,
                          onTap: () => pm.updateSubtitleSettings(
                            language: lang,
                            enabled: !lang.startsWith('Nonaktif'),
                          ),
                          child: Text(
                            lang,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Text(
                          'Ukuran Teks',
                          style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        Expanded(
                          child: Slider(
                            value: pm.subtitleFontSize,
                            min: 12,
                            max: 20,
                            divisions: 4,
                            activeColor: LiquidGlassColors.cyanPrism,
                            label: '${pm.subtitleFontSize.round()}pt',
                            onChanged: (v) => pm.updateSubtitleSettings(fontSize: v),
                          ),
                        ),
                        Text(
                          '${pm.subtitleFontSize.round()}pt',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showSpeedPicker() {
    final pm = widget.playbackManager;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlassColors.obsidianSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Kecepatan Pemutaran',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tips: Tahan layar video kapan saja untuk langsung 2.0x.',
                style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0].map((spd) {
                  final active = pm.normalSpeed == spd;
                  return LiquidGlassPill(
                    isActive: active,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    onTap: () {
                      pm.setNormalSpeed(spd);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      '${spd}x',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQualityPicker() {
    final pm = widget.playbackManager;
    final currentEp = pm.currentEpisode;
    if (currentEp == null) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: LiquidGlassColors.obsidianSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Kualitas & Server Video',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            for (final quality in currentEp.streams) ...[
              Text(
                quality.resolution,
                style: const TextStyle(
                  color: LiquidGlassColors.cyanPrism,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              for (final src in quality.sources)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    pm.selectedSource?.url == src.url
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: pm.selectedSource?.url == src.url
                        ? LiquidGlassColors.cyanPrism
                        : LiquidGlassColors.smokySilver,
                  ),
                  title: Text(
                    '${quality.resolution} · ${src.serverLabel}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                  onTap: () {
                    final resumeAt = pm.controller?.value.position;
                    Navigator.of(context).pop();
                    pm.switchSource(src, quality: quality, resumeAt: resumeAt);
                  },
                ),
              const Divider(color: Colors.white12),
            ],
          ],
        ),
      ),
    );
  }
}
