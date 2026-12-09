import 'dart:io';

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
import '../../detail/views/anime_detail_screen.dart';
import '../../explore/views/explore_screen.dart';
import '../../vault/views/key_vault_screen.dart';
import '../../watch_party/views/watch_party_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.authRepo,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    required this.globalChatService,
    required this.onOpenScheduleTab,
    required this.onOpenHistoryTab,
    required this.onOpenProfileTab,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final GlobalChatService globalChatService;
  final VoidCallback onOpenScheduleTab;
  final VoidCallback onOpenHistoryTab;
  final VoidCallback onOpenProfileTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AnimeHomeData? _homeData;
  bool _isLoading = true;
  bool _showAllNewUpdates = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadHome();
  }

  Future<void> _loadHome({bool forceRefresh = false}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await widget.animeRepo.getHome(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _homeData = data;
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

  void _openDetail(AnimeSeries series) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimeDetailScreen(
          initialSeries: series,
          animeRepo: widget.animeRepo,
          keyVault: widget.keyVault,
          authRepo: widget.authRepo,
          playbackManager: widget.playbackManager,
          downloadService: widget.downloadService,
          watchPartyService: widget.watchPartyService,
          globalChatService: widget.globalChatService,
        ),
      ),
    );
  }

  void _openSearchPage({String? initialGenre}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExploreScreen(
          animeRepo: widget.animeRepo,
          keyVault: widget.keyVault,
          authRepo: widget.authRepo,
          playbackManager: widget.playbackManager,
          downloadService: widget.downloadService,
          watchPartyService: widget.watchPartyService,
          globalChatService: widget.globalChatService,
          initialGenre: initialGenre,
        ),
      ),
    );
  }

  void _openWatchPartySheet() {
    showWatchPartyBottomSheet(
      context: context,
      watchPartyService: widget.watchPartyService,
      authRepo: widget.authRepo,
    );
  }

  Future<void> _resumeHistoryEntry(WatchHistoryEntry entry) async {
    final isOffline = widget.downloadService.isDownloaded(entry.series.id, entry.episodeNumber);
    if (isOffline) {
      final epNumInt = int.tryParse(entry.episodeNumber) ?? 1;
      final ep = AnimeEpisode(
        id: 0,
        seriesId: entry.series.id,
        episode: entry.episodeNumber,
        indexEps: epNumInt,
        url: '',
        thumbnail: entry.series.cover,
        views: 0,
      );
      await widget.playbackManager.openEpisode(
        series: entry.series,
        episodes: [ep],
        episode: ep,
      );
      return;
    }

    final unlocked = widget.keyVault.isEpisodeUnlocked(entry.series.id, entry.episodeNumber);
    if (unlocked) {
      try {
        final eps = await widget.animeRepo.getEpisodesWithStreams(entry.series.id);
        final target = eps.cast<AnimeEpisode?>().firstWhere(
              (e) => e != null && e.episode == entry.episodeNumber,
              orElse: () => null,
            );
        if (target != null && mounted) {
          await widget.playbackManager.openEpisode(
            series: entry.series,
            episodes: eps,
            episode: target,
          );
          return;
        }
      } catch (_) {}
    }

    if (mounted) _openDetail(entry.series);
  }

  @override
  Widget build(BuildContext context) {
    final genres = widget.animeRepo.getGenres();

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: LiquidGlassColors.cyanPrism,
        backgroundColor: LiquidGlassColors.slateSurface,
        onRefresh: () => _loadHome(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 122),
          children: [
            // =================================================================
            // 1. TOP USER PROFILE + LEVEL + EXP LIQUID GLASS CARD (Ref #1)
            // =================================================================
            ListenableBuilder(
              listenable: Listenable.merge([widget.authRepo, widget.animeRepo, widget.keyVault]),
              builder: (context, _) {
                final avatar = widget.authRepo.avatarPath;
                final stats = widget.authRepo.computeLevelStats(
                  watchedCount: widget.animeRepo.history.length,
                  unlockedCount: widget.keyVault.unlockedCount,
                );
                final expFraction = (stats.currentExp / stats.maxExp).clamp(0.05, 1.0);

                return LiquidGlassCard(
                  borderRadius: 24,
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                  onTap: widget.onOpenProfileTab,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          // Circular User Avatar (Supports Gallery Photo & GIF!)
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.55),
                                width: 1.4,
                              ),
                              gradient: const LinearGradient(
                                colors: [Color(0xFF2B4168), Color(0xFF141C2E)],
                              ),
                            ),
                            child: ClipOval(
                              child: avatar != null
                                  ? Image.file(
                                      File(avatar),
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                    )
                                  : Center(
                                      child: Text(
                                        widget.authRepo.effectiveInitials,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Name + Level Badge
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.authRepo.effectiveDisplayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.shield_rounded,
                                        size: 12,
                                        color: LiquidGlassColors.cyanPrism,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Lvl. ${stats.level}',
                                        style: const TextStyle(
                                          color: LiquidGlassColors.pearlWhite,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Key Balance Pill
                          KeyVaultStatusPill(
                            keys: widget.keyVault.keys,
                            bonusEpisodes: widget.keyVault.totalBonusEpisodes,
                            onTap: () => showKeyVaultBottomSheet(
                              context: context,
                              keyVault: widget.keyVault,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // EXP Progress Bar Row
                      Row(
                        children: [
                          const Text(
                            'EXP',
                            style: TextStyle(
                              color: LiquidGlassColors.softSilver,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: expFraction,
                                minHeight: 6,
                                backgroundColor: Colors.white.withValues(alpha: 0.12),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  LiquidGlassColors.cyanPrism,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${stats.currentExp} / ${stats.maxExp}',
                            style: const TextStyle(
                              color: LiquidGlassColors.pearlWhite,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),

            // =================================================================
            // 2. SEARCH BAR + NOBAR PILL ROW (Ref #1 — No Charisma, No Plans!)
            // =================================================================
            Row(
              children: [
                Expanded(
                  child: LiquidGlassCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    onTap: () => _openSearchPage(),
                    child: const Row(
                      children: [
                        Icon(Icons.search_rounded, color: LiquidGlassColors.softSilver, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Cari Anime Di Sini',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: LiquidGlassColors.softSilver,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ListenableBuilder(
                  listenable: widget.watchPartyService,
                  builder: (context, _) {
                    final inRoom = widget.watchPartyService.isInRoom;
                    return LiquidGlassCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                      tintColor: inRoom ? LiquidGlassColors.emeraldBonus : LiquidGlassColors.cyanPrism,
                      onTap: _openWatchPartySheet,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            color: inRoom
                                ? LiquidGlassColors.emeraldBonus
                                : LiquidGlassColors.cyanPrism,
                            size: 20,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            inRoom ? (widget.watchPartyService.roomCode ?? 'Room') : 'Nobar',
                            style: const TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            if (_isLoading && _homeData == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      SizedBox(height: 14),
                      Text(
                        'Memuat katalog anime Sub Indo...',
                        style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              )
            else if (_error != null && _homeData == null)
              LiquidGlassCard(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    const Icon(Icons.wifi_off_rounded, color: LiquidGlassColors.softSilver, size: 36),
                    const SizedBox(height: 10),
                    const Text(
                      'Gagal memuat katalog',
                      style: TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      onPressed: () => _loadHome(forceRefresh: true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: LiquidGlassColors.pureWhite,
                        foregroundColor: LiquidGlassColors.obsidianBlack,
                      ),
                      child: const Text('Muat Ulang', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              )
            else if (_homeData != null) ...[
              // =================================================================
              // 3. TERAKHIR DITONTON + LIHAT LAINNYA > (Ref #1 — 16:9 Thumbnails)
              // =================================================================
              ListenableBuilder(
                listenable: widget.animeRepo,
                builder: (context, _) {
                  final history = widget.animeRepo.history;
                  if (history.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionHeaderRow(
                        title: 'Terakhir Ditonton',
                        actionLabel: 'Lihat Lainnya',
                        onAction: widget.onOpenHistoryTab,
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 124,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: history.take(10).length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final entry = history[idx];
                            return GestureDetector(
                              onTap: () => _resumeHistoryEntry(entry),
                              child: SizedBox(
                                width: 150,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(16),
                                          border: Border.all(
                                            color: Colors.white.withValues(alpha: 0.30),
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(15),
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              CachedNetworkImage(
                                                imageUrl: entry.series.cover,
                                                fit: BoxFit.cover,
                                              ),
                                              const DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topCenter,
                                                    end: Alignment.bottomCenter,
                                                    colors: [
                                                      Colors.transparent,
                                                      Color(0xDD05070C),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                left: 8,
                                                bottom: 9,
                                                child: Text(
                                                  'Eps ${entry.episodeNumber}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                left: 0,
                                                right: 0,
                                                bottom: 0,
                                                child: LinearProgressIndicator(
                                                  value: entry.progressFraction > 0
                                                      ? entry.progressFraction
                                                      : 0.12,
                                                  minHeight: 3.5,
                                                  backgroundColor: Colors.white24,
                                                  valueColor: const AlwaysStoppedAnimation<Color>(
                                                    LiquidGlassColors.cyanPrism,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      entry.series.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pearlWhite,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 22),
                    ],
                  );
                },
              ),

              // =================================================================
              // 4. NEW UPDATE ANIME + LIHAT JADWAL > (3-Col Grid, Ref #2 & #3)
              // =================================================================
              _SectionHeaderRow(
                title: 'New Update Anime',
                actionLabel: 'Lihat Jadwal',
                onAction: widget.onOpenScheduleTab,
              ),
              const SizedBox(height: 12),
              _buildThreeColumnGrid(
                items: (_showAllNewUpdates
                        ? [..._homeData!.ongoing, ..._homeData!.trending]
                        : _homeData!.ongoing.take(9))
                    .toList(),
                showNewRibbon: true,
              ),
              const SizedBox(height: 14),
              Center(
                child: LiquidGlassPill(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
                  onTap: () => setState(() => _showAllNewUpdates = !_showAllNewUpdates),
                  child: Text(
                    _showAllNewUpdates ? 'Tampilkan Lebih Sedikit' : 'Show More',
                    style: const TextStyle(
                      color: LiquidGlassColors.pureWhite,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // =================================================================
              // 5. GENRES LIQUID GLASS PILL CLOUD (Ref #4)
              // =================================================================
              const Text(
                'Genres',
                style: TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 9,
                children: [
                  LiquidGlassPill(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    onTap: () => _openSearchPage(),
                    child: const Text(
                      'Movie',
                      style: TextStyle(
                        color: LiquidGlassColors.pearlWhite,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ...genres.map(
                    (g) => LiquidGlassPill(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      onTap: () => _openSearchPage(initialGenre: g.name),
                      child: Text(
                        g.name,
                        style: const TextStyle(
                          color: LiquidGlassColors.pearlWhite,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 26),

              // =================================================================
              // 6. HOT ANIME ASYMMETRIC BENTO PODIUM (#1 Left + #2/#3 Right, Ref #5)
              // =================================================================
              if (_homeData!.trending.length >= 3) ...[
                _SectionHeaderRow(
                  title: 'Hot Anime',
                  actionLabel: 'Lihat Peringkat',
                  onAction: () => _openSearchPage(),
                ),
                const SizedBox(height: 12),
                _HotAnimeBentoPodium(
                  first: _homeData!.trending[0],
                  second: _homeData!.trending[1],
                  third: _homeData!.trending[2],
                  onSelect: _openDetail,
                ),
                const SizedBox(height: 26),
              ],

              // =================================================================
              // 7. COMPLETED & PILIHAN ANIME (3-Col Grid, Ref #5)
              // =================================================================
              const Text(
                'Completed & Pilihan Anime',
                style: TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _buildThreeColumnGrid(
                items: [
                  ..._homeData!.recommendations,
                  ..._homeData!.movies,
                ].take(9).toList(),
                showNewRibbon: false,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildThreeColumnGrid({
    required List<AnimeSeries> items,
    required bool showNewRibbon,
  }) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.48,
        crossAxisSpacing: 10,
        mainAxisSpacing: 14,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final anime = items[index];
        return _RefPosterGridItem(
          anime: anime,
          showNewRibbon: showNewRibbon && index < 6,
          onTap: () => _openDetail(anime),
        );
      },
    );
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: LiquidGlassColors.pureWhite,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        LiquidGlassPill(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          onTap: onAction,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: const TextStyle(
                  color: LiquidGlassColors.pearlWhite,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 3),
              const Icon(Icons.chevron_right_rounded, size: 15, color: LiquidGlassColors.softSilver),
            ],
          ),
        ),
      ],
    );
  }
}

/// 3-Column Poster Item matching Reference #2 (`New` corner ribbon + `★ score` + `Eps X` + `👁 views` + Title).
class _RefPosterGridItem extends StatelessWidget {
  const _RefPosterGridItem({
    required this.anime,
    required this.showNewRibbon,
    required this.onTap,
  });

  final AnimeSeries anime;
  final bool showNewRibbon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final epLabel = anime.totalEpisode > 0 ? 'Eps ${anime.totalEpisode}' : anime.type;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.26)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.42),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: anime.cover,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: LiquidGlassColors.slateSurface),
                      errorWidget: (_, __, ___) => Container(color: LiquidGlassColors.slateSurface),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x22000000),
                            Colors.transparent,
                            Color(0xE005070D),
                          ],
                          stops: [0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                    if (showNewRibbon)
                      Positioned(
                        top: 0,
                        left: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF2589F5), Color(0xFF1A63C7)],
                            ),
                            borderRadius: BorderRadius.only(
                              bottomRight: Radius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'New',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    if (anime.score.isNotEmpty && anime.score != '-')
                      Positioned(
                        top: 5,
                        right: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white24, width: 0.6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, size: 11, color: LiquidGlassColors.amberKey),
                              const SizedBox(width: 2),
                              Text(
                                anime.score,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      left: 7,
                      bottom: 7,
                      child: Text(
                        epLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.remove_red_eye_outlined, size: 12, color: LiquidGlassColors.smokySilver),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${formatCompactCount(anime.views)} views',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: LiquidGlassColors.smokySilver,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            anime.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: LiquidGlassColors.pureWhite,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Asymmetric Hot Anime Bento Podium (#1 Tall Left + #2 & #3 Stacked Right) from Reference #5!
class _HotAnimeBentoPodium extends StatelessWidget {
  const _HotAnimeBentoPodium({
    required this.first,
    required this.second,
    required this.third,
    required this.onSelect,
  });

  final AnimeSeries first;
  final AnimeSeries second;
  final AnimeSeries third;
  final ValueChanged<AnimeSeries> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 416,
      child: Row(
        children: [
          Expanded(
            child: _PodiumGlassCard(
              rank: 1,
              anime: first,
              tall: true,
              onTap: () => onSelect(first),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: _PodiumGlassCard(
                    rank: 2,
                    anime: second,
                    tall: false,
                    onTap: () => onSelect(second),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _PodiumGlassCard(
                    rank: 3,
                    anime: third,
                    tall: false,
                    onTap: () => onSelect(third),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PodiumGlassCard extends StatelessWidget {
  const _PodiumGlassCard({
    required this.rank,
    required this.anime,
    required this.tall,
    required this.onTap,
  });

  final int rank;
  final AnimeSeries anime;
  final bool tall;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      enableBlur: false,
      borderRadius: 20,
      padding: EdgeInsets.zero,
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Soft darkened backdrop echo of the cover
            Opacity(
              opacity: 0.22,
              child: CachedNetworkImage(
                imageUrl: anime.cover,
                fit: BoxFit.cover,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 28, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CachedNetworkImage(
                            imageUrl: anime.cover,
                            fit: BoxFit.cover,
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0xCC06080E)],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.68),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.star_rounded, size: 11, color: LiquidGlassColors.amberKey),
                                  const SizedBox(width: 2),
                                  Text(
                                    anime.score,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 8,
                            bottom: 7,
                            child: Text(
                              anime.totalEpisode > 0 ? 'Eps ${anime.totalEpisode}' : anime.type,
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
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.remove_red_eye_outlined, size: 12, color: LiquidGlassColors.softSilver),
                      const SizedBox(width: 4),
                      Text(
                        '${formatCompactCount(anime.views)} views',
                        style: const TextStyle(
                          color: LiquidGlassColors.softSilver,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    anime.title,
                    maxLines: tall ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: LiquidGlassColors.pureWhite,
                      fontSize: tall ? 14 : 12.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            // Gold Rank Ribbon Badge (#1 / #2 / #3)
            Positioned(
              top: 0,
              left: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                  ),
                  borderRadius: BorderRadius.only(
                    bottomRight: Radius.circular(14),
                  ),
                ),
                child: Text(
                  '#$rank',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
