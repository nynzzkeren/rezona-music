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

/// Dedicated Liquid Glass Watch History Screen matching Reference #8 (`1000825759.jpg`).
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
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

  static const List<String> _monthsUpper = [
    'JAN', 'FEB', 'MAR', 'APR', 'MEI', 'JUN', 'JUL', 'AGU', 'SEP', 'OKT', 'NOV', 'DES'
  ];

  String _formatDateHeader(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.day.toString().padLeft(2, "0")} ${_monthsUpper[dt.month - 1]} ${dt.year}';
  }

  String _formatClock(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.hour.toString().padLeft(2, "0")}:${dt.minute.toString().padLeft(2, "0")}';
  }

  String _formatMinSec(int ms) {
    if (ms <= 0) return '00:00';
    final sec = ms ~/ 1000;
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _resumeOrOpen(BuildContext context, WatchHistoryEntry entry) async {
    final isOffline = downloadService.isDownloaded(entry.series.id, entry.episodeNumber);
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
      await playbackManager.openEpisode(
        series: entry.series,
        episodes: [ep],
        episode: ep,
      );
      return;
    }

    final unlocked = keyVault.isEpisodeUnlocked(entry.series.id, entry.episodeNumber);
    if (unlocked) {
      try {
        final eps = await animeRepo.getEpisodesWithStreams(entry.series.id);
        final target = eps.cast<AnimeEpisode?>().firstWhere(
              (e) => e != null && e.episode == entry.episodeNumber,
              orElse: () => null,
            );
        if (target != null) {
          await playbackManager.openEpisode(
            series: entry.series,
            episodes: eps,
            episode: target,
          );
          return;
        }
      } catch (_) {}
    }

    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnimeDetailScreen(
          initialSeries: entry.series,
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

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: animeRepo,
        builder: (context, _) {
          final history = animeRepo.history;

          // Group history by date header
          final grouped = <String, List<WatchHistoryEntry>>{};
          for (final h in history) {
            final key = _formatDateHeader(h.watchedAtMs);
            grouped.putIfAbsent(key, () => <WatchHistoryEntry>[]).add(h);
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
            children: [
              // Header Row
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Riwayat',
                    style: TextStyle(
                      color: LiquidGlassColors.pureWhite,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (history.isEmpty)
                const LiquidGlassCard(
                  padding: EdgeInsets.all(28),
                  child: Column(
                    children: [
                      Icon(Icons.history_rounded, color: LiquidGlassColors.softSilver, size: 40),
                      SizedBox(height: 10),
                      Text(
                        'Belum ada riwayat tontonan',
                        style: TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Episode yang kamu tonton akan otomatis tersimpan lengkap dengan detik terakhirnya di sini.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
                      ),
                    ],
                  ),
                )
              else ...[
                // 1. Featured Top Resume Hero Card (`LANJUTKAN`, Ref #8!)
                Builder(
                  builder: (context) {
                    final latest = history.first;
                    return GestureDetector(
                      onTap: () => _resumeOrOpen(context, latest),
                      child: Container(
                        height: 196,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.34), width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.5),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(23),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CachedNetworkImage(
                                imageUrl: latest.series.cover,
                                fit: BoxFit.cover,
                              ),
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Color(0x3305070C),
                                      Color(0x8805070C),
                                      Color(0xEB05070C),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 14,
                                left: 14,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: const Text(
                                    'LANJUTKAN',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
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
                                            latest.series.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Row(
                                            children: [
                                              const Icon(
                                                Icons.access_time_rounded,
                                                size: 14,
                                                color: LiquidGlassColors.softSilver,
                                              ),
                                              const SizedBox(width: 5),
                                              Flexible(
                                                child: Text(
                                                  'Eps ${latest.episodeNumber} · ${latest.remainingLabel}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: LiquidGlassColors.pearlWhite,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: Colors.black,
                                        size: 30,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: LinearProgressIndicator(
                                  value: latest.progressFraction > 0 ? latest.progressFraction : 0.15,
                                  minHeight: 4,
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
                    );
                  },
                ),
                const SizedBox(height: 22),

                // 2. Date-Grouped History List (`| 09 DES 2026`, Ref #8!)
                for (final group in grouped.entries) ...[
                  Row(
                    children: [
                      Container(
                        width: 3.5,
                        height: 16,
                        decoration: BoxDecoration(
                          color: LiquidGlassColors.cyanPrism,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        group.key,
                        style: const TextStyle(
                          color: LiquidGlassColors.pureWhite,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  for (final item in group.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: GestureDetector(
                        onTap: () => _resumeOrOpen(context, item),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(13),
                              child: CachedNetworkImage(
                                imageUrl: item.series.cover,
                                width: 64,
                                height: 88,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.series.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: LiquidGlassColors.pureWhite,
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 11,
                                              color: LiquidGlassColors.softSilver,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              _formatClock(item.watchedAtMs),
                                              style: const TextStyle(
                                                color: LiquidGlassColors.pearlWhite,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  LiquidGlassCard(
                                    enableBlur: false,
                                    borderRadius: 14,
                                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                                    child: Column(
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'Episode ${item.episodeNumber}',
                                              style: const TextStyle(
                                                color: LiquidGlassColors.pureWhite,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            Text(
                                              item.durationMs > 0
                                                  ? '${_formatMinSec(item.positionMs)} / ${_formatMinSec(item.durationMs)}'
                                                  : 'Baru dimulai',
                                              style: const TextStyle(
                                                color: LiquidGlassColors.softSilver,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 7),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(99),
                                          child: LinearProgressIndicator(
                                            value: item.progressFraction > 0
                                                ? item.progressFraction
                                                : 0.08,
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
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}
