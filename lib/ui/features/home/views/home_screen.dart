import 'dart:async';
import 'dart:ui';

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
import '../../detail/views/anime_detail_screen.dart';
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
    required this.onOpenVaultTab,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final AuthRepository authRepo;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final VoidCallback onOpenVaultTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<String> _dayShortLabels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const List<String> _dayFullLabels = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

  final PageController _heroPageCtrl = PageController();
  Timer? _heroAutoSlideTimer;
  int _heroIndex = 0;

  AnimeHomeData? _homeData;
  bool _isLoading = true;
  String? _error;
  late int _selectedDayIndex;

  @override
  void initState() {
    super.initState();
    _selectedDayIndex = (DateTime.now().weekday - 1).clamp(0, 6);
    _loadHome();
    _heroAutoSlideTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      final count = (_homeData?.trending.length ?? 0).clamp(0, 5);
      if (!mounted || count <= 1 || !_heroPageCtrl.hasClients) return;
      final next = (_heroIndex + 1) % count;
      _heroPageCtrl.animateToPage(
        next,
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroAutoSlideTimer?.cancel();
    _heroPageCtrl.dispose();
    super.dispose();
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

  List<AnimeSeries> _scheduleForDay(int dayIndex) {
    final data = _homeData;
    if (data == null) return const [];
    final pool = <AnimeSeries>[
      ...data.ongoing,
      ...data.trending.where((t) => !data.ongoing.any((o) => o.id == t.id)),
    ];
    if (pool.isEmpty) return const [];

    final filtered = <AnimeSeries>[];
    for (int i = 0; i < pool.length; i++) {
      if (i % 7 == dayIndex) {
        filtered.add(pool[i]);
      }
    }
    if (filtered.length < 3) {
      for (int i = 0; i < pool.length && filtered.length < 4; i++) {
        final candidate = pool[(i + dayIndex * 2) % pool.length];
        if (!filtered.any((f) => f.id == candidate.id)) {
          filtered.add(candidate);
        }
      }
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final heroItems = (_homeData?.trending ?? const []).take(5).toList();

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: LiquidGlassColors.cyanPrism,
        backgroundColor: LiquidGlassColors.slateSurface,
        onRefresh: () => _loadHome(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 116),
          children: [
            // 1. Frosted Editorial Masthead + Nobar Pill + Key Pass Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AetherAni',
                          style: TextStyle(
                            color: LiquidGlassColors.pureWhite,
                            fontSize: 27,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.7,
                          ),
                        ),
                        Text(
                          'Cinema Anime · Sub Indo',
                          style: TextStyle(
                            color: LiquidGlassColors.softSilver,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ListenableBuilder(
                    listenable: widget.watchPartyService,
                    builder: (context, _) {
                      final inRoom = widget.watchPartyService.isInRoom;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: LiquidGlassPill(
                          isActive: inRoom,
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                          onTap: _openWatchPartySheet,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.groups_rounded,
                                size: 16,
                                color: inRoom ? LiquidGlassColors.emeraldBonus : Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                inRoom ? (widget.watchPartyService.roomCode ?? 'Room') : 'Nobar',
                                style: TextStyle(
                                  color: inRoom ? LiquidGlassColors.emeraldBonus : Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  ListenableBuilder(
                    listenable: widget.keyVault,
                    builder: (context, _) => KeyVaultStatusPill(
                      keys: widget.keyVault.keys,
                      bonusEpisodes: widget.keyVault.totalBonusEpisodes,
                      onTap: widget.onOpenVaultTab,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            if (_isLoading && _homeData == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 90),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      SizedBox(height: 14),
                      Text(
                        'Menyiapkan katalog anime Sub Indo...',
                        style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              )
            else if (_error != null && _homeData == null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: LiquidGlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const Icon(Icons.wifi_off_rounded, color: LiquidGlassColors.softSilver, size: 36),
                      const SizedBox(height: 10),
                      const Text(
                        'Koneksi terputus',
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
                ),
              )
            else if (_homeData != null) ...[
              // 2. Cinema Spotlight Carousel with Frosted Liquid Glass Info Dock
              if (heroItems.isNotEmpty) ...[
                SizedBox(
                  height: 266,
                  child: PageView.builder(
                    controller: _heroPageCtrl,
                    itemCount: heroItems.length,
                    onPageChanged: (idx) => setState(() => _heroIndex = idx),
                    itemBuilder: (context, idx) {
                      final anime = heroItems[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: _FeaturedSpotlightGlassCard(
                          anime: anime,
                          rank: idx + 1,
                          onTap: () => _openDetail(anime),
                          onWatchPartyTap: _openWatchPartySheet,
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(heroItems.length, (idx) {
                    final active = idx == _heroIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 22 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: active
                            ? LiquidGlassColors.pureWhite
                            : Colors.white.withValues(alpha: 0.24),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 16),
              ],

              // 3. Two-Column Frosted Liquid Glass Bento Quick Strip (Nonton Bareng + Key Bonus)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  children: [
                    // Left Bento: Nonton Bareng Room
                    Expanded(
                      child: ListenableBuilder(
                        listenable: widget.watchPartyService,
                        builder: (context, _) {
                          final wp = widget.watchPartyService;
                          return LiquidGlassCard(
                            borderRadius: 22,
                            padding: const EdgeInsets.all(14),
                            tintColor: const Color(0xFF38BDF8),
                            onTap: _openWatchPartySheet,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(alpha: 0.18),
                                      ),
                                      child: Icon(
                                        Icons.groups_rounded,
                                        color: wp.isInRoom
                                            ? LiquidGlassColors.emeraldBonus
                                            : LiquidGlassColors.cyanPrism,
                                        size: 18,
                                      ),
                                    ),
                                    const Spacer(),
                                    const Icon(
                                      Icons.arrow_outward_rounded,
                                      size: 16,
                                      color: LiquidGlassColors.softSilver,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  wp.isInRoom ? 'Room ${wp.roomCode}' : 'Nonton Bareng',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  wp.isInRoom
                                      ? '${wp.memberCount} online · Chat & Sync'
                                      : 'Buat room / masuk kode',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: wp.isInRoom
                                        ? LiquidGlassColors.emeraldBonus
                                        : LiquidGlassColors.softSilver,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Right Bento: Key Vault & Per-Anime Bonus
                    Expanded(
                      child: LiquidGlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.all(14),
                        tintColor: const Color(0xFFE9C46A),
                        onTap: () => showKeyVaultBottomSheet(
                          context: context,
                          keyVault: widget.keyVault,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: LiquidGlassColors.amberKey.withValues(alpha: 0.22),
                                  ),
                                  child: const Icon(
                                    Icons.vpn_key_rounded,
                                    color: LiquidGlassColors.amberKey,
                                    size: 17,
                                  ),
                                ),
                                const Spacer(),
                                const Icon(
                                  Icons.add_rounded,
                                  size: 18,
                                  color: LiquidGlassColors.softSilver,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Isi Key Gratis',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: LiquidGlassColors.pureWhite,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              '1 Key = +3 Ep di anime itu',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: LiquidGlassColors.amberKey,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 4. Lanjutkan Menonton (Watch Progress Memory Strip)
              ListenableBuilder(
                listenable: widget.animeRepo,
                builder: (context, _) {
                  final history = widget.animeRepo.history;
                  if (history.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lanjutkan Menonton',
                              style: TextStyle(
                                color: LiquidGlassColors.pureWhite,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'Otomatis lanjut dari detik terakhirmu',
                              style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 104,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          itemCount: history.take(8).length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            final entry = history[idx];
                            return SizedBox(
                              width: 246,
                              child: LiquidGlassCard(
                                borderRadius: 20,
                                padding: const EdgeInsets.all(9),
                                onTap: () => _resumeHistoryEntry(entry),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: CachedNetworkImage(
                                        imageUrl: entry.series.cover,
                                        width: 58,
                                        height: 84,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            'Episode ${entry.episodeNumber}',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.cyanPrism,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            entry.series.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pureWhite,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 7),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(99),
                                            child: LinearProgressIndicator(
                                              value: entry.progressFraction > 0
                                                  ? entry.progressFraction
                                                  : 0.08,
                                              minHeight: 4.5,
                                              backgroundColor: Colors.white12,
                                              valueColor: const AlwaysStoppedAnimation<Color>(
                                                LiquidGlassColors.cyanPrism,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            entry.remainingLabel,
                                            style: const TextStyle(
                                              color: LiquidGlassColors.softSilver,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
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

              // 5. Jadwal Tayang Harian (Senin – Minggu)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Jadwal Tayang · ${_dayFullLabels[_selectedDayIndex]}',
                      style: const TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'Rilis episode terbaru tiap hari',
                      style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: _dayShortLabels.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final active = idx == _selectedDayIndex;
                    return LiquidGlassPill(
                      isActive: active,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      onTap: () => setState(() => _selectedDayIndex = idx),
                      child: Text(
                        _dayShortLabels[idx],
                        style: TextStyle(
                          color: active ? LiquidGlassColors.pureWhite : LiquidGlassColors.softSilver,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 224,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  itemCount: _scheduleForDay(_selectedDayIndex).length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, idx) {
                    final anime = _scheduleForDay(_selectedDayIndex)[idx];
                    return AnimePosterCard(
                      anime: anime,
                      onTap: () => _openDetail(anime),
                    );
                  },
                ),
              ),
              const SizedBox(height: 24),

              // 6. Trending Carousel
              _HorizontalAnimeSection(
                title: 'Trending Minggu Ini',
                subtitle: 'Anime paling ramai ditonton komunitas',
                items: _homeData!.trending,
                onSelect: _openDetail,
              ),
              const SizedBox(height: 22),

              // 7. Ongoing Carousel
              _HorizontalAnimeSection(
                title: 'Sedang Tayang',
                subtitle: 'Update episode terbaru Sub Indo',
                items: _homeData!.ongoing,
                onSelect: _openDetail,
              ),
              const SizedBox(height: 22),

              // 8. Movies Carousel
              _HorizontalAnimeSection(
                title: 'Anime Movie Pilihan',
                subtitle: 'Layar lebar kualitas HD',
                items: _homeData!.movies,
                onSelect: _openDetail,
              ),
              const SizedBox(height: 22),

              // 9. Recommendations Carousel
              _HorizontalAnimeSection(
                title: 'Rekomendasi Untukmu',
                subtitle: 'Pilihan terbaik berdasarkan rating tertinggi',
                items: _homeData!.recommendations,
                onSelect: _openDetail,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FeaturedSpotlightGlassCard extends StatelessWidget {
  const _FeaturedSpotlightGlassCard({
    required this.anime,
    required this.rank,
    required this.onTap,
    required this.onWatchPartyTap,
  });

  final AnimeSeries anime;
  final int rank;
  final VoidCallback onTap;
  final VoidCallback onWatchPartyTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.52),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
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
                      Color(0x2207090E),
                      Color(0x6607090E),
                      Color(0xE807090E),
                    ],
                  ),
                ),
              ),
              // Outer glass border around hero
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.34),
                        width: 1.15,
                      ),
                    ),
                  ),
                ),
              ),
              // Top Frosted Badge
              Positioned(
                top: 13,
                left: 13,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Populer #$rank',
                            style: const TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 7),
                          const Icon(Icons.star_rounded, size: 13, color: LiquidGlassColors.amberKey),
                          const SizedBox(width: 2),
                          Text(
                            anime.score,
                            style: const TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Bottom Floating Frosted Liquid Glass Info Dock inside Hero!
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Colors.white.withValues(alpha: 0.24),
                            Colors.white.withValues(alpha: 0.08),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.36)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  anime.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  anime.genres.isNotEmpty
                                      ? anime.genres.take(3).join(' · ')
                                      : '${anime.studio} · ${anime.type}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pearlWhite,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: onWatchPartyTap,
                            child: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.18),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.42)),
                              ),
                              child: const Icon(Icons.groups_rounded, color: Colors.white, size: 18),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: LiquidGlassColors.pureWhite,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.play_arrow_rounded, color: LiquidGlassColors.obsidianBlack, size: 18),
                                SizedBox(width: 3),
                                Text(
                                  'Tonton',
                                  style: TextStyle(
                                    color: LiquidGlassColors.obsidianBlack,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HorizontalAnimeSection extends StatelessWidget {
  const _HorizontalAnimeSection({
    required this.title,
    required this.subtitle,
    required this.items,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final List<AnimeSeries> items;
  final ValueChanged<AnimeSeries> onSelect;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  color: LiquidGlassColors.smokySilver,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 224,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final anime = items[index];
              return AnimePosterCard(
                anime: anime,
                onTap: () => onSelect(anime),
              );
            },
          ),
        ),
      ],
    );
  }
}
