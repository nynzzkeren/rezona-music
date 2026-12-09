import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/active_playback_manager.dart';
import '../../../../data/services/global_chat_service.dart';
import '../../../../data/services/offline_download_service.dart';
import '../../../../data/services/system_pip_island_service.dart';
import '../../../../data/services/watch_party_service.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../vault/views/key_vault_screen.dart';
import '../../watch_party/views/watch_party_sheet.dart';

/// Liquid Glass Watch Screen matching Reference #9 (`1000825765.jpg`)
/// WITHOUT Premium/WibuFish banners and WITHOUT Subtitle clutter!
class AnimePlayerOverlay extends StatefulWidget {
  const AnimePlayerOverlay({
    super.key,
    required this.playbackManager,
    required this.animeRepo,
    required this.keyVault,
    required this.downloadService,
    required this.watchPartyService,
    required this.pipIslandService,
    this.globalChatService,
    this.authRepo,
  });

  final ActivePlaybackManager playbackManager;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final SystemPipIslandService pipIslandService;
  final GlobalChatService? globalChatService;
  final AuthRepository? authRepo;

  @override
  State<AnimePlayerOverlay> createState() => _AnimePlayerOverlayState();
}

class _AnimePlayerOverlayState extends State<AnimePlayerOverlay> {
  bool _showHud = true;
  bool _isFullscreen = false;
  bool _isLocked = false;
  bool _synopsisExpanded = false;
  bool _liked = false;
  bool _disliked = false;
  bool _topCommentsTab = false;

  final TextEditingController _inlineChatCtrl = TextEditingController();
  final TextEditingController _commentCtrl = TextEditingController();

