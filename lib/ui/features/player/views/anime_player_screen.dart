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
  bool _isLandscape = false;
  double _playbackSpeed = 1.0;
  String? _error;
  Timer? _hudTimer;

  @override
  void initState() {
    super.initState();
    _currentEpisode = widget.initialEpisode;
    _initEpisodeStreams(_currentEpisode);
  }

  Future<void> _initEpisodeStreams(AnimeEpisode ep) async {
    setState(() {
      _isInitializing = true;
      _error = null;
    });

    AnimeEpisode resolved = ep;
    if (resolved.streams.isEmpty) {
      try {
        final refreshed = await widget.animeRepo.getEpisodesWithStreams(widget.series.id, forceRefresh: true);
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

    // Prefer 720p or 480p direct mp4 first for fastest start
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

  Future<void> _startVideoSource(AnimeStreamSource source) async {
    final old = _controller;
    _controller = null;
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _error = 'Gagal memutar server ${source.serverLabel}. Coba ganti server/resolusi di atas.';
      });
    }
  }

  void _onPlayerTick() {
    if (mounted) setState(() {});
  }

  void _scheduleHideHud() {
    _hudTimer?.cancel();
    _hudTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && (_controller?.value.isPlaying ?? false)) {
        setState(() => _showHud = false);
      }
    });
  }

  void _toggleOrientation() {
    setState(() => _isLandscape = !_isLandscape);
    if (_isLandscape) {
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

  Future<void> _playNextEpisode() async {
    final idx = widget.episodes.indexWhere((e) => e.episode == _currentEpisode.episode);
    if (idx < 0 || idx + 1 >= widget.episodes.length) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ini sudah episode terakhir!')),
      );
      return;
    }

    final nextEp = widget.episodes[idx + 1];
    final outcome = await widget.keyVault.unlockEpisode(widget.series.id, nextEp.episode);
    if (!mounted) return;

    if (!outcome.canWatch) {
      _controller?.pause();
      await showKeyVaultBottomSheet(
        context: context,
        keyVault: widget.keyVault,
        reasonMessage: 'Key kamu habis untuk Episode ${nextEp.episode}! Nonton iklan dulu buat dapat +5 atau +7 Key.',
      );
      return;
    }

    if (outcome.status == UnlockEpisodeStatus.unlockedWithKeyPlusBonus) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: LiquidGlassColors.slateSurface,
          content: Text(
            '🔑 1 Key terpakai! +3 Bonus Episode Gratis aktif 🎁',
            style: TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w800),
          ),
        ),
      );
    }

    await widget.animeRepo.recordWatchHistory(widget.series, nextEp.episode);
    await _initEpisodeStreams(nextEp);
  }

  @override
  void dispose() {
    _hudTimer?.cancel();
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

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final pos = ctrl?.value.position ?? Duration.zero;
    final dur = ctrl?.value.duration ?? Duration.zero;
    final playing = ctrl?.value.isPlaying ?? false;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () {
          setState(() => _showHud = !_showHud);
          if (_showHud) _scheduleHideHud();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Video Viewport
            Center(
              child: _isInitializing
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                        SizedBox(height: 12),
                        Text(
                          'Memuat stream video HD...',
                          style: TextStyle(color: LiquidGlassColors.softSilver),
                        ),
                      ],
                    )
                  : _error != null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline_rounded, color: LiquidGlassColors.amberKey, size: 42),
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: LiquidGlassColors.pureWhite),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton(
                                onPressed: () => _initEpisodeStreams(_currentEpisode),
                                child: const Text('Muat Ulang'),
                              ),
                            ],
                          ),
                        )
                      : ctrl != null && ctrl.value.isInitialized
                          ? AspectRatio(
                              aspectRatio: ctrl.value.aspectRatio,
                              child: VideoPlayer(ctrl),
                            )
                          : const SizedBox.shrink(),
            ),

            // Liquid Glass HUD Overlay
            if (_showHud)
              SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Top Bar: Back + Episode Title + Quality/Server Picker
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black.withValues(alpha: 0.78), Colors.transparent],
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.series.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Episode ${_currentEpisode.episode} · ${_selectedQuality?.resolution ?? "HD"} (${_selectedSource?.serverLabel ?? "Stream"})',
                                  style: const TextStyle(
                                    color: LiquidGlassColors.cyanPrism,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          LiquidGlassPill(
                            isActive: true,
                            onTap: _showQualityPicker,
                            child: Text(
                              _selectedQuality?.resolution ?? 'Kualitas',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            icon: Icon(
                              _isLandscape ? Icons.screen_lock_portrait_rounded : Icons.fullscreen_rounded,
                              color: Colors.white,
                            ),
                            onPressed: _toggleOrientation,
                          ),
                        ],
                      ),
                    ),

                    // Center Transport Controls
                    if (ctrl != null && ctrl.value.isInitialized)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 34,
                            color: Colors.white,
                            icon: const Icon(Icons.replay_10_rounded),
                            onPressed: () {
                              ctrl.seekTo(pos - const Duration(seconds: 10));
                              _scheduleHideHud();
                            },
                          ),
                          const SizedBox(width: 22),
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
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.22),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.65), width: 1.5),
                              ),
                              child: Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 38,
                              ),
                            ),
                          ),
                          const SizedBox(width: 22),
                          IconButton(
                            iconSize: 34,
                            color: Colors.white,
                            icon: const Icon(Icons.forward_10_rounded),
                            onPressed: () {
                              ctrl.seekTo(pos + const Duration(seconds: 10));
                              _scheduleHideHud();
                            },
                          ),
                        ],
                      ),

                    // Bottom Scrubber + Speed + Next Episode Button
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Colors.black.withValues(alpha: 0.85), Colors.transparent],
                        ),
                      ),
                      child: Column(
                        children: [
                          if (dur.inMilliseconds > 0)
                            Row(
                              children: [
                                Text(
                                  _formatDuration(pos),
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5),
                                ),
                                Expanded(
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
                                Text(
                                  _formatDuration(dur),
                                  style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                                ),
                              ],
                            ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              LiquidGlassPill(
                                onTap: () {
                                  final speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
                                  final next = speeds[(speeds.indexOf(_playbackSpeed) + 1) % speeds.length];
                                  setState(() => _playbackSpeed = next);
                                  ctrl?.setPlaybackSpeed(next);
                                },
                                child: Text(
                                  '${_playbackSpeed}x Speed',
                                  style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                                ),
                              ),
                              ListenableBuilder(
                                listenable: widget.keyVault,
                                builder: (context, _) {
                                  final bonus = widget.keyVault.bonusEpisodes;
                                  return LiquidGlassPill(
                                    isActive: true,
                                    onTap: _playNextEpisode,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          bonus > 0 ? 'Episode Berikutnya (🎁 Bonus)' : 'Episode Berikutnya',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(Icons.skip_next_rounded, color: Colors.white, size: 17),
                                      ],
                                    ),
                                  );
                                },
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
      ),
    );
  }

  void _showQualityPicker() {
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
                    _startVideoSource(src);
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
