import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/anime_models.dart';

class OfflineEpisodeRecord {
  const OfflineEpisodeRecord({
    required this.seriesId,
    required this.seriesTitle,
    required this.seriesCover,
    required this.episodeNumber,
    required this.resolution,
    required this.filePath,
    required this.fileSizeBytes,
    required this.downloadedAtMs,
  });

  final int seriesId;
  final String seriesTitle;
  final String seriesCover;
  final String episodeNumber;
  final String resolution;
  final String filePath;
  final int fileSizeBytes;
  final int downloadedAtMs;

  String get key => '$seriesId:$episodeNumber';

  String get sizeLabel {
    final mb = fileSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  factory OfflineEpisodeRecord.fromJson(Map<String, dynamic> json) {
    return OfflineEpisodeRecord(
      seriesId: (json['seriesId'] as num?)?.toInt() ?? 0,
      seriesTitle: (json['seriesTitle'] ?? '').toString(),
      seriesCover: (json['seriesCover'] ?? '').toString(),
      episodeNumber: (json['episodeNumber'] ?? '1').toString(),
      resolution: (json['resolution'] ?? 'HD').toString(),
      filePath: (json['filePath'] ?? '').toString(),
      fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
      downloadedAtMs: (json['downloadedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'seriesId': seriesId,
        'seriesTitle': seriesTitle,
        'seriesCover': seriesCover,
        'episodeNumber': episodeNumber,
        'resolution': resolution,
        'filePath': filePath,
        'fileSizeBytes': fileSizeBytes,
        'downloadedAtMs': downloadedAtMs,
      };
}

/// Manages private in-app offline MP4 downloads with live percentage progress.
class OfflineDownloadService extends ChangeNotifier {
  static const String _kRecordsKey = 'offline_episode_records_v1';

  final Map<String, OfflineEpisodeRecord> _records = {};
  final Map<String, double> _activeProgress = {};

  List<OfflineEpisodeRecord> get downloads {
    final list = _records.values.toList()
      ..sort((a, b) => b.downloadedAtMs.compareTo(a.downloadedAtMs));
    return list;
  }

  double? progressFor(int seriesId, String episodeNumber) =>
      _activeProgress['$seriesId:$episodeNumber'];

  OfflineEpisodeRecord? getRecord(int seriesId, String episodeNumber) =>
      _records['$seriesId:$episodeNumber'];

  bool isDownloaded(int seriesId, String episodeNumber) {
    final rec = _records['$seriesId:$episodeNumber'];
    if (rec == null) return false;
    return File(rec.filePath).existsSync();
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kRecordsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final rec = OfflineEpisodeRecord.fromJson(item);
          if (File(rec.filePath).existsSync()) {
            _records[rec.key] = rec;
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<bool> downloadEpisode({
    required AnimeSeries series,
    required String episodeNumber,
    required AnimeStreamSource source,
  }) async {
    final key = '${series.id}:$episodeNumber';
    if (_activeProgress.containsKey(key)) return false;

    _activeProgress[key] = 0.02;
    notifyListeners();

    final client = http.Client();
    try {
      final dir = await getApplicationDocumentsDirectory();
      final outDir = Directory('${dir.path}/offline_episodes');
      if (!outDir.existsSync()) {
        await outDir.create(recursive: true);
      }

      final safeEp = episodeNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filePath = '${outDir.path}/ep_${series.id}_$safeEp.mp4';
      final file = File(filePath);

      final request = http.Request('GET', Uri.parse(source.url));
      request.headers['User-Agent'] =
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/124.0';

      final response = await client.send(request);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        _activeProgress.remove(key);
        notifyListeners();
        return false;
      }

      final totalBytes = response.contentLength ?? 0;
      int received = 0;
      final sink = file.openWrite();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          _activeProgress[key] = (received / totalBytes).clamp(0.02, 0.99);
          notifyListeners();
        }
      }

      await sink.flush();
      await sink.close();

      final rec = OfflineEpisodeRecord(
        seriesId: series.id,
        seriesTitle: series.title,
        seriesCover: series.cover,
        episodeNumber: episodeNumber,
        resolution: source.resolution,
        filePath: filePath,
        fileSizeBytes: received,
        downloadedAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      _records[key] = rec;
      _activeProgress.remove(key);
      await _persist();
      notifyListeners();
      return true;
    } catch (_) {
      _activeProgress.remove(key);
      notifyListeners();
      return false;
    } finally {
      client.close();
    }
  }

  Future<void> deleteDownload(int seriesId, String episodeNumber) async {
    final key = '$seriesId:$episodeNumber';
    final rec = _records.remove(key);
    if (rec != null) {
      try {
        final f = File(rec.filePath);
        if (f.existsSync()) await f.delete();
      } catch (_) {}
    }
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kRecordsKey,
      jsonEncode(_records.values.map((e) => e.toJson()).toList()),
    );
  }
}
