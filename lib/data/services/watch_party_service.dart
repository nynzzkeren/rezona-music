import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../domain/models/anime_models.dart';

class WatchPartyChatMessage {
  const WatchPartyChatMessage({
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.timestampMs,
    this.isSystem = false,
  });

  final String senderId;
  final String senderName;
  final String text;
  final int timestampMs;
  final bool isSystem;
}

class WatchPartyReaction {
  const WatchPartyReaction({
    required this.id,
    required this.emoji,
    required this.senderName,
  });

  final String id;
  final String emoji;
  final String senderName;
}

class WatchPartySyncPayload {
  const WatchPartySyncPayload({
    required this.action,
    required this.series,
    required this.episodeNumber,
    required this.positionMs,
    required this.isPlaying,
    required this.senderName,
  });

  final String action; // 'sync_state' | 'play' | 'pause' | 'seek' | 'episode'
  final AnimeSeries? series;
  final String episodeNumber;
  final int positionMs;
  final bool isPlaying;
  final String senderName;
}

/// Real-time Multi-Device Watch Party ("Nonton Bareng") Service using live NDJSON pub/sub streaming.
/// Supports:
/// - Create Room (`createRoom`) -> generates 6-char Room Code (e.g. `AE7K9M`)
/// - Join Room (`joinRoom`) -> connects to friend's Room Code across any network (Wi-Fi / 4G / 5G)
/// - Automatic Play / Pause / Seek / Episode synchronization
/// - Live Room Chat & Instant Floating Reactions
class WatchPartyService extends ChangeNotifier {
  WatchPartyService() : _clientId = 'u_${Random().nextInt(899999) + 100000}';

  static const String _basePubSubUrl = 'https://ntfy.sh';
  static const String _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  final String _clientId;
  String? _roomCode;
  String _nickname = 'Nakama';
  bool _isHost = false;
  bool _isConnecting = false;
  String? _error;

  final Set<String> _members = <String>{};
  final List<WatchPartyChatMessage> _messages = <WatchPartyChatMessage>[];
  final List<WatchPartyReaction> _activeReactions = <WatchPartyReaction>[];

  http.Client? _streamClient;
  StreamSubscription<String>? _streamSub;
  bool _suppressOutgoingSync = false;

  /// Callback wired to ActivePlaybackManager to apply remote play/pause/seek/episode changes.
  Future<void> Function(WatchPartySyncPayload payload)? onRemoteSync;

  /// Callback allowing WatchPartyService to read current local playback snapshot when a newcomer joins.
  WatchPartySyncPayload? Function()? getLocalPlaybackSnapshot;

  String get clientId => _clientId;
  String? get roomCode => _roomCode;
  String get nickname => _nickname;
  bool get isInRoom => _roomCode != null;
  bool get isHost => _isHost;
  bool get isConnecting => _isConnecting;
  String? get error => _error;
  int get memberCount => max(1, _members.length);
  List<WatchPartyChatMessage> get messages => List.unmodifiable(_messages);
  List<WatchPartyReaction> get activeReactions => List.unmodifiable(_activeReactions);
  bool get isSuppressingOutgoingSync => _suppressOutgoingSync;

  String _topicFor(String code) => 'aetherani_nobar_${code.toUpperCase()}';

  String _generateCode() {
    final rnd = Random.secure();
    return List.generate(6, (_) => _codeChars[rnd.nextInt(_codeChars.length)]).join();
  }

  Future<String> createRoom({required String nickname}) async {
    final cleanName = nickname.trim().isEmpty ? 'Host Anime' : nickname.trim();
    final code = _generateCode();
    await _connectToRoom(code: code, nickname: cleanName, asHost: true);
    return code;
  }

  Future<bool> joinRoom({
    required String code,
    required String nickname,
  }) async {
    final normalized = code.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (normalized.length < 4) {
      _error = 'Kode ruangan minimal 4–6 karakter.';
      notifyListeners();
      return false;
    }
    final cleanName = nickname.trim().isEmpty ? 'Nakama' : nickname.trim();
    return _connectToRoom(code: normalized, nickname: cleanName, asHost: false);
  }