  String _loadedCommentEpKey = '';
  List<CommunityChatMessage> _comments = const [];
  bool _loadingComments = false;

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
    _inlineChatCtrl.dispose();
    _commentCtrl.dispose();
    _hudTimer?.cancel();
    _feedbackTimer?.cancel();
    _restorePortraitSystemUi();
    super.dispose();
  }

  void _ensureCommentsLoaded(int seriesId, String episodeNumber) {
    final key = '$seriesId:$episodeNumber';
    if (_loadedCommentEpKey == key || widget.globalChatService == null) return;
    _loadedCommentEpKey = key;
    _loadingComments = true;
    widget.globalChatService!.fetchEpisodeComments(seriesId, episodeNumber).then((list) {
      if (!mounted) return;
      setState(() {
        _comments = list;
        _loadingComments = false;
      });
    });
  }

  Future<void> _submitComment(int seriesId, String episodeNumber) async {
    final txt = _commentCtrl.text.trim();
    final svc = widget.globalChatService;
    if (txt.isEmpty || svc == null) return;
    _commentCtrl.clear();
    final level = widget.authRepo
            ?.computeLevelStats(
              watchedCount: widget.animeRepo.history.length,
              unlockedCount: widget.keyVault.unlockedCount,
            )
            .level ??
        1;
    final updated = await svc.postEpisodeComment(
      seriesId: seriesId,
      episodeNumber: episodeNumber,
      senderName: widget.authRepo?.effectiveDisplayName ?? 'Nakama',
      level: level,
      text: txt,
    );
    if (!mounted) return;
    setState(() => _comments = updated);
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
          SnackBar(
            backgroundColor: LiquidGlassColors.slateSurface,
            content: Text(
              '1 Key terpakai — +3 Bonus Episode aktif khusus di ${series.title}.',
              style: const TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w700),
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

                // Floating Watch Party Reactions
                Positioned(
                  right: 14,
                  bottom: 44,
                  child: ListenableBuilder(
                    listenable: widget.watchPartyService,
                    builder: (context, _) {
                      final reactions = widget.watchPartyService.activeReactions;
                      if (reactions.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: reactions.take(4).map((r) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                '${r.emoji} ${r.senderName}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),

                // Hold-for-2x Pill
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
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                  size: 26,
                                ),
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
                                icon: const Icon(Icons.speed_rounded, color: Colors.white, size: 20),
                                onPressed: _showSpeedPicker,
                              ),
                              IconButton(
                                icon: const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 19),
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
                                onPressed: () {
                                  pm.toggleFitMode();
                                  _flashFeedback(pm.fitMode == VideoFitMode.fill ? 'Zoom Fill' : 'Normal Fit');
                                },
                              ),
                            ],
                          ),
                        ),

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
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.65)),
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
      listenable: Listenable.merge([widget.playbackManager, widget.pipIslandService]),
      builder: (context, _) {
        final pm = widget.playbackManager;
        if (!pm.hasActiveVideo) {
          return const SizedBox.shrink();
        }

        if (widget.pipIslandService.isInSystemPip) {
          final ctrl = pm.controller;
          return Scaffold(
            backgroundColor: Colors.black,
            body: Center(
              child: (ctrl != null && ctrl.value.isInitialized)
                  ? AspectRatio(
                      aspectRatio: ctrl.value.aspectRatio,
                      child: VideoPlayer(ctrl),
                    )
                  : const CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
            ),
          );
        }

        if (!pm.isFullWatchOpen) {
          return const SizedBox.shrink();
        }

        final series = pm.series!;
        final currentEp = pm.currentEpisode!;
        _ensureCommentsLoaded(series.id, currentEp.episode);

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

        final baseLikes = ((series.id % 90) + 42) + (_liked ? 1 : 0);
        final myAvatar = widget.authRepo?.avatarPath;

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
                  // 1. Pinned 16:9 Video Stage
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _buildVideoStage(pm),
                  ),

                  // 2. Scrollable Watch Sheet Below Player (Ref #9 `1000825765.jpg` in Liquid Glass!)
                  Expanded(
                    child: LiquidGlassAmbientBackdrop(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
                        children: [
                          // Horizontal Frosted Action Pills (`👍 69 | 👎 0`, `480p Quality`, `Download`, `Nobar`, `Island Luar`, `Share`)
                          SizedBox(
                            height: 38,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                // Like | Dislike Segmented Pill
                                LiquidGlassPill(
                                  isActive: _liked,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  onTap: () => setState(() {
                                    _liked = !_liked;
                                    if (_liked) _disliked = false;
                                  }),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _liked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_off_alt_rounded,
                                        size: 16,
                                        color: _liked ? LiquidGlassColors.cyanPrism : Colors.white,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        '$baseLikes',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Container(
                                        width: 1,
                                        height: 14,
                                        margin: const EdgeInsets.symmetric(horizontal: 9),
                                        color: Colors.white24,
                                      ),
                                      GestureDetector(
                                        onTap: () => setState(() {
                                          _disliked = !_disliked;
                                          if (_disliked) _liked = false;
                                        }),
                                        child: Icon(
                                          _disliked
                                              ? Icons.thumb_down_alt_rounded
                                              : Icons.thumb_down_off_alt_rounded,
                                          size: 16,
                                          color: _disliked ? LiquidGlassColors.roseAlert : Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Quality Pill
                                LiquidGlassPill(
                                  onTap: _showQualityPicker,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.play_circle_fill_rounded, size: 15, color: Colors.white),
                                      const SizedBox(width: 5),
                                      Text(
                                        pm.isPlayingOffline
                                            ? 'Offline'
                                            : '${pm.selectedQuality?.resolution ?? "HD"} Quality',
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

                                // Download Pill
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
                                                : Icons.download_for_offline_outlined,
                                            size: 15,
                                            color: downloaded
                                                ? LiquidGlassColors.emeraldBonus
                                                : Colors.white,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            progress != null
                                                ? '${(progress * 100).round()}%'
                                                : (downloaded ? 'Tersimpan' : 'Download'),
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

                                // Nobar Pill
                                ListenableBuilder(
                                  listenable: widget.watchPartyService,
                                  builder: (context, _) {
                                    final wp = widget.watchPartyService;
                                    return LiquidGlassPill(
                                      isActive: wp.isInRoom,
                                      onTap: () => showWatchPartyBottomSheet(
                                        context: context,
                                        watchPartyService: wp,
                                        authRepo: widget.authRepo,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.groups_rounded,
                                            size: 16,
                                            color: wp.isInRoom
                                                ? LiquidGlassColors.emeraldBonus
                                                : LiquidGlassColors.cyanPrism,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            wp.isInRoom ? 'Room ${wp.roomCode}' : 'Nobar',
                                            style: TextStyle(
                                              color: wp.isInRoom
                                                  ? LiquidGlassColors.emeraldBonus
                                                  : Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(width: 8),

                                // Outside-APK Dynamic Island Pill
                                LiquidGlassPill(
                                  isActive: widget.pipIslandService.hasOverlayPermission,
                                  onTap: () async {
                                    if (widget.pipIslandService.hasOverlayPermission) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          backgroundColor: LiquidGlassColors.slateSurface,
                                          content: Text(
                                            'Dynamic Island Luar APK aktif! Tekan Home HP saat nonton untuk mencobanya.',
                                            style: TextStyle(
                                              color: LiquidGlassColors.emeraldBonus,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      );
                                    } else {
                                      await widget.pipIslandService.requestOverlayPermission();
                                    }
                                  },
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.picture_in_picture_alt_rounded,
                                        size: 15,
                                        color: widget.pipIslandService.hasOverlayPermission
                                            ? LiquidGlassColors.emeraldBonus
                                            : LiquidGlassColors.amberKey,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        widget.pipIslandService.hasOverlayPermission
                                            ? 'Island Luar: ON'
                                            : 'Island Luar',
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

                                // Share / Copy Info Pill
                                LiquidGlassPill(
                                  onTap: () async {
                                    await Clipboard.setData(
                                      ClipboardData(
                                        text: 'Lagi nonton ${series.title} Episode ${currentEp.episode} di AetherAni!',
                                      ),
                                    );
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        backgroundColor: LiquidGlassColors.slateSurface,
                                        content: Text(
                                          'Info anime disalin ke clipboard!',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.reply_rounded, size: 15, color: Colors.white),
                                      SizedBox(width: 5),
                                      Text(
                                        'Share',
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
                          const SizedBox(height: 16),

                          // Series Avatar + Title + Episode & Views Row (Ref #9!)
                          Row(
                            children: [
                              ClipOval(
                                child: CachedNetworkImage(
                                  imageUrl: series.cover,
                                  width: 44,
                                  height: 44,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      series.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Text(
                                          'Episode ${currentEp.episode}',
                                          style: const TextStyle(
                                            color: LiquidGlassColors.softSilver,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        const Icon(
                                          Icons.remove_red_eye_outlined,
                                          size: 13,
                                          color: LiquidGlassColors.softSilver,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          formatCompactCount(currentEp.views > 0 ? currentEp.views : series.views),
                                          style: const TextStyle(
                                            color: LiquidGlassColors.softSilver,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              ListenableBuilder(
                                listenable: widget.animeRepo,
                                builder: (context, _) {
                                  final saved = widget.animeRepo.isBookmarked(series.id);
                                  return IconButton(
                                    icon: Icon(
                                      saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                                      color: saved ? LiquidGlassColors.cyanPrism : Colors.white,
                                    ),
                                    onPressed: () => widget.animeRepo.toggleBookmark(series),
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Expandable Synopsis Text (`Selengkapnya ▼` / `Sembunyikan ▲`, Ref #9!)
                          GestureDetector(
                            onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  series.synopsis,
                                  maxLines: _synopsisExpanded ? 50 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pearlWhite,
                                    fontSize: 12.5,
                                    height: 1.48,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _synopsisExpanded ? 'Sembunyikan ▲' : 'Selengkapnya ▼',
                                  style: const TextStyle(
                                    color: Color(0xFF3898FF),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // Inline Live Watch Party Bar (when in Nobar room)
                          ListenableBuilder(
                            listenable: widget.watchPartyService,
                            builder: (context, _) {
                              final wp = widget.watchPartyService;
                              if (!wp.isInRoom) return const SizedBox.shrink();
                              final lastMsg = wp.messages.isNotEmpty ? wp.messages.last : null;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 18),
                                child: LiquidGlassCard(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(12),
                                  tintColor: const Color(0xFF38BDF8),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.sensors_rounded,
                                            color: LiquidGlassColors.emeraldBonus,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'NOBAR ROOM ${wp.roomCode} · ${wp.memberCount} ONLINE',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pureWhite,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const Spacer(),
                                          for (final emoji in ['🔥', '😭', '🤣', '🤯'])
                                            Padding(
                                              padding: const EdgeInsets.only(left: 6),
                                              child: GestureDetector(
                                                onTap: () => wp.sendReaction(emoji),
                                                child: Text(emoji, style: const TextStyle(fontSize: 16)),
                                              ),
                                            ),
                                        ],
                                      ),
                                      if (lastMsg != null) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          lastMsg.isSystem
                                              ? lastMsg.text
                                              : '${lastMsg.senderName}: ${lastMsg.text}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: LiquidGlassColors.pearlWhite,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: SizedBox(
                                              height: 36,
                                              child: TextField(
                                                controller: _inlineChatCtrl,
                                                style: const TextStyle(color: Colors.white, fontSize: 12.5),
                                                onSubmitted: (val) {
                                                  wp.sendChat(val);
                                                  _inlineChatCtrl.clear();
                                                },
                                                decoration: InputDecoration(
                                                  hintText: 'Ketik chat nobar...',
                                                  hintStyle: const TextStyle(
                                                    color: LiquidGlassColors.smokySilver,
                                                    fontSize: 12,
                                                  ),
                                                  filled: true,
                                                  fillColor: Colors.black.withValues(alpha: 0.28),
                                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                                                  border: OutlineInputBorder(
                                                    borderRadius: BorderRadius.circular(14),
                                                    borderSide: BorderSide.none,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          LiquidGlassPill(
                                            isActive: true,
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            onTap: () {
                                              wp.sendChat(_inlineChatCtrl.text);
                                              _inlineChatCtrl.clear();
                                            },
                                            child: const Text(
                                              'Kirim',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                          // =====================================================
                          // 3. HORIZONTAL SQUARE EPISODE LIST + KEY COUNT (Ref #9!)
                          // =====================================================
                          ListenableBuilder(
                            listenable: widget.keyVault,
                            builder: (context, _) {
                              final seriesBonus = widget.keyVault.bonusForSeries(series.id);
                              return Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Episode List',
                                    style: TextStyle(
                                      color: LiquidGlassColors.pureWhite,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => showKeyVaultBottomSheet(
                                      context: context,
                                      keyVault: widget.keyVault,
                                    ),
                                    child: Row(
                                      children: [
                                        if (seriesBonus > 0) ...[
                                          Text(
                                            '+$seriesBonus Bonus · ',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.emeraldBonus,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                        const Icon(
                                          Icons.vpn_key_rounded,
                                          size: 16,
                                          color: LiquidGlassColors.amberKey,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          '${widget.keyVault.keys}',
                                          style: const TextStyle(
                                            color: LiquidGlassColors.pureWhite,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 10),

                          SizedBox(
                            height: 58,
                            child: ListenableBuilder(
                              listenable: Listenable.merge([widget.keyVault, widget.downloadService]),
                              builder: (context, _) {
                                final hasBonus = widget.keyVault.bonusForSeries(series.id) > 0;
                                return ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: pm.episodes.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                                  itemBuilder: (context, index) {
                                    final ep = pm.episodes[index];
                                    final isCurrent = ep.episode == currentEp.episode;
                                    final unlocked = widget.keyVault.isEpisodeUnlocked(series.id, ep.episode);
                                    final downloaded = widget.downloadService.isDownloaded(series.id, ep.episode);

                                    return GestureDetector(
                                      onTap: () => _selectEpisode(ep),
                                      child: Container(
                                        width: 58,
                                        decoration: BoxDecoration(
                                          color: isCurrent
                                              ? LiquidGlassColors.pureWhite
                                              : Colors.white.withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isCurrent
                                                ? LiquidGlassColors.pureWhite
                                                : Colors.white.withValues(alpha: 0.22),
                                          ),
                                        ),
                                        child: Stack(
                                          children: [
                                            Center(
                                              child: Text(
                                                ep.episode,
                                                style: TextStyle(
                                                  color: isCurrent
                                                      ? LiquidGlassColors.obsidianBlack
                                                      : LiquidGlassColors.pureWhite,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            if (!isCurrent && !unlocked && !downloaded)
                                              Positioned(
                                                top: 5,
                                                right: 5,
                                                child: Icon(
                                                  Icons.lock_rounded,
                                                  size: 11,
                                                  color: hasBonus
                                                      ? LiquidGlassColors.emeraldBonus
                                                      : LiquidGlassColors.softSilver,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 24),

                          // =====================================================
                          // 4. LIVE EPISODE COMMENTS SECTION (Ref #9 `1000825765.jpg`)
                          // =====================================================
                          Text(
                            '${_comments.length} Comments',
                            style: const TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 10),

                          Row(
                            children: [
                              LiquidGlassPill(
                                isActive: _topCommentsTab,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                onTap: () => setState(() => _topCommentsTab = true),
                                child: const Text(
                                  'Top Comment',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              LiquidGlassPill(
                                isActive: !_topCommentsTab,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                onTap: () => setState(() => _topCommentsTab = false),
                                child: const Text(
                                  'Terbaru',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          // Comment Input Row with User's Custom Gallery Avatar!
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.14),
                                  border: Border.all(color: Colors.white30),
                                ),
                                child: ClipOval(
                                  child: myAvatar != null
                                      ? Image.file(
                                          File(myAvatar),
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        )
                                      : Center(
                                          child: Text(
                                            widget.authRepo?.effectiveInitials ?? 'N',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: _commentCtrl,
                                  onSubmitted: (_) => _submitComment(series.id, currentEp.episode),
                                  style: const TextStyle(color: Colors.white, fontSize: 13),
                                  decoration: InputDecoration(
                                    hintText: 'Tambahkan komentar...',
                                    hintStyle: const TextStyle(
                                      color: LiquidGlassColors.smokySilver,
                                      fontSize: 13,
                                    ),
                                    filled: true,
                                    fillColor: Colors.white.withValues(alpha: 0.08),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(20),
                                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(20),
                                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                icon: const Icon(Icons.send_rounded, color: Color(0xFF3898FF)),
                                onPressed: () => _submitComment(series.id, currentEp.episode),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          if (_loadingComments)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                              ),
                            )
                          else if (_comments.isEmpty)
                            const LiquidGlassCard(
                              enableBlur: false,
                              padding: EdgeInsets.all(18),
                              child: Text(
                                'Jadilah yang pertama berkomentar di episode ini!',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
                              ),
                            )
                          else
                            ...(_topCommentsTab
                                    ? (List<CommunityChatMessage>.from(_comments)
                                      ..sort((a, b) => b.level.compareTo(a.level)))
                                    : _comments)
                                .map(
                              (c) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: LiquidGlassCard(
                                  enableBlur: false,
                                  borderRadius: 18,
                                  padding: const EdgeInsets.all(13),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                        radius: 17,
                                        backgroundColor: Colors.white.withValues(alpha: 0.14),
                                        child: Text(
                                          c.senderName.isNotEmpty
                                              ? c.senderName[0].toUpperCase()
                                              : 'N',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    c.senderName,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: LiquidGlassColors.pureWhite,
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: LiquidGlassColors.amberKey
                                                        .withValues(alpha: 0.2),
                                                    borderRadius: BorderRadius.circular(99),
                                                  ),
                                                  child: Text(
                                                    'Lvl. ${c.level}',
                                                    style: const TextStyle(
                                                      color: LiquidGlassColors.amberKey,
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                                const Spacer(),
                                                Text(
                                                  c.relativeTimeLabel,
                                                  style: const TextStyle(
                                                    color: LiquidGlassColors.smokySilver,
                                                    fontSize: 10.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              c.text,
                                              style: const TextStyle(
                                                color: LiquidGlassColors.pearlWhite,
                                                fontSize: 13,
                                                height: 1.4,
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
