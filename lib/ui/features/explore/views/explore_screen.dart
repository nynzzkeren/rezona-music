import 'dart:async';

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

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.animeRepo,
    required this.keyVault,
    required this.playbackManager,
    required this.downloadService,
    required this.watchPartyService,
    this.authRepo,
  });

  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;
  final ActivePlaybackManager playbackManager;
  final OfflineDownloadService downloadService;
  final WatchPartyService watchPartyService;
  final AuthRepository? authRepo;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  String? _selectedGenre;
  List<AnimeSeries> _results = const [];
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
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
        _results = list;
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

  @override
  Widget build(BuildContext context) {
    final genres = widget.animeRepo.getGenres();

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Jelajah Anime',
                  style: TextStyle(
                    color: LiquidGlassColors.pureWhite,
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: LiquidGlassColors.glassElevated,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: LiquidGlassColors.borderSpecular),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) => _runSearch(),
                    style: const TextStyle(color: LiquidGlassColors.pureWhite, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Cari judul anime (contoh: Naruto, One Piece)...',
                      hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 13.5),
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
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ),

          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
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
                      'Semua Genre',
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
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(18, 4, 18, 110),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              childAspectRatio: 0.56,
                              crossAxisSpacing: 11,
                              mainAxisSpacing: 14,
                            ),
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final anime = _results[index];
                              return AnimePosterCard(
                                anime: anime,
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
                                        authRepo: widget.authRepo,
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