  Future<bool> _connectToRoom({
    required String code,
    required String nickname,
    required bool asHost,
  }) async {
    await leaveRoom(silent: true);

    _isConnecting = true;
    _error = null;
    _roomCode = code;
    _nickname = nickname;
    _isHost = asHost;
    _members
      ..clear()
      ..add(nickname);
    _messages.clear();
    notifyListeners();

    try {
      final client = http.Client();
      _streamClient = client;
      final uri = Uri.parse('$_basePubSubUrl/${_topicFor(code)}/json?since=20m');
      final req = http.Request('GET', uri);
      final res = await client.send(req).timeout(const Duration(seconds: 12));

      _streamSub = res.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            _handleIncomingLine,
            onError: (_) {},
            cancelOnError: false,
          );

      _isConnecting = false;
      _addSystemMessage(
        asHost
            ? 'Room $code dibuat. Bagikan kode ini ke temanmu untuk nonton bareng!'
            : 'Terhubung ke Room $code. Menunggu sinkronisasi video...',
      );
      notifyListeners();

      await _publishRaw({
        'type': 'join',
        'senderId': _clientId,
        'senderName': _nickname,
        'isHost': asHost,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });

      if (asHost) {
        await broadcastCurrentSnapshot(action: 'sync_state');
      }
      return true;
    } catch (e) {
      _isConnecting = false;
      _error = 'Gagal terhubung ke server Nonton Bareng. Periksa koneksi internet.';
      _roomCode = null;
      notifyListeners();
      return false;
    }
  }

  void _handleIncomingLine(String line) {
    if (line.trim().isEmpty) return;
    try {
      final outer = jsonDecode(line) as Map<String, dynamic>;
      if (outer['event'] != 'message') return;
      final rawMsg = outer['message']?.toString();
      if (rawMsg == null || rawMsg.isEmpty) return;

      final data = jsonDecode(rawMsg) as Map<String, dynamic>;
      final type = (data['type'] ?? '').toString();
      final senderId = (data['senderId'] ?? '').toString();
      final senderName = (data['senderName'] ?? 'Nakama').toString();

      if (senderName.isNotEmpty) {
        _members.add(senderName);
      }

      if (type == 'join') {
        if (senderId != _clientId) {
          _addSystemMessage('$senderName bergabung ke room.');
          // Host immediately pushes current anime + timestamp to newcomer!
          if (_isHost) {
            broadcastCurrentSnapshot(action: 'sync_state');
          }
        }
        notifyListeners();
        return;
      }

      if (type == 'leave') {
        _members.remove(senderName);
        if (senderId != _clientId) {
          _addSystemMessage('$senderName keluar dari room.');
        }
        notifyListeners();
        return;
      }

      if (type == 'chat') {
        final text = (data['text'] ?? '').toString().trim();
        if (text.isEmpty) return;
        // Avoid duplicating own optimistic chat if needed; here we render from stream or skip own
        if (senderId == _clientId) return;
        _messages.add(
          WatchPartyChatMessage(
            senderId: senderId,
            senderName: senderName,
            text: text,
            timestampMs: (data['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
          ),
        );
        if (_messages.length > 80) _messages.removeAt(0);
        notifyListeners();
        return;
      }

      if (type == 'reaction') {
        if (senderId == _clientId) return;
        final emoji = (data['emoji'] ?? '🔥').toString();
        _spawnReaction(emoji, senderName);
        return;
      }

      if (type == 'sync') {
        if (senderId == _clientId) return;
        final action = (data['action'] ?? 'sync_state').toString();
        final epNum = (data['episodeNumber'] ?? '1').toString();
        final posMs = (data['positionMs'] as num?)?.toInt() ?? 0;
        final playing = (data['isPlaying'] as bool?) ?? true;
        AnimeSeries? series;
        if (data['series'] is Map<String, dynamic>) {
          series = AnimeSeries.fromJson(data['series'] as Map<String, dynamic>);
        }

        final payload = WatchPartySyncPayload(
          action: action,
          series: series,
          episodeNumber: epNum,
          positionMs: posMs,
          isPlaying: playing,
          senderName: senderName,
        );
        _applyRemoteSyncSafely(payload);
      }
    } catch (_) {}
  }

  Future<void> _applyRemoteSyncSafely(WatchPartySyncPayload payload) async {
    if (onRemoteSync == null) return;
    _suppressOutgoingSync = true;
    try {
      await onRemoteSync!(payload);
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 650), () {
        _suppressOutgoingSync = false;
      });
    }
  }

  Future<void> broadcastCurrentSnapshot({String action = 'sync_state'}) async {
    if (!isInRoom || _suppressOutgoingSync) return;
    final snap = getLocalPlaybackSnapshot?.call();
    if (snap == null) return;
    await broadcastPlaybackSync(
      action: action,
      series: snap.series,
      episodeNumber: snap.episodeNumber,
      positionMs: snap.positionMs,
      isPlaying: snap.isPlaying,
    );
  }

  Future<void> broadcastPlaybackSync({
    required String action,
    required AnimeSeries? series,
    required String episodeNumber,
    required int positionMs,
    required bool isPlaying,
  }) async {
    if (!isInRoom || _suppressOutgoingSync) return;
    await _publishRaw({
      'type': 'sync',
      'action': action,
      'senderId': _clientId,
      'senderName': _nickname,
      'series': series?.toJson(),
      'episodeNumber': episodeNumber,
      'positionMs': positionMs,
      'isPlaying': isPlaying,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> sendChat(String text) async {
    final trimmed = text.trim();
    if (!isInRoom || trimmed.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _messages.add(
      WatchPartyChatMessage(
        senderId: _clientId,
        senderName: _nickname,
        text: trimmed,
        timestampMs: now,
      ),
    );
    if (_messages.length > 80) _messages.removeAt(0);
    notifyListeners();

    await _publishRaw({
      'type': 'chat',
      'senderId': _clientId,
      'senderName': _nickname,
      'text': trimmed,
      'ts': now,
    });
  }

  Future<void> sendReaction(String emoji) async {
    if (!isInRoom) return;
    _spawnReaction(emoji, _nickname);
    await _publishRaw({
      'type': 'reaction',
      'senderId': _clientId,
      'senderName': _nickname,
      'emoji': emoji,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  void _spawnReaction(String emoji, String senderName) {
    final id = '${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999)}';
    final reaction = WatchPartyReaction(id: id, emoji: emoji, senderName: senderName);
    _activeReactions.add(reaction);
    notifyListeners();
    Timer(const Duration(milliseconds: 2600), () {
      _activeReactions.removeWhere((r) => r.id == id);
      notifyListeners();
    });
  }

  void _addSystemMessage(String text) {
    _messages.add(
      WatchPartyChatMessage(
        senderId: 'system',
        senderName: 'System',
        text: text,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        isSystem: true,
      ),
    );
  }

  Future<void> _publishRaw(Map<String, dynamic> body) async {
    final code = _roomCode;
    if (code == null) return;
    try {
      await http
          .post(
            Uri.parse('$_basePubSubUrl/${_topicFor(code)}'),
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> leaveRoom({bool silent = false}) async {
    final oldCode = _roomCode;
    if (oldCode != null && !silent) {
      await _publishRaw({
        'type': 'leave',
        'senderId': _clientId,
        'senderName': _nickname,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
    }
    await _streamSub?.cancel();
    _streamSub = null;
    _streamClient?.close();
    _streamClient = null;
    _roomCode = null;
    _isHost = false;
    _isConnecting = false;
    _members.clear();
    _messages.clear();
    _activeReactions.clear();
    if (!silent) notifyListeners();
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _streamClient?.close();
    super.dispose();
  }
}
