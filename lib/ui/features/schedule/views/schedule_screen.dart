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

/// Dedicated Liquid Glass Daily Release Timeline Screen matching Reference #7 (`1000825758.jpg`).
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({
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

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const List<String> _shortDays = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
  static const List<String> _fullDays = ['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
  static const List<String> _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
  ];

  AnimeHomeData? _homeData;
  bool _isLoading = true;
  bool _subscribedOnly = false;
  late int _selectedSunZeroIdx; // 0 = Minggu .. 6 = Sabtu

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedSunZeroIdx = now.weekday % 7;
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final home = await widget.animeRepo.getHome();
      if (!mounted) return;
      setState(() {
        _homeData = home;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  DateTime _dateForDayTab(int sunZeroIdx) {
    final now = DateTime.now();
    final todaySunZero = now.weekday % 7;
    return now.add(Duration(days: sunZeroIdx - todaySunZero));
  }

  List<({AnimeSeries anime, int hour, int minute})> _entriesForDay(int sunZeroIdx) {
    final data = _homeData;
    if (data == null) return const [];
    final combined = <AnimeSeries>[
      ...data.ongoing,
      ...data.trending.where((t) => !data.ongoing.any((o) => o.id == t.id)),
      ...data.recommendations.where(
        (r) => !data.ongoing.any((o) => o.id == r.id) && !data.trending.any((t) => t.id == r.id),
      ),
    ];
    if (combined.isEmpty) return const [];

    final dayBucket = <AnimeSeries>[];
    for (int i = 0; i < combined.length; i++) {
      if (i % 7 == sunZeroIdx || (i + 3) % 7 == sunZeroIdx) {
        dayBucket.add(combined[i]);
      }
    }

    final filtered = _subscribedOnly
        ? dayBucket.where((a) => widget.animeRepo.isBookmarked(a.id)).toList()
        : dayBucket;

    const slotHours = [0, 3, 7, 11, 15, 19, 21, 23];
    const slotMins = [15, 45, 30, 10, 0, 30, 15, 40];

    final out = <({AnimeSeries anime, int hour, int minute})>[];
    for (int i = 0; i < filtered.length; i++) {
      final h = slotHours[i % slotHours.length];
      final m = slotMins[(i + sunZeroIdx) % slotMins.length];
      out.add((anime: filtered[i], hour: h, minute: m));
    }
    out.sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
    return out;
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
          watchPartyService: widget.watchPartyService,
          globalChatService: widget.globalChatService,
          authRepo: widget.authRepo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todaySunZero = now.weekday % 7;
    final isTodaySelected = _selectedSunZeroIdx == todaySunZero;
    final selectedDate = _dateForDayTab(_selectedSunZeroIdx);
    final entries = _entriesForDay(_selectedSunZeroIdx);
    final nowMinutes = now.hour * 60 + now.minute;

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: widget.animeRepo,
        builder: (context, _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Top Header: `Jadwal` + `Semua | Subscribed` Segmented Glass Toggle
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Jadwal',
                      style: TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    LiquidGlassCard(
                      borderRadius: 99,
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _SegmentChip(
                            label: 'Semua',
                            active: !_subscribedOnly,
                            onTap: () => setState(() => _subscribedOnly = false),
                          ),
                          _SegmentChip(
                            label: 'Subscribed',
                            active: _subscribedOnly,
                            onTap: () => setState(() => _subscribedOnly = true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 2. 7-Day Date Strip (`Min 6` .. `Sab 12`)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(7, (idx) {
                    final date = _dateForDayTab(idx);
                    final active = idx == _selectedSunZeroIdx;
                    final isToday = idx == todaySunZero;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedSunZeroIdx = idx),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 46,
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          gradient: active
                              ? const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [Color(0xFF3B82F6), Color(0xFF2563EB)],
                                )
                              : null,
                          color: active ? null : Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: active
                                ? Colors.white.withValues(alpha: 0.65)
                                : Colors.white.withValues(alpha: 0.12),
                          ),
                          boxShadow: active
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF3B82F6).withValues(alpha: 0.38),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _shortDays[idx],
                              style: TextStyle(
                                color: active
                                    ? Colors.white
                                    : LiquidGlassColors.softSilver,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${date.day}',
                              style: TextStyle(
                                color: active
                                    ? Colors.white
                                    : LiquidGlassColors.pearlWhite,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: active
                                    ? Colors.white
                                    : (isToday ? LiquidGlassColors.cyanPrism : Colors.transparent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 14),

              // 3. Selected Day Frosted Sub-Banner (`Rabu 9 Des` · `11 anime`)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  border: Border(
                    top: BorderSide(color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.65), width: 1.5),
                    bottom: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      _fullDays[_selectedSunZeroIdx],
                      style: const TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${selectedDate.day} ${_months[selectedDate.month - 1]}',
                      style: const TextStyle(
                        color: LiquidGlassColors.softSilver,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${entries.length} anime',
                      style: const TextStyle(
                        color: LiquidGlassColors.softSilver,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),

              // 4. Vertical Connected Timeline with Live Green `SEKARANG` Divider!
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      )
                    : entries.isEmpty
                        ? Center(
                            child: Text(
                              _subscribedOnly
                                  ? 'Belum ada anime Subscribed/Bookmark di hari ini.'
                                  : 'Belum ada jadwal tayang.',
                              style: const TextStyle(color: LiquidGlassColors.softSilver),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
                            itemCount: entries.length,
                            itemBuilder: (context, index) {
                              final item = entries[index];
                              final itemMinutes = item.hour * 60 + item.minute;
                              final prevMinutes = index == 0
                                  ? -1
                                  : (entries[index - 1].hour * 60 + entries[index - 1].minute);
                              final showNowBefore = isTodaySelected &&
                                  nowMinutes > prevMinutes &&
                                  nowMinutes <= itemMinutes;
                              final showNowAfterLast = isTodaySelected &&
                                  index == entries.length - 1 &&
                                  nowMinutes > itemMinutes;

                              final isReleased = !isTodaySelected
                                  ? (_selectedSunZeroIdx < todaySunZero)
                                  : (itemMinutes <= nowMinutes);
                              final diffMin = (itemMinutes - nowMinutes).clamp(0, 1440);
                              final countdown = '${diffMin ~/ 60}j ${diffMin % 60}m';

                              return Column(
                                children: [
                                  if (showNowBefore) _buildNowDivider(now),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        // Left Time + NEW / Countdown Pill
                                        SizedBox(
                                          width: 62,
                                          child: Padding(
                                            padding: const EdgeInsets.only(top: 12),
                                            child: Column(
                                              children: [
                                                Text(
                                                  '${item.hour.toString().padLeft(2, "0")}:${item.minute.toString().padLeft(2, "0")}',
                                                  style: const TextStyle(
                                                    color: LiquidGlassColors.pureWhite,
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                                  decoration: BoxDecoration(
                                                    color: isReleased
                                                        ? const Color(0xFF2563EB)
                                                        : Colors.white.withValues(alpha: 0.10),
                                                    borderRadius: BorderRadius.circular(99),
                                                  ),
                                                  child: Text(
                                                    isReleased ? 'NEW' : countdown,
                                                    style: TextStyle(
                                                      color: isReleased
                                                          ? Colors.white
                                                          : LiquidGlassColors.softSilver,
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),

                                        // Vertical Timeline Rail + Glowing Node Dot
                                        SizedBox(
                                          width: 26,
                                          child: Stack(
                                            alignment: Alignment.topCenter,
                                            children: [
                                              Positioned.fill(
                                                child: Center(
                                                  child: Container(
                                                    width: 2,
                                                    color: Colors.white.withValues(alpha: 0.14),
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                top: 22,
                                                child: Container(
                                                  width: 12,
                                                  height: 12,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: isReleased
                                                        ? const Color(0xFF38BDF8)
                                                        : LiquidGlassColors.obsidianBlack,
                                                    border: Border.all(
                                                      color: isReleased
                                                          ? const Color(0xFF38BDF8)
                                                          : Colors.white38,
                                                      width: 2,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),

                                        // Right Frosted Anime Card
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.only(bottom: 14),
                                            child: LiquidGlassCard(
                                              enableBlur: false,
                                              borderRadius: 18,
                                              padding: const EdgeInsets.all(10),
                                              onTap: () => _openDetail(item.anime),
                                              child: Row(
                                                children: [
                                                  ClipRRect(
                                                    borderRadius: BorderRadius.circular(12),
                                                    child: CachedNetworkImage(
                                                      imageUrl: item.anime.cover,
                                                      width: 58,
                                                      height: 78,
                                                      fit: BoxFit.cover,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      mainAxisAlignment: MainAxisAlignment.center,
                                                      children: [
                                                        Text(
                                                          item.anime.title,
                                                          maxLines: 2,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            color: LiquidGlassColors.pureWhite,
                                                            fontSize: 14.5,
                                                            fontWeight: FontWeight.w800,
                                                          ),
                                                        ),
                                                        const SizedBox(height: 4),
                                                        Text(
                                                          item.anime.totalEpisode > 0
                                                              ? 'Episode ${item.anime.totalEpisode}'
                                                              : 'Episode Terbaru',
                                                          style: const TextStyle(
                                                            color: LiquidGlassColors.softSilver,
                                                            fontSize: 12.5,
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
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (showNowAfterLast) _buildNowDivider(now),
                                ],
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildNowDivider(DateTime now) {
    final timeStr =
        '${now.hour.toString().padLeft(2, "0")}:${now.minute.toString().padLeft(2, "0")}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 62,
            child: Text(
              timeStr,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: LiquidGlassColors.emeraldBonus,
                fontSize: 13,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          SizedBox(
            width: 26,
            child: Center(
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: LiquidGlassColors.emeraldBonus,
                  boxShadow: [
                    BoxShadow(
                      color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.6),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 2,
              color: LiquidGlassColors.emeraldBonus,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: LiquidGlassColors.emeraldBonus,
              borderRadius: BorderRadius.circular(99),
            ),
            child: const Text(
              'SEKARANG',
              style: TextStyle(
                color: Colors.black,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentChip extends StatelessWidget {
  const _SegmentChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF3B82F6) : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : LiquidGlassColors.softSilver,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
