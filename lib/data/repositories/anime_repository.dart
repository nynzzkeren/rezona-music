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
    this.positionMs = 0,
    this.durationMs = 0,
  });

  final AnimeSeries series;
  final String episodeNumber;
  final int watchedAtMs;
  final int positionMs;
  final int durationMs;

  double get progressFraction {
    if (durationMs <= 0) return 0.0;
    return (positionMs / durationMs).clamp(0.0, 1.0);
  }

  String get remainingLabel {
    if (durationMs <= 0) return 'Episode $episodeNumber';
    final remSec = ((durationMs - positionMs) / 1000).round().clamp(0, 99999);
    final remMin = (remSec / 60).ceil();
    if (remMin <= 1) return 'Ep $episodeNumber · Selesai';
    return 'Ep $episodeNumber · Sisa $remMin mnt';
  }

  factory WatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    return WatchHistoryEntry(
      series: AnimeSeries.fromJson(json['series'] as Map<String, dynamic>),
      episodeNumber: (json['episodeNumber'] ?? '1').toString(),
      watchedAtMs: (json['watchedAtMs'] as num?)?.toInt() ?? 0,
      positionMs: (json['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'series': series.toJson(),
        'episodeNumber': episodeNumber,
        'watchedAtMs': watchedAtMs,
        'positionMs': positionMs,
        'durationMs': durationMs,
      };
}

class AnimeRepository extends ChangeNotifier {
  AnimeRepository({required AnimeloversApiService apiService}) : _api = apiService;

  static const String _kBookmarksKey = 'anime_bookmarks_v1';
  static const String _kHistoryKey = 'anime_watch_history_v1';
  static const String _kProgressMapKey = 'anime_episode_progress_v1';

  final AnimeloversApiService _api;

  AnimeHomeData? _cachedHome;
  final Map<int, AnimeSeries> _detailCache = {};
  final Map<int, List<AnimeEpisode>> _episodesCache = {};

  List<AnimeSeries> _bookmarks = const [];
  List<WatchHistoryEntry> _history = const [];
  final Map<String, int> _episodePositionMs = {};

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

    final rawProg = prefs.getString(_kProgressMapKey);
    if (rawProg != null && rawProg.isNotEmpty) {
      try {
        final map = jsonDecode(rawProg) as Map<String, dynamic>;
        map.forEach((k, v) {
          if (v is num) _episodePositionMs[k] = v.toInt();
        });
      } catch (_) {}
    }
    notifyListeners();
  }

  bool isBookmarked(int seriesId) => _bookmarks.any((b) => b.id == seriesId);

  int getSavedPositionMs(int seriesId, String episodeNumber) {
    return _episodePositionMs['$seriesId:$episodeNumber'] ?? 0;
  }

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

  Future<void> recordWatchHistory(
    AnimeSeries series,
    String episodeNumber, {
    int positionMs = 0,
    int durationMs = 0,
  }) async {
    final epKey = '${series.id}:$episodeNumber';
    if (positionMs > 0) {
      _episodePositionMs[epKey] = positionMs;
    }

    final updated = List<WatchHistoryEntry>.from(_history)
      ..removeWhere((h) => h.series.id == series.id)
      ..insert(
        0,
        WatchHistoryEntry(
          series: series,
          episodeNumber: episodeNumber,
          watchedAtMs: DateTime.now().millisecondsSinceEpoch,
          positionMs: positionMs > 0 ? positionMs : (_episodePositionMs[epKey] ?? 0),
          durationMs: durationMs,
        ),
      );
    _history = updated.take(30).toList();
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHistoryKey, jsonEncode(_history.map((e) => e.toJson()).toList()));
    await prefs.setString(_kProgressMapKey, jsonEncode(_episodePositionMs));
  }

  Future<AnimeHomeData> getHome({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedHome != null) return _cachedHome!;
    final data = await _api.home(limit: 16);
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
