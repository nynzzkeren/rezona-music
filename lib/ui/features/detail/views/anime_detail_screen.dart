import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/active_playback_manager.dart';
import '../../../../data/services/offline_download_service.dart';
import '../../../../data/services/watch_party_service.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../vault/views/key_vault_screen.dart';
import '../../watch_party/views/watch_party_sheet.dart';

class AnimeDetailScreen extends StatefulWidget {
  const AnimeDetailScreen({
    super.key,
    required this.initialSeries,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    this.authRepo,
  });

  final AnimeSeries initialSeries;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final AuthRepository? authRepo;

  @override
  State<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends State<AnimeDetailScreen> {
  late AnimeSeries _series;
  List<AnimeEpisode> _episodes = const [];
  bool _isLoading = true;
  bool _synopsisExpanded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _series = widget.initialSeries;
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final idOrSlug = _series.id > 0 ? _series.id.toString() : _series.slug;
      final detail = await widget.animeRepo.getDetail(
        idOrSlug,
        seriesId: _series.id > 0 ? _series.id : null,
      );
      final eps = await widget.animeRepo.getEpisodesWithStreams(detail.id);
      if (!mounted) return;
      setState(() {
        _series = detail;
        _episodes = eps.isNotEmpty ? eps : detail.episodes;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _handleWatchEpisode(AnimeEpisode ep) async {
    final isOffline = widget.downloadService.isDownloaded(_series.id, ep.episode);
    if (!isOffline) {
      final outcome = await widget.keyVault.unlockEpisode(_series.id, ep.episode);
      if (!mounted) return;

      if (!outcome.canWatch) {
        await showKeyVaultBottomSheet(
          context: context,
          keyVault: widget.keyVault,
          reasonMessage:
              'Key kamu habis. Tonton 1 iklan dapat +5 Key, atau 2 iklan dapat +7 Key (+3 Bonus Episode khusus di anime ini).',
        );
        return;
      }

      if (outcome.status == UnlockEpisodeStatus.unlockedWithKeyPlusBonus) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: LiquidGlassColors.slateSurface,
            content: Text(
              '1 Key terpakai — +3 Bonus Episode aktif khusus untuk ${_series.title}!',
              style: const TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w800),
            ),
          ),
        );
      } else if (outcome.status == UnlockEpisodeStatus.unlockedWithBonus) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: LiquidGlassColors.slateSurface,
            content: Text(
              'Terbuka gratis pakai Bonus anime ini! Sisa bonus di ${_series.title}: ${outcome.remainingBonusForSeries} ep.',
              style: const TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w700),
            ),
          ),
        );
      }
    }

    await widget.animeRepo.recordWatchHistory(_series, ep.episode);
    if (!mounted) return;

    await widget.playbackManager.openEpisode(
      series: _series,
      episodes: _episodes,
      episode: ep,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassAmbientBackdrop(
        child: CustomScrollView(
          slivers: [
            // Full-bleed Hero SliverAppBar
            SliverAppBar(
              expandedHeight: 304,
              pinned: true,
              backgroundColor: LiquidGlassColors.obsidianBlack.withValues(alpha: 0.85),
              actions: [
                IconButton(
                  tooltip: 'Nonton Bareng',
                  icon: const Icon(Icons.groups_rounded, color: LiquidGlassColors.cyanPrism),
                  onPressed: () => showWatchPartyBottomSheet(
                    context: context,
                    watchPartyService: widget.watchPartyService,
                    authRepo: widget.authRepo,
                  ),
                ),
                ListenableBuilder(
                  listenable: widget.keyVault,
                  builder: (context, _) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Center(
                      child: KeyVaultStatusPill(
                        keys: widget.keyVault.keys,
                        bonusEpisodes: widget.keyVault.bonusForSeries(_series.id),
                        bonusLabelPrefix: 'Ep Ini',
                        onTap: () => showKeyVaultBottomSheet(
                          context: context,
                          keyVault: widget.keyVault,
                        ),
                      ),
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: widget.animeRepo,
                  builder: (context, _) {
                    final saved = widget.animeRepo.isBookmarked(_series.id);
                    return IconButton(
                      icon: Icon(
                        saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                        color: saved ? LiquidGlassColors.cyanPrism : LiquidGlassColors.pureWhite,
                      ),
                      onPressed: () => widget.animeRepo.toggleBookmark(_series),
                    );
                  },
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: _series.cover,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(color: LiquidGlassColors.slateSurface),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x5507090E),
                            Color(0x9907090E),
                            LiquidGlassColors.obsidianBlack,
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 18,
                      right: 18,
                      bottom: 16,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.36)),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: CachedNetworkImage(
                                imageUrl: _series.cover,
                                width: 96,
                                height: 136,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _series.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 19.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.15,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_series.studio} · ${_series.status}',
                                  style: const TextStyle(
                                    color: LiquidGlassColors.softSilver,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    const Icon(Icons.star_rounded, size: 16, color: LiquidGlassColors.amberKey),
                                    const SizedBox(width: 4),
                                    Text(
                                      _series.score,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      '${_series.type} · ${_episodes.isNotEmpty ? _episodes.length : _series.totalEpisode} Ep',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.cyanPrism,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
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
            ),

            // Genres + Synopsis + Episodes
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 120),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_series.genres.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _series.genres
                          .map(
                            (g) => LiquidGlassPill(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  color: LiquidGlassColors.pearlWhite,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Synopsis Frosted Glass Card
                  LiquidGlassCard(
                    padding: const EdgeInsets.all(15),
                    borderRadius: 20,
                    onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Sinopsis',
                          style: TextStyle(
                            color: LiquidGlassColors.cyanPrism,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _series.synopsis,
                          maxLines: _synopsisExpanded ? 50 : 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: LiquidGlassColors.pearlWhite,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _synopsisExpanded ? 'Tutup sinopsis' : 'Baca selengkapnya',
                          style: const TextStyle(
                            color: LiquidGlassColors.softSilver,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Episodes Header (Shows Per-Anime Bonus specifically for THIS anime!)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Daftar Episode (${_episodes.length})',
                        style: const TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      ListenableBuilder(
                        listenable: widget.keyVault,
                        builder: (context, _) {
                          final seriesBonus = widget.keyVault.bonusForSeries(_series.id);
                          return Text(
                            seriesBonus > 0
                                ? '$seriesBonus Bonus di anime ini'
                                : '1 Key = +3 Bonus di sini',
                            style: TextStyle(
                              color: seriesBonus > 0
                                  ? LiquidGlassColors.emeraldBonus
                                  : LiquidGlassColors.amberKey,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      ),
                    )
                  else if (_error != null && _episodes.isEmpty)
                    LiquidGlassCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Gagal memuat episode: $_error',
                        style: const TextStyle(color: LiquidGlassColors.softSilver),
                      ),
                    )
                  else
                    ListenableBuilder(
                      listenable: Listenable.merge([widget.keyVault, widget.downloadService]),
                      builder: (context, _) {
                        final hasBonusForThisAnime = widget.keyVault.bonusForSeries(_series.id) > 0;
                        return Column(
                          children: _episodes.map((ep) {
                            final unlocked = widget.keyVault.isEpisodeUnlocked(_series.id, ep.episode);
                            final downloaded = widget.downloadService.isDownloaded(_series.id, ep.episode);
                            final savedMs = widget.animeRepo.getSavedPositionMs(_series.id, ep.episode);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: LiquidGlassCard(
                                enableBlur: false,
                                borderRadius: 18,
                                padding: const EdgeInsets.all(10),
                                onTap: () => _handleWatchEpisode(ep),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: SizedBox(
                                        width: 96,
                                        height: 58,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            CachedNetworkImage(
                                              imageUrl: ep.thumbnail.isNotEmpty ? ep.thumbnail : _series.cover,
                                              fit: BoxFit.cover,
                                              errorWidget: (_, __, ___) =>
                                                  Container(color: LiquidGlassColors.slateSurface),
                                            ),
                                            Center(
                                              child: Container(
                                                padding: const EdgeInsets.all(6),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Colors.black.withValues(alpha: 0.6),
                                                ),
                                                child: Icon(
                                                  (unlocked || downloaded)
                                                      ? Icons.play_arrow_rounded
                                                      : Icons.lock_open_rounded,
                                                  color: LiquidGlassColors.pureWhite,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Episode ${ep.episode}',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pureWhite,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            savedMs > 5000
                                                ? 'Lanjutkan dari ${(savedMs ~/ 60000).toString().padLeft(2, "0")}:${((savedMs ~/ 1000) % 60).toString().padLeft(2, "0")}'
                                                : (ep.streams.isNotEmpty
                                                    ? ep.streams.map((s) => s.resolution).join(' · ')
                                                    : 'Sub Indo HD'),
                                            style: TextStyle(
                                              color: savedMs > 5000
                                                  ? LiquidGlassColors.cyanPrism
                                                  : LiquidGlassColors.softSilver,
                                              fontSize: 11.5,
                                              fontWeight: savedMs > 5000 ? FontWeight.w700 : FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: downloaded
                                            ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.20)
                                            : unlocked
                                                ? LiquidGlassColors.cyanPrism.withValues(alpha: 0.20)
                                                : hasBonusForThisAnime
                                                    ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.20)
                                                    : LiquidGlassColors.amberKey.withValues(alpha: 0.20),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: downloaded
                                              ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.6)
                                              : unlocked
                                                  ? LiquidGlassColors.cyanPrism.withValues(alpha: 0.6)
                                                  : hasBonusForThisAnime
                                                      ? LiquidGlassColors.emeraldBonus.withValues(alpha: 0.6)
                                                      : LiquidGlassColors.amberKey.withValues(alpha: 0.6),
                                        ),
                                      ),
                                      child: Text(
                                        downloaded
                                            ? 'OFFLINE'
                                            : unlocked
                                                ? 'TERBUKA'
                                                : hasBonusForThisAnime
                                                    ? 'BONUS'
                                                    : '1 KEY',
                                        style: TextStyle(
                                          color: downloaded
                                              ? LiquidGlassColors.emeraldBonus
                                              : unlocked
                                                  ? LiquidGlassColors.cyanPrism
                                                  : hasBonusForThisAnime
                                                      ? LiquidGlassColors.emeraldBonus
                                                      : LiquidGlassColors.amberKey,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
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
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
