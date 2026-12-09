import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/active_playback_manager.dart';
import '../../../../data/services/global_chat_service.dart';
import '../../../../data/services/offline_download_service.dart';
import '../../../../data/services/watch_party_service.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../vault/views/key_vault_screen.dart';
import '../../watch_party/views/watch_party_sheet.dart';

/// Liquid Glass Anime Detail Screen matching References #10 & #11 (`1000825766.jpg` & `1000825767.jpg`)
/// WITHOUT any Premium/Plans or external game banners!
class AnimeDetailScreen extends StatefulWidget {
  const AnimeDetailScreen({
    super.key,
    required this.initialSeries,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    this.globalChatService,
    this.authRepo,
  });

  final AnimeSeries initialSeries;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final GlobalChatService? globalChatService;
  final AuthRepository? authRepo;

  @override
  State<AnimeDetailScreen> createState() => _AnimeDetailScreenState();
}

class _AnimeDetailScreenState extends State<AnimeDetailScreen> {
  late AnimeSeries _series;
  List<AnimeEpisode> _episodes = const [];
  bool _isLoading = true;
  bool _synopsisExpanded = false;
  bool _isGridMode = false;
  bool _descendingSort = true; // Ref #11 defaults `Sort: 99 ▼ 1` (newest episode on top)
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

  AnimeEpisode? _findResumeTargetEpisode() {
    if (_episodes.isEmpty) return null;
    final histMatch = widget.animeRepo.history.cast<WatchHistoryEntry?>().firstWhere(
          (h) => h != null && h.series.id == _series.id,
          orElse: () => null,
        );
    if (histMatch != null) {
      final epMatch = _episodes.cast<AnimeEpisode?>().firstWhere(
            (e) => e != null && e.episode == histMatch.episodeNumber,
            orElse: () => null,
          );
      if (epMatch != null) return epMatch;
    }
    return _episodes.first;
  }

