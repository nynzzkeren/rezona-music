import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../domain/models/anime_models.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';
import '../../detail/views/anime_detail_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;

  void _openDetail(BuildContext context, AnimeSeries series) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimeDetailScreen(
          initialSeries: series,
          animeRepo: animeRepo,
          keyVault: keyVault,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: animeRepo,
        builder: (context, _) {
          final bookmarks = animeRepo.bookmarks;
          final history = animeRepo.history;

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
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
                'Bookmark & riwayat tontonan terakhirmu',
                style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
              ),
              const SizedBox(height: 20),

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
                ...history.take(5).map(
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Terakhir ditonton: Episode ${entry.episodeNumber}',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.cyanPrism,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.play_circle_fill_rounded, color: LiquidGlassColors.pureWhite, size: 30),
                            ],
                          ),
                        ),
                      ),
                    ),
                const SizedBox(height: 16),
              ],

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
