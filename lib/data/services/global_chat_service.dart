import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class CommunityChatMessage {
  const CommunityChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.level,
    required this.text,
    required this.timestampMs,
    this.likes = 0,
  });

  final String id;
  final String senderId;
  final String senderName;
  final int level;
  final String text;
  final int timestampMs;
  final int likes;

  String get relativeTimeLabel {
    final diffSec = ((DateTime.now().millisecondsSinceEpoch - timestampMs) / 1000).round();
    if (diffSec < 60) return 'Baru saja';
    if (diffSec < 3600) return '${diffSec ~/ 60} mnt lalu';
    if (diffSec < 86400) return '${diffSec ~/ 3600} jam lalu';
    return '${diffSec ~/ 86400} hari lalu';
  }

  factory CommunityChatMessage.fromJson(Map<String, dynamic> json) {
    return CommunityChatMessage(
      id: (json['id'] ?? '').toString(),
      senderId: (json['senderId'] ?? '').toString(),
      senderName: (json['senderName'] ?? 'Nakama').toString(),
      level: (json['level'] as num?)?.toInt() ?? 1,
      text: (json['text'] ?? '').toString(),
      timestampMs: (json['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'level': level,
        'text': text,
        'ts': timestampMs,
        'likes': likes,
      };
}

/// Real-time Global Community Chat + Per-Episode Comments powered by live NDJSON streaming (`ntfy.sh`)
/// with persistent local cache so conversations load instantly!
class GlobalChatService extends ChangeNotifier {
  GlobalChatService() : _clientId = 'gc_${Random().nextInt(899999) + 100000}';

  static const String _baseUrl = 'https://ntfy.sh';
  static const String _globalTopic = 'aetherani_global_chat_id_v1';
  static const String _kCachedGlobalKey = 'aether_global_chat_cache_v1';
  static const String _kCachedCommentsPrefix = 'aether_ep_comments_v1_';

  final String _clientId;
  final List<CommunityChatMessage> _globalMessages = <CommunityChatMessage>[];
  int _unreadCount = 0;
  bool _isSheetOpen = false;

  http.Client? _globalClient;
  StreamSubscription<String>? _globalSub;

  List<CommunityChatMessage> get globalMessages => List.unmodifiable(_globalMessages);
  int get unreadCount => _unreadCount;
  String get clientId => _clientId;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCachedGlobalKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        _globalMessages.addAll(
          list.whereType<Map<String, dynamic>>().map(CommunityChatMessage.fromJson),
        );
      } catch (_) {}
    }

    if (_globalMessages.isEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      _globalMessages.addAll([
        CommunityChatMessage(
          id: 'seed_1',
          senderId: 'sys_1',
          senderName: 'AetherBot',
          level: 99,
          text: 'Selamat datang di Global Chat AetherAni! Ngobrol anime & ajak nobar di sini.',
          timestampMs: now - 300000,
        ),
      ]);
    }
    _connectGlobalStream();
  }

  void setSheetOpen(bool open) {
    _isSheetOpen = open;
    if (open && _unreadCount != 0) {
      _unreadCount = 0;
      notifyListeners();
    }
  }

  Future<void> _connectGlobalStream() async {
    await _globalSub?.cancel();
    _globalClient?.close();
    try {
      final client = http.Client();
      _globalClient = client;
      final req = http.Request('GET', Uri.parse('$_baseUrl/$_globalTopic/json?since=6h'));
      final res = await client.send(req).timeout(const Duration(seconds: 12));
      _globalSub = res.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_onGlobalLine, onError: (_) {}, cancelOnError: false);
    } catch (_) {}
  }

  void _onGlobalLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      final outer = jsonDecode(line) as Map<String, dynamic>;
      if (outer['event'] != 'message') return;
      final rawMsg = outer['message']?.toString();
      if (rawMsg == null || rawMsg.isEmpty) return;

      final data = jsonDecode(rawMsg) as Map<String, dynamic>;
      final msg = CommunityChatMessage.fromJson(data);
      if (msg.text.trim().isEmpty) return;
      if (_globalMessages.any((m) => m.id == msg.id)) return;

      _globalMessages.add(msg);
      if (_globalMessages.length > 100) {
        _globalMessages.removeAt(0);
      }
      if (!_isSheetOpen && msg.senderId != _clientId) {
        _unreadCount += 1;
      }
      _persistGlobalCache();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> sendGlobalMessage({
    required String senderName,
    required int level,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final msg = CommunityChatMessage(
      id: '${_clientId}_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _clientId,
      senderName: senderName.trim().isEmpty ? 'Nakama' : senderName.trim(),
      level: level,
      text: trimmed,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );

    _globalMessages.add(msg);
    if (_globalMessages.length > 100) _globalMessages.removeAt(0);
    _persistGlobalCache();
    notifyListeners();

    try {
      await http
          .post(
            Uri.parse('$_baseUrl/$_globalTopic'),
            body: jsonEncode(msg.toJson()),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> _persistGlobalCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kCachedGlobalKey,
      jsonEncode(_globalMessages.take(60).map((e) => e.toJson()).toList()),
    );
  }

  // =========================================================================
  // PER-EPISODE COMMENTS (Matches Watch Screen Reference 1000825765.jpg!)
  // =========================================================================
  Future<List<CommunityChatMessage>> fetchEpisodeComments(
    int seriesId,
    String episodeNumber,
  ) async {
    final cacheKey = '$_kCachedCommentsPrefix${seriesId}_$episodeNumber';
    final prefs = await SharedPreferences.getInstance();
    final mapById = <String, CommunityChatMessage>{};

    final cachedRaw = prefs.getString(cacheKey);
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final list = jsonDecode(cachedRaw) as List<dynamic>;
        for (final item in list.whereType<Map<String, dynamic>>()) {
          final m = CommunityChatMessage.fromJson(item);
          if (m.id.isNotEmpty) mapById[m.id] = m;
        }
      } catch (_) {}
    }

    try {
      final topic = 'aetherani_ep_${seriesId}_${episodeNumber.replaceAll(RegExp(r"[^a-zA-Z0-9]"), "")}';
      final res = await http
          .get(Uri.parse('$_baseUrl/$topic/json?poll=1&since=24h'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        for (final line in const LineSplitter().convert(res.body)) {
          if (line.trim().isEmpty) continue;
          final outer = jsonDecode(line) as Map<String, dynamic>;
          if (outer['event'] != 'message') continue;
          final innerStr = outer['message']?.toString();
          if (innerStr == null || innerStr.isEmpty) continue;
          final m = CommunityChatMessage.fromJson(jsonDecode(innerStr) as Map<String, dynamic>);
          if (m.id.isNotEmpty && m.text.isNotEmpty) {
            mapById[m.id] = m;
          }
        }
      }
    } catch (_) {}

    final sorted = mapById.values.toList()
      ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
    await prefs.setString(cacheKey, jsonEncode(sorted.take(50).map((e) => e.toJson()).toList()));
    return sorted;
  }

  Future<List<CommunityChatMessage>> postEpisodeComment({
    required int seriesId,
    required String episodeNumber,
    required String senderName,
    required int level,
    required String text,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return fetchEpisodeComments(seriesId, episodeNumber);

    final msg = CommunityChatMessage(
      id: '${_clientId}_${DateTime.now().millisecondsSinceEpoch}',
      senderId: _clientId,
      senderName: senderName.trim().isEmpty ? 'Nakama' : senderName.trim(),
      level: level,
      text: trimmed,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );

    final cacheKey = '$_kCachedCommentsPrefix${seriesId}_$episodeNumber';
    final prefs = await SharedPreferences.getInstance();
    final current = await fetchEpisodeComments(seriesId, episodeNumber);
    final updated = [msg, ...current.where((c) => c.id != msg.id)];
    await prefs.setString(cacheKey, jsonEncode(updated.take(50).map((e) => e.toJson()).toList()));

    try {
      final topic = 'aetherani_ep_${seriesId}_${episodeNumber.replaceAll(RegExp(r"[^a-zA-Z0-9]"), "")}';
      await http
          .post(Uri.parse('$_baseUrl/$topic'), body: jsonEncode(msg.toJson()))
          .timeout(const Duration(seconds: 7));
    } catch (_) {}

    return updated;
  }

  @override
  void dispose() {
    _globalSub?.cancel();
    _globalClient?.close();
    super.dispose();
  }
}