  String _formatMinSec(int ms) {
    final sec = (ms ~/ 1000).clamp(0, 99999);
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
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
    final orderedEpisodes = _descendingSort ? _episodes.reversed.toList() : _episodes;
    final primaryTargetEp = _findResumeTargetEpisode();
    final savedPrimaryMs = primaryTargetEp != null
        ? widget.animeRepo.getSavedPositionMs(_series.id, primaryTargetEp.episode)
        : 0;

    return Scaffold(
      body: LiquidGlassAmbientBackdrop(
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                // =============================================================
                // 1. TALL CINEMATIC ARTWORK BACKDROP (Ref #10 `1000825766.jpg`)
                // =============================================================
                SliverAppBar(
                  expandedHeight: 350,
                  pinned: true,
                  backgroundColor: LiquidGlassColors.obsidianBlack.withValues(alpha: 0.88),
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
                    const SizedBox(width: 6),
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
                                Color(0x3305070C),
                                Color(0x8805070C),
                                LiquidGlassColors.obsidianBlack,
                              ],
                              stops: [0.0, 0.58, 1.0],
                            ),
                          ),
                        ),
                        // Floating Frosted Schedule Status Banner at bottom-left of Hero (Ref #10!)
                        Positioned(
                          left: 18,
                          right: 64,
                          bottom: 14,
                          child: LiquidGlassCard(
                            borderRadius: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            tintColor: LiquidGlassColors.amberKey,
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: LiquidGlassColors.amberKey.withValues(alpha: 0.20),
                                  ),
                                  child: const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                    color: LiquidGlassColors.amberKey,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Status: ${_series.status} · ${_series.type}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: LiquidGlassColors.pureWhite,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'Studio ${_series.studio}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: LiquidGlassColors.amberKey,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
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

                // =============================================================
                // 2. TITLE, METADATA PILLS, GENRES & DUAL CTAS (Ref #10 & #11)
                // =============================================================
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 6, 18, 120),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      Text(
                        _series.title,
                        style: const TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Metadata Frosted Chips Row (`★ 6.55`, Studio, Release Date, Type, Views)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            const Icon(Icons.star_rounded, size: 17, color: LiquidGlassColors.amberKey),
                            const SizedBox(width: 4),
                            Text(
                              _series.score,
                              style: const TextStyle(
                                color: LiquidGlassColors.pureWhite,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 10),
                            _MetaFrostedChip(label: _series.studio),
                            if (_series.releaseDate.isNotEmpty && _series.releaseDate != '-') ...[
                              const SizedBox(width: 8),
                              _MetaFrostedChip(label: _series.releaseDate),
                            ],
                            const SizedBox(width: 8),
                            _MetaFrostedChip(label: _series.type),
                            const SizedBox(width: 8),
                            _MetaFrostedChip(label: '${formatCompactCount(_series.views)} views'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Genre Outline Pills
                      if (_series.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _series.genres
                              .map(
                                (g) => LiquidGlassPill(
                                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                                  child: Text(
                                    g,
                                    style: const TextStyle(
                                      color: LiquidGlassColors.pearlWhite,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Dual Big Side-by-Side Liquid Glass CTA Buttons (`▶ Lanjut Eps X` | `🔔 Subscribe`)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 6,
                            child: Column(
                              children: [
                                GestureDetector(
                                  onTap: primaryTargetEp == null
                                      ? null
                                      : () => _handleWatchEpisode(primaryTargetEp),
                                  child: Container(
                                    height: 50,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [Color(0xFF3898FF), Color(0xFF2563EB)],
                                      ),
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF3898FF).withValues(alpha: 0.35),
                                          blurRadius: 16,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 22),
                                        const SizedBox(width: 8),
                                        Text(
                                          primaryTargetEp == null
                                              ? 'Memuat...'
                                              : (savedPrimaryMs > 5000
                                                  ? 'Lanjut Eps ${primaryTargetEp.episode}'
                                                  : 'Tonton Eps ${primaryTargetEp.episode}'),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (savedPrimaryMs > 5000) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '· ${_formatMinSec(savedPrimaryMs)} tersimpan ·',
                                    style: const TextStyle(
                                      color: LiquidGlassColors.smokySilver,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: ListenableBuilder(
                              listenable: widget.animeRepo,
                              builder: (context, _) {
                                final saved = widget.animeRepo.isBookmarked(_series.id);
                                return Column(
                                  children: [
                                    SizedBox(
                                      height: 50,
                                      child: LiquidGlassCard(
                                        borderRadius: 99,
                                        padding: const EdgeInsets.symmetric(horizontal: 14),
                                        tintColor: saved ? LiquidGlassColors.cyanPrism : null,
                                        onTap: () => widget.animeRepo.toggleBookmark(_series),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              saved
                                                  ? Icons.notifications_active_rounded
                                                  : Icons.notifications_none_rounded,
                                              color: saved
                                                  ? LiquidGlassColors.cyanPrism
                                                  : Colors.white,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              saved ? 'Subscribed' : 'Subscribe',
                                              style: TextStyle(
                                                color: saved
                                                    ? LiquidGlassColors.cyanPrism
                                                    : Colors.white,
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '· ${formatCompactCount(_series.watchers > 0 ? _series.watchers : _series.views ~/ 4)} subscribers ·',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.smokySilver,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Clean Synopsis Section (`Selengkapnya ▼` / `Sembunyikan ▲`)
                      const Text(
                        'Synopsis',
                        style: TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _series.synopsis,
                              maxLines: _synopsisExpanded ? 60 : 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LiquidGlassColors.softSilver,
                                fontSize: 13.5,
                                height: 1.55,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _synopsisExpanded ? 'Sembunyikan' : 'Selengkapnya',
                                  style: const TextStyle(
                                    color: Color(0xFF3898FF),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Icon(
                                  _synopsisExpanded
                                      ? Icons.arrow_drop_up_rounded
                                      : Icons.arrow_drop_down_rounded,
                                  color: const Color(0xFF3898FF),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // =========================================================
                      // 3. EPISODES HEADER + GRID/LIST + SORT 99▼1 (Ref #11!)
                      // =========================================================
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Episodes (${_episodes.length})',
                              style: const TextStyle(
                                color: LiquidGlassColors.pureWhite,
                                fontSize: 18.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          LiquidGlassPill(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            onTap: () => setState(() => _isGridMode = !_isGridMode),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _isGridMode ? Icons.view_list_rounded : Icons.grid_view_rounded,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _isGridMode ? 'List' : 'Grid',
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
                          LiquidGlassPill(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            onTap: () => setState(() => _descendingSort = !_descendingSort),
                            child: Text(
                              _descendingSort ? 'Sort: 99 ▼ 1' : 'Sort: 1 ▲ 99',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Per-Anime Bonus Indicator
                      ListenableBuilder(
                        listenable: widget.keyVault,
                        builder: (context, _) {
                          final bonus = widget.keyVault.bonusForSeries(_series.id);
                          if (bonus <= 0) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              '✨ Kamu punya $bonus Bonus Episode Gratis aktif khusus di ${_series.title}!',
                              style: const TextStyle(
                                color: LiquidGlassColors.emeraldBonus,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 6),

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
                            final hasBonus = widget.keyVault.bonusForSeries(_series.id) > 0;

                            if (_isGridMode) {
                              return Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: orderedEpisodes.map((ep) {
                                  final unlocked = widget.keyVault.isEpisodeUnlocked(_series.id, ep.episode);
                                  final downloaded = widget.downloadService.isDownloaded(_series.id, ep.episode);
                                  return GestureDetector(
                                    onTap: () => _handleWatchEpisode(ep),
                                    child: SizedBox(
                                      width: 64,
                                      height: 58,
                                      child: LiquidGlassCard(
                                        enableBlur: false,
                                        borderRadius: 14,
                                        padding: const EdgeInsets.all(6),
                                        child: Stack(
                                          children: [
                                            Center(
                                              child: Text(
                                                ep.episode,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            if (!unlocked && !downloaded)
                                              Positioned(
                                                top: 0,
                                                right: 0,
                                                child: Icon(
                                                  Icons.lock_rounded,
                                                  size: 12,
                                                  color: hasBonus
                                                      ? LiquidGlassColors.emeraldBonus
                                                      : LiquidGlassColors.smokySilver,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              );
                            }

                            // Reference #11 List Style (`[Episode Card Pill]` + `Buka 🔑` on right!)
                            return Column(
                              children: orderedEpisodes.map((ep) {
                                final unlocked = widget.keyVault.isEpisodeUnlocked(_series.id, ep.episode);
                                final downloaded = widget.downloadService.isDownloaded(_series.id, ep.episode);
                                final savedMs = widget.animeRepo.getSavedPositionMs(_series.id, ep.episode);

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: GestureDetector(
                                    onTap: () => _handleWatchEpisode(ep),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: LiquidGlassCard(
                                            enableBlur: false,
                                            borderRadius: 20,
                                            padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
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
                                                          const SizedBox(height: 4),
                                                          Row(
                                                            children: [
                                                              const Icon(
                                                                Icons.remove_red_eye_outlined,
                                                                size: 13,
                                                                color: LiquidGlassColors.softSilver,
                                                              ),
                                                              const SizedBox(width: 4),
                                                              Text(
                                                                formatCompactCount(ep.views),
                                                                style: const TextStyle(
                                                                  color: LiquidGlassColors.softSilver,
                                                                  fontSize: 11.5,
                                                                  fontWeight: FontWeight.w600,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    if (!unlocked && !downloaded)
                                                      const Icon(
                                                        Icons.lock_rounded,
                                                        color: LiquidGlassColors.softSilver,
                                                        size: 18,
                                                      )
                                                    else
                                                      Icon(
                                                        downloaded
                                                            ? Icons.download_done_rounded
                                                            : Icons.play_circle_outline_rounded,
                                                        color: downloaded
                                                            ? LiquidGlassColors.emeraldBonus
                                                            : LiquidGlassColors.cyanPrism,
                                                        size: 20,
                                                      ),
                                                  ],
                                                ),
                                                if (savedMs > 5000) ...[
                                                  const SizedBox(height: 8),
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(99),
                                                    child: const LinearProgressIndicator(
                                                      value: 0.35,
                                                      minHeight: 3,
                                                      backgroundColor: Colors.white12,
                                                      valueColor: AlwaysStoppedAnimation<Color>(
                                                        LiquidGlassColors.cyanPrism,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        SizedBox(
                                          width: 68,
                                          child: savedMs > 5000
                                              ? Text(
                                                  _formatMinSec(savedMs),
                                                  textAlign: TextAlign.center,
                                                  style: const TextStyle(
                                                    color: LiquidGlassColors.pearlWhite,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                )
                                              : Row(
                                                  mainAxisAlignment: MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      downloaded
                                                          ? 'Offline'
                                                          : unlocked
                                                              ? 'Putar'
                                                              : (hasBonus ? 'Bonus' : 'Buka'),
                                                      style: TextStyle(
                                                        color: downloaded || (hasBonus && !unlocked)
                                                            ? LiquidGlassColors.emeraldBonus
                                                            : LiquidGlassColors.pureWhite,
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w800,
                                                      ),
                                                    ),
                                                    if (!unlocked && !downloaded) ...[
                                                      const SizedBox(width: 4),
                                                      Icon(
                                                        hasBonus
                                                            ? Icons.auto_awesome_rounded
                                                            : Icons.vpn_key_rounded,
                                                        size: 15,
                                                        color: hasBonus
                                                            ? LiquidGlassColors.emeraldBonus
                                                            : LiquidGlassColors.amberKey,
                                                      ),
                                                    ],
                                                  ],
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

            // Floating Frosted Key Balance Pill at Bottom-Right (Ref #11!)
            Positioned(
              right: 18,
              bottom: 24,
              child: ListenableBuilder(
                listenable: widget.keyVault,
                builder: (context, _) {
                  return KeyVaultStatusPill(
                    keys: widget.keyVault.keys,
                    bonusEpisodes: widget.keyVault.bonusForSeries(_series.id),
                    bonusLabelPrefix: 'Ep',
                    onTap: () => showKeyVaultBottomSheet(
                      context: context,
                      keyVault: widget.keyVault,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaFrostedChip extends StatelessWidget {
  const _MetaFrostedChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.20)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: LiquidGlassColors.pearlWhite,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
