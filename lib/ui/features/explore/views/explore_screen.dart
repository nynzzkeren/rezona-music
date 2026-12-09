import 'dart:async';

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

/// Liquid Glass Search Results & Genre Filter Screen matching Reference #6 (`1000825757.jpg`).
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    this.globalChatService,
    this.authRepo,
    this.initialGenre,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final GlobalChatService? globalChatService;
  final AuthRepository? authRepo;
  final String? initialGenre;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  String? _selectedGenre;
  String _sortMode = 'Relevant'; // 'Relevant' | 'Rating' | 'Views'
  List<AnimeSeries> _results = const [];
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedGenre = widget.initialGenre;
    _runSearch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 420), _runSearch);
  }

  Future<void> _runSearch() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await widget.animeRepo.search(
        keyword: _searchController.text,
        genre: _selectedGenre,
      );
      if (!mounted) return;
      setState(() {
        _results = _applySort(list);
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

  List<AnimeSeries> _applySort(List<AnimeSeries> src) {
    final copy = List<AnimeSeries>.from(src);
    if (_sortMode == 'Rating') {
      copy.sort((a, b) => (double.tryParse(b.score) ?? 0).compareTo(double.tryParse(a.score) ?? 0));
    } else if (_sortMode == 'Views') {
      copy.sort((a, b) => b.views.compareTo(a.views));
    }
    return copy;
  }

  @override
  Widget build(BuildContext context) {
    final genres = widget.animeRepo.getGenres();
    final canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidGlassAmbientBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Search Row (`←` + Frosted Search Input, matching Ref #6!)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 16, 10),
                child: Row(
                  children: [
                    if (canPop)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                    Expanded(
                      child: LiquidGlassCard(
                        borderRadius: 24,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: TextField(
                          controller: _searchController,
                          autofocus: canPop && widget.initialGenre == null,
                          onChanged: _onSearchChanged,
                          onSubmitted: (_) => _runSearch(),
                          style: const TextStyle(color: LiquidGlassColors.pureWhite, fontSize: 14.5),
                          decoration: InputDecoration(
                            hintText: 'Cari judul anime...',
                            hintStyle: const TextStyle(color: LiquidGlassColors.softSilver, fontSize: 14),
                            prefixIcon: const Icon(Icons.search_rounded, color: LiquidGlassColors.softSilver),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded, color: LiquidGlassColors.softSilver),
                                    onPressed: () {
                                      _searchController.clear();
                                      _runSearch();
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Genre Filter Chips
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: genres.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      final active = _selectedGenre == null;
                      return LiquidGlassPill(
                        isActive: active,
                        onTap: () {
                          setState(() => _selectedGenre = null);
                          _runSearch();
                        },
                        child: Text(
                          'Semua',
                          style: TextStyle(
                            color: active ? LiquidGlassColors.pureWhite : LiquidGlassColors.softSilver,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      );
                    }
                    final genre = genres[index - 1];
                    final active = _selectedGenre == genre.name;
                    return LiquidGlassPill(
                      isActive: active,
                      onTap: () {
                        setState(() => _selectedGenre = active ? null : genre.name);
                        _runSearch();
                      },
                      child: Text(
                        genre.name,
                        style: TextStyle(
                          color: active ? LiquidGlassColors.pureWhite : LiquidGlassColors.softSilver,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              // `Hasil Pencarian (X)` + `Relevant ▼` Sorter Row (Ref #6)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Hasil Pencarian (${_results.length})',
                      style: const TextStyle(
                        color: LiquidGlassColors.pureWhite,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    PopupMenuButton<String>(
                      color: LiquidGlassColors.obsidianSurface,
                      onSelected: (mode) {
                        setState(() {
                          _sortMode = mode;
                          _results = _applySort(_results);
                        });
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'Relevant', child: Text('Relevant', style: TextStyle(color: Colors.white))),
                        PopupMenuItem(value: 'Rating', child: Text('Rating Tertinggi', style: TextStyle(color: Colors.white))),
                        PopupMenuItem(value: 'Views', child: Text('Terpopuler', style: TextStyle(color: Colors.white))),
                      ],
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _sortMode,
                            style: const TextStyle(
                              color: LiquidGlassColors.pearlWhite,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.arrow_drop_down_rounded, color: Colors.white),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Rich Horizontal Search Result Cards (Poster + Rating + Eps + Views + Synopsis, Ref #6)
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: LiquidGlassColors.cyanPrism),
                      )
                    : _error != null
                        ? Center(
                            child: Text(
                              'Gagal mencari: $_error',
                              style: const TextStyle(color: LiquidGlassColors.softSilver),
                            ),
                          )
                        : _results.isEmpty
                            ? const Center(
                                child: Text(
                                  'Tidak ada anime ditemukan.',
                                  style: TextStyle(color: LiquidGlassColors.softSilver),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 118),
                                itemCount: _results.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 14),
                                itemBuilder: (context, index) {
                                  final anime = _results[index];
                                  return LiquidGlassCard(
                                    enableBlur: false,
                                    borderRadius: 20,
                                    padding: const EdgeInsets.all(11),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => AnimeDetailScreen(
                                            initialSeries: anime,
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
                                    },
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        // Vertical Poster with ★ Score & Eps X
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(14),
                                          child: SizedBox(
                                            width: 106,
                                            height: 148,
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
                                                      colors: [Colors.transparent, Color(0xDD05070D)],
                                                    ),
                                                  ),
                                                ),
                                                if (anime.score.isNotEmpty && anime.score != '-')
                                                  Positioned(
                                                    top: 6,
                                                    right: 6,
                                                    child: Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: Colors.black.withValues(alpha: 0.7),
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          const Icon(
                                                            Icons.star_rounded,
                                                            size: 11,
                                                            color: LiquidGlassColors.amberKey,
                                                          ),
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
                                                    anime.totalEpisode > 0
                                                        ? 'Eps ${anime.totalEpisode}'
                                                        : anime.type,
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
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                anime.title,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: LiquidGlassColors.pureWhite,
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w800,
                                                  height: 1.2,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.remove_red_eye_outlined,
                                                    size: 13,
                                                    color: LiquidGlassColors.softSilver,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${formatCompactCount(anime.views)} views',
                                                    style: const TextStyle(
                                                      color: LiquidGlassColors.softSilver,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                anime.synopsis,
                                                maxLines: 4,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: LiquidGlassColors.pearlWhite,
                                                  fontSize: 12.5,
                                                  height: 1.4,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
