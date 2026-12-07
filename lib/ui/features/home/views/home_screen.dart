import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/active_playback_manager.dart';
import '../../../../data/services/offline_download_service.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../detail/views/anime_detail_screen.dart';
import '../../vault/views/key_vault_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.onOpenVaultTab,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final VoidCallback onOpenVaultTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const List<String> _dayShortLabels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const List<String> _dayFullLabels = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

  AnimeHomeData? _homeData;
  bool _isLoading = true;
  String? _error;
  late int _selectedDayIndex;

  @override
  void initState() {
    super.initState();
    _selectedDayIndex = (DateTime.now().weekday - 1).clamp(0, 6);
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
          playbackManager: widget.playbackManager,
          downloadService: widget.downloadService,
        ),
      ),
    );
  }

  Future<void> _resumeHistoryEntry(WatchHistoryEntry entry) async {
    // Load episode list or play immediately if offline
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

    // Otherwise open detail screen or directly open player if already unlocked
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
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: LiquidGlassColors.cyanPrism,
        backgroundColor: LiquidGlassColors.slateSurface,
        onRefresh: () => _loadHome(forceRefresh: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 114),
          children: [
            // 1. Editorial Masthead + Live Key & Bonus Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AetherAni',
                        style: TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                        ),
                      ),
                      Text(
                        'Liquid Glass Anime · Sub Indo',
                        style: TextStyle(
                          color: LiquidGlassColors.softSilver,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  ListenableBuilder(
                    listenable: widget.keyVault,
                    builder: (context, _) => KeyVaultStatusPill(
                      keys: widget.keyVault.keys,
                      bonusEpisodes: widget.keyVault.bonusEpisodes,
                      onTap: widget.onOpenVaultTab,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 2. Quick Key & Bonus Promo Strip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: LiquidGlassCard(
                borderRadius: 20,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () => showKeyVaultBottomSheet(
                  context: context,
                  keyVault: widget.keyVault,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LiquidGlassColors.amberKey.withValues(alpha: 0.16),
                      ),
                      child: const Icon(
                        Icons.vpn_key_rounded,
                        color: LiquidGlassColors.amberKey,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '1 Iklan = 5 Key · 2 Iklan = 7 Key',
                            style: TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Pakai 1 Key langsung dapat Bonus 3 Episode Gratis!',
                            style: TextStyle(
                              color: LiquidGlassColors.emeraldBonus,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: LiquidGlassColors.softSilver),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            if (_isLoading && _homeData == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      SizedBox(height: 14),
                      Text(
                        'Menghubungkan sesi terenkripsi AnimeLovers...',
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
                        'Gagal memuat katalog anime',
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
                        child: const Text('Coba Lagi', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              )
            else if (_homeData != null) ...[
              // 3. Featured Spotlight Hero Card
              if (_homeData!.trending.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: _FeaturedSpotlightCard(
                    anime: _homeData!.trending.first,
                    onTap: () => _openDetail(_homeData!.trending.first),
                  ),
                ),
              const SizedBox(height: 20),

              // 4. Lanjutkan Menonton (Watch Progress Memory Strip!)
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
                        height: 102,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          itemCount: history.take(8).length,
                          separatorBuilder: (_, __) => const SizedBox(width: 10),
                          itemBuilder: (context, idx) {
                            final entry = history[idx];
                            return SizedBox(
                              width: 242,
                              child: LiquidGlassCard(
                                borderRadius: 18,
                                padding: const EdgeInsets.all(9),
                                onTap: () => _resumeHistoryEntry(entry),
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(11),
                                      child: CachedNetworkImage(
                                        imageUrl: entry.series.cover,
                                        width: 58,
                                        height: 82,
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
                                            'LANJUT · EP ${entry.episodeNumber}',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.cyanPrism,
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            entry.series.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pureWhite,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(99),
                                            child: LinearProgressIndicator(
                                              value: entry.progressFraction > 0
                                                  ? entry.progressFraction
                                                  : 0.08,
                                              minHeight: 4,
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
                                              color: LiquidGlassColors.smokySilver,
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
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
                height: 222,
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
                title: 'Trending Sekarang',
                subtitle: 'Anime paling banyak ditonton hari ini',
                items: _homeData!.trending,
                onSelect: _openDetail,
              ),
              const SizedBox(height: 22),

              // 7. Ongoing Carousel
              _HorizontalAnimeSection(
                title: 'Sedang Tayang (Ongoing)',
                subtitle: 'Update episode terbaru setiap hari',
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
                subtitle: 'Pilihan terbaik berdasarkan rating',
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

class _FeaturedSpotlightCard extends StatelessWidget {
  const _FeaturedSpotlightCard({required this.anime, required this.onTap});

  final AnimeSeries anime;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 215,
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
                      Color(0x3307090E),
                      Color(0x9907090E),
                      Color(0xF007090E),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: 14,
                left: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.65)),
                  ),
                  child: Text(
                    '#1 TRENDING · ★ ${anime.score}',
                    style: const TextStyle(
                      color: LiquidGlassColors.pureWhite,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            anime.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: LiquidGlassColors.pureWhite,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${anime.studio} · ${anime.genres.take(3).join(" • ")}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: LiquidGlassColors.softSilver,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                      decoration: BoxDecoration(
                        color: LiquidGlassColors.pureWhite,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded, color: LiquidGlassColors.obsidianBlack, size: 18),
                          SizedBox(width: 4),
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
          height: 222,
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
