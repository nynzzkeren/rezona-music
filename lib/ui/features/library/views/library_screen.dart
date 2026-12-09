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

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    this.globalChatService,
    this.authRepo,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final GlobalChatService? globalChatService;
  final AuthRepository? authRepo;

  void _openDetail(BuildContext context, AnimeSeries series) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimeDetailScreen(
          initialSeries: series,
          animeRepo: animeRepo,
          keyVault: keyVault,
          playbackManager: playbackManager,
          downloadService: downloadService,
          watchPartyService: watchPartyService,
          globalChatService: globalChatService,
          authRepo: authRepo,
        ),
      ),
    );
  }

  void _playOffline(OfflineEpisodeRecord rec) {
    final series = AnimeSeries(
      id: rec.seriesId,
      slug: '${rec.seriesId}',
      title: rec.seriesTitle,
      cover: rec.seriesCover,
      studio: 'Offline',
      synopsis: 'Episode tersimpan untuk ditonton tanpa internet.',
      score: '-',
      type: 'Offline',
      status: 'Tersimpan',
      releaseDate: '-',
      genres: const ['Offline'],
      totalEpisode: 1,
      views: 0,
      watchers: 0,
    );
    final epNumInt = int.tryParse(rec.episodeNumber) ?? 1;
    final ep = AnimeEpisode(
      id: 0,
      seriesId: rec.seriesId,
      episode: rec.episodeNumber,
      indexEps: epNumInt,
      url: '',
      thumbnail: rec.seriesCover,
      views: 0,
    );
    playbackManager.openEpisode(
      series: series,
      episodes: [ep],
      episode: ep,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([animeRepo, downloadService]),
        builder: (context, _) {
          final bookmarks = animeRepo.bookmarks;
          final history = animeRepo.history;
          final downloads = downloadService.downloads;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 114),
            children: [
              const Text(
                'Koleksiku',
                style: TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const Text(
                'Unduhan offline, riwayat terakhir & bookmark anime',
                style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
              ),
              const SizedBox(height: 20),

              // 1. Unduhan Offline Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'UNDUHAN OFFLINE',
                    style: TextStyle(
                      color: LiquidGlassColors.emeraldBonus,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                    ),
                  ),
                  Text(
                    '${downloads.length} Episode',
                    style: const TextStyle(
                      color: LiquidGlassColors.smokySilver,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (downloads.isEmpty)
                const LiquidGlassCard(
                  borderRadius: 18,
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.download_for_offline_outlined, color: LiquidGlassColors.smokySilver, size: 26),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Belum ada episode offline. Tekan tombol Download di halaman pemutar video untuk menonton tanpa kuota.',
                          style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...downloads.map(
                  (rec) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: LiquidGlassCard(
                      borderRadius: 18,
                      padding: const EdgeInsets.all(10),
                      onTap: () => _playOffline(rec),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: CachedNetworkImage(
                              imageUrl: rec.seriesCover,
                              width: 54,
                              height: 70,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                width: 54,
                                height: 70,
                                color: LiquidGlassColors.slateSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  rec.seriesTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Episode ${rec.episodeNumber} · ${rec.resolution} · ${rec.sizeLabel}',
                                  style: const TextStyle(
                                    color: LiquidGlassColors.emeraldBonus,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, color: LiquidGlassColors.smokySilver, size: 20),
                            onPressed: () => downloadService.deleteDownload(rec.seriesId, rec.episodeNumber),
                          ),
                          const Icon(Icons.play_circle_fill_rounded, color: LiquidGlassColors.pureWhite, size: 28),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 20),

              // 2. Lanjutkan Menonton (with Progress Bar!)
              if (history.isNotEmpty) ...[
                const Text(
                  'LANJUTKAN MENONTON',
                  style: TextStyle(
                    color: LiquidGlassColors.cyanPrism,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 10),
                ...history.take(6).map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: LiquidGlassCard(
                          borderRadius: 18,
                          padding: const EdgeInsets.all(10),
                          onTap: () => _openDetail(context, entry.series),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: CachedNetworkImage(
                                  imageUrl: entry.series.cover,
                                  width: 56,
                                  height: 74,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.series.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Episode ${entry.episodeNumber} · ${entry.remainingLabel}',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.cyanPrism,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(99),
                                      child: LinearProgressIndicator(
                                        value: entry.progressFraction > 0 ? entry.progressFraction : 0.08,
                                        minHeight: 4,
                                        backgroundColor: Colors.white12,
                                        valueColor: const AlwaysStoppedAnimation<Color>(
                                          LiquidGlassColors.cyanPrism,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.play_circle_fill_rounded, color: LiquidGlassColors.pureWhite, size: 28),
                            ],
                          ),
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
              ],

              // 3. Bookmark Anime Grid
              const Text(
                'BOOKMARK ANIME',
                style: TextStyle(
                  color: LiquidGlassColors.smokySilver,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 10),

              if (bookmarks.isEmpty)
                const LiquidGlassCard(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.bookmark_border_rounded, color: LiquidGlassColors.smokySilver, size: 34),
                      SizedBox(height: 8),
                      Text(
                        'Belum ada anime yang disimpan',
                        style: TextStyle(
                          color: LiquidGlassColors.pearlWhite,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Tekan ikon Bookmark di halaman detail anime untuk menyimpannya di sini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12),
                      ),
                    ],
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    childAspectRatio: 0.56,
                    crossAxisSpacing: 11,
                    mainAxisSpacing: 14,
                  ),
                  itemCount: bookmarks.length,
                  itemBuilder: (context, index) => AnimePosterCard(
                    anime: bookmarks[index],
                    onTap: () => _openDetail(context, bookmarks[index]),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
