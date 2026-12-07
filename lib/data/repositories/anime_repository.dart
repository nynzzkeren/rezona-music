import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/anime_models.dart';
import '../services/animelovers_api_service.dart';

class WatchHistoryEntry {
  const WatchHistoryEntry({
    required this.series,
    required this.episodeNumber,
    required this.watchedAtMs,
  });

  final AnimeSeries series;
  final String episodeNumber;
  final int watchedAtMs;

  factory WatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    return WatchHistoryEntry(
      series: AnimeSeries.fromJson(json['series'] as Map<String, dynamic>),
      episodeNumber: (json['episodeNumber'] ?? '1').toString(),
      watchedAtMs: (json['watchedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'series': series.toJson(),
        'episodeNumber': episodeNumber,
        'watchedAtMs': watchedAtMs,
      };
}

class AnimeRepository extends ChangeNotifier {
  AnimeRepository({required AnimeloversApiService apiService}) : _api = apiService;

  static const String _kBookmarksKey = 'anime_bookmarks_v1';
  static const String _kHistoryKey = 'anime_watch_history_v1';

  final AnimeloversApiService _api;

  AnimeHomeData? _cachedHome;
  final Map<int, AnimeSeries> _detailCache = {};
  final Map<int, List<AnimeEpisode>> _episodesCache = {};

  List<AnimeSeries> _bookmarks = const [];
  List<WatchHistoryEntry> _history = const [];

  List<AnimeSeries> get bookmarks => _bookmarks;
  List<WatchHistoryEntry> get history => _history;

  Future<void> initLocalState() async {
    final prefs = await SharedPreferences.getInstance();
    final rawBm = prefs.getString(_kBookmarksKey);
    if (rawBm != null && rawBm.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBm) as List<dynamic>;
        _bookmarks = decoded
            .whereType<Map<String, dynamic>>()
            .map(AnimeSeries.fromJson)
            .toList();
      } catch (_) {}
    }

    final rawHist = prefs.getString(_kHistoryKey);
    if (rawHist != null && rawHist.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawHist) as List<dynamic>;
        _history = decoded
            .whereType<Map<String, dynamic>>()
            .map(WatchHistoryEntry.fromJson)
            .toList();
      } catch (_) {}
    }
    notifyListeners();
  }

  bool isBookmarked(int seriesId) => _bookmarks.any((b) => b.id == seriesId);

  Future<void> toggleBookmark(AnimeSeries series) async {
    final updated = List<AnimeSeries>.from(_bookmarks);
    final idx = updated.indexWhere((b) => b.id == series.id);
    if (idx >= 0) {
      updated.removeAt(idx);
    } else {
      updated.insert(0, series);
    }
    _bookmarks = updated;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBookmarksKey, jsonEncode(updated.map((e) => e.toJson()).toList()));
  }

  Future<void> recordWatchHistory(AnimeSeries series, String episodeNumber) async {
    final updated = List<WatchHistoryEntry>.from(_history)
      ..removeWhere((h) => h.series.id == series.id)
      ..insert(
        0,
        WatchHistoryEntry(
          series: series,
          episodeNumber: episodeNumber,
          watchedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
    _history = updated.take(30).toList();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHistoryKey, jsonEncode(_history.map((e) => e.toJson()).toList()));
  }

  Future<AnimeHomeData> getHome({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedHome != null) return _cachedHome!;
    final data = await _api.home(limit: 14);
    _cachedHome = data;
    return data;
  }

  Future<List<AnimeSeries>> search({
    String keyword = '',
    String? genre,
    String? type,
    String? status,
  }) {
    return _api.search(keyword, genre: genre, type: type, status: status, limit: 24);
  }

  Future<AnimeSeries> getDetail(String idOrSlug, {int? seriesId}) async {
    if (seriesId != null && _detailCache.containsKey(seriesId)) {
      return _detailCache[seriesId]!;
    }
    final detail = await _api.detail(idOrSlug);
    _detailCache[detail.id] = detail;
    return detail;
  }

  Future<List<AnimeEpisode>> getEpisodesWithStreams(int seriesId, {bool forceRefresh = false}) async {
    if (!forceRefresh && _episodesCache.containsKey(seriesId)) {
      return _episodesCache[seriesId]!;
    }
    final eps = await _api.episodes(seriesId);
    eps.sort((a, b) => a.indexEps.compareTo(b.indexEps));
    _episodesCache[seriesId] = eps;
    return eps;
  }

  List<AnimeGenre> getGenres() => AnimeloversApiService.genresList;
}
