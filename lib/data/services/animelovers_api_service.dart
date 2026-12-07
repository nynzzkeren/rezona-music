import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/anime_models.dart';
import 'animelovers_crypto.dart';

class AnimeloversApiException implements Exception {
  AnimeloversApiException(this.message, {this.statusCode, this.code});

  final String message;
  final int? statusCode;
  final String? code;

  @override
  String toString() => 'AnimeloversApiException($statusCode, $code): $message';
}

class _EncryptedSession {
  const _EncryptedSession({
    required this.sessionId,
    required this.passphrase,
    required this.expiresAtMs,
  });

  final String sessionId;
  final String passphrase;
  final int expiresAtMs;

  bool get isValid =>
      expiresAtMs - DateTime.now().millisecondsSinceEpoch > 120000;
}

/// Complete Dart API client for AnimeLovers V3 (`https://api.animeverse.id/api/v1`)
/// ported directly from the official gist `animelovers.mjs`.
class AnimeloversApiService {
  AnimeloversApiService({
    http.Client? httpClient,
    this.baseUrl = 'https://api.animeverse.id/api/v1',
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;
  final String baseUrl;
  _EncryptedSession? _session;
  Future<_EncryptedSession>? _handshakeInFlight;

  static const List<AnimeGenre> genresList = [
    AnimeGenre(name: 'Action', slug: 'action/'),
    AnimeGenre(name: 'Adventure', slug: 'adventure/'),
    AnimeGenre(name: 'Comedy', slug: 'comedy/'),
    AnimeGenre(name: 'Demons', slug: 'demons/'),
    AnimeGenre(name: 'Drama', slug: 'drama/'),
    AnimeGenre(name: 'Fantasy', slug: 'fantasy/'),
    AnimeGenre(name: 'Game', slug: 'game/'),
    AnimeGenre(name: 'Historical', slug: 'historical/'),
    AnimeGenre(name: 'Horror', slug: 'horror/'),
    AnimeGenre(name: 'Isekai', slug: 'isekai/'),
    AnimeGenre(name: 'Magic', slug: 'magic/'),
    AnimeGenre(name: 'Martial Arts', slug: 'martial-arts/'),
    AnimeGenre(name: 'Mecha', slug: 'mecha/'),
    AnimeGenre(name: 'Military', slug: 'military/'),
    AnimeGenre(name: 'Music', slug: 'music/'),
    AnimeGenre(name: 'Mystery', slug: 'mystery/'),
    AnimeGenre(name: 'Psychological', slug: 'psychological/'),
    AnimeGenre(name: 'Reincarnation', slug: 'reincarnation/'),
    AnimeGenre(name: 'Romance', slug: 'romance/'),
    AnimeGenre(name: 'Samurai', slug: 'samurai/'),
    AnimeGenre(name: 'School', slug: 'school/'),
    AnimeGenre(name: 'Sci-Fi', slug: 'sci-fi/'),
    AnimeGenre(name: 'Seinen', slug: 'seinen/'),
    AnimeGenre(name: 'Shoujo', slug: 'shoujo/'),
    AnimeGenre(name: 'Shounen', slug: 'shounen/'),
    AnimeGenre(name: 'Slice of Life', slug: 'slice-of-life/'),
    AnimeGenre(name: 'Sports', slug: 'sports/'),
    AnimeGenre(name: 'Super Power', slug: 'super-power/'),
    AnimeGenre(name: 'Supernatural', slug: 'supernatural/'),
    AnimeGenre(name: 'Suspense', slug: 'suspense/'),
    AnimeGenre(name: 'Thriller', slug: 'thriller/'),
    AnimeGenre(name: 'Vampire', slug: 'vampire/'),
  ];

  void resetSession() {
    _session = null;
  }

  Future<_EncryptedSession> _getSession() async {
    final current = _session;
    if (current != null && current.isValid) return current;
    final inFlight = _handshakeInFlight;
    if (inFlight != null) return inFlight;

    final future = _createSession();
    _handshakeInFlight = future;
    try {
      final created = await future;
      _session = created;
      return created;
    } finally {
      _handshakeInFlight = null;
    }
  }

  Future<_EncryptedSession> _createSession() async {
    final keyPair = await AnimeloversCrypto.generateX25519KeyPair();
    final pubKey = await keyPair.extractPublicKey();
    final clientPubBytes = pubKey.bytes;

    final bodyPayload = AnimeloversCrypto.encrypt(
      AnimeloversCrypto.v2Passphrase,
      jsonEncode({'client_public_key': base64Encode(clientPubBytes)}),
    );

    final response = await _http
        .post(
          Uri.parse('$baseUrl/auth/handshake'),
          headers: const {
            'X-Enc-Ver': '2',
            'Content-Type': 'application/json',
          },
          body: bodyPayload,
        )
        .timeout(const Duration(seconds: 15));

    final plain = AnimeloversCrypto.decrypt(AnimeloversCrypto.v2Passphrase, response.body);
    final decoded = plain != null ? jsonDecode(plain) as Map<String, dynamic> : null;
    if (decoded == null || decoded['success'] != true) {
      throw AnimeloversApiException(
        'Handshake sesi gagal',
        statusCode: response.statusCode,
      );
    }

    final data = decoded['data'] as Map<String, dynamic>;
    final sessionId = data['session_id'].toString();
    final serverPubBytes = base64Decode(data['server_public_key'].toString());
    final expiresAtSec = (data['expires_at'] as num).toInt();

    final sessionPassphrase = await AnimeloversCrypto.deriveSessionPassphrase(
      clientKeyPair: keyPair,
      clientPublicBytes: clientPubBytes,
      serverPublicBytes: serverPubBytes,
    );

    return _EncryptedSession(
      sessionId: sessionId,
      passphrase: sessionPassphrase,
      expiresAtMs: expiresAtSec * 1000,
    );
  }

  Future<({int statusCode, Map<String, dynamic>? data})> _requestEncrypted(
    _EncryptedSession sess,
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final uri = Uri.parse('$baseUrl$path');
    final headers = <String, String>{
      'X-Enc-Ver': '3',
      'X-Enc-Session': sess.sessionId,
    };

    String? encryptedBody;
    if (body != null) {
      headers['Content-Type'] = 'application/json';
      encryptedBody = AnimeloversCrypto.encrypt(sess.passphrase, jsonEncode(body));
    }

    final http.Response res;
    if (method == 'POST') {
      res = await _http
          .post(uri, headers: headers, body: encryptedBody)
          .timeout(const Duration(seconds: 18));
    } else {
      res = await _http.get(uri, headers: headers).timeout(const Duration(seconds: 18));
    }

    final plain = AnimeloversCrypto.decrypt(sess.passphrase, res.body);
    Map<String, dynamic>? parsed;
    try {
      final dynamic raw = jsonDecode(plain ?? res.body);
      if (raw is Map<String, dynamic>) parsed = raw;
    } catch (_) {
      parsed = null;
    }

    return (statusCode: res.statusCode, data: parsed);
  }

  Future<dynamic> request(String method, String path, {Map<String, dynamic>? body}) async {
    var sess = await _getSession();
    var res = await _requestEncrypted(sess, method, path, body: body);

    final errCode = (res.data?['error'] as Map<String, dynamic>?)?['code'];
    if (res.statusCode == 428 || errCode == 'ENC_SESSION_REQUIRED') {
      _session = null;
      sess = await _getSession();
      res = await _requestEncrypted(sess, method, path, body: body);
    }

    final data = res.data;
    if (data == null) {
      throw AnimeloversApiException(
        'Respons kosong atau gagal didekripsi',
        statusCode: res.statusCode,
      );
    }
    if (data['success'] == false) {
      final errObj = data['error'] as Map<String, dynamic>?;
      throw AnimeloversApiException(
        (errObj?['message'] ?? data['message'] ?? 'Permintaan gagal').toString(),
        statusCode: res.statusCode,
        code: errObj?['code']?.toString(),
      );
    }
    return data['data'];
  }

  String _buildQuery(Map<String, dynamic> params) {
    final entries = params.entries
        .where((e) => e.value != null && e.value.toString().isNotEmpty)
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
        .toList();
    return entries.isEmpty ? '' : '?${entries.join('&')}';
  }

  List<AnimeSeries> _parseSeriesList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().map(AnimeSeries.fromJson).toList();
  }

  Future<List<AnimeSeries>> trending({int page = 1, int limit = 15}) async {
    final data = await request('GET', '/series/trending${_buildQuery({'page': page, 'limit': limit})}');
    return _parseSeriesList(data);
  }

  Future<List<AnimeSeries>> ongoing({int page = 1, int limit = 15}) async {
    final data = await request('GET', '/series/ongoing${_buildQuery({'page': page, 'limit': limit})}');
    return _parseSeriesList(data);
  }

  Future<List<AnimeSeries>> movies({int page = 1, int limit = 15}) async {
    final data = await request('GET', '/series/movie${_buildQuery({'page': page, 'limit': limit})}');
    return _parseSeriesList(data);
  }

  Future<List<AnimeSeries>> recommendations({int page = 1, int limit = 15}) async {
    final data = await request('GET', '/series/recommendation${_buildQuery({'page': page, 'limit': limit})}');
    return _parseSeriesList(data);
  }

  Future<List<AnimeBanner>> banners() async {
    final data = await request('GET', '/home-banners');
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(AnimeBanner.fromJson).toList();
  }

  Future<AnimeHomeData> home({int limit = 14}) async {
    final results = await Future.wait([
      trending(limit: limit),
      ongoing(limit: limit),
      movies(limit: limit),
      recommendations(limit: limit),
      banners(),
    ]);
    return AnimeHomeData(
      trending: results[0] as List<AnimeSeries>,
      ongoing: results[1] as List<AnimeSeries>,
      movies: results[2] as List<AnimeSeries>,
      recommendations: results[3] as List<AnimeSeries>,
      banners: results[4] as List<AnimeBanner>,
    );
  }

  Future<List<AnimeSeries>> search(
    String keyword, {
    String? genre,
    String? type,
    String? status,
    int page = 1,
    int limit = 24,
  }) async {
    final query = _buildQuery({
      if (keyword.trim().isNotEmpty) 'search': keyword.trim(),
      if (genre != null && genre.isNotEmpty) 'genre': genre,
      if (type != null && type.isNotEmpty) 'type': type,
      if (status != null && status.isNotEmpty) 'status': status,
      'page': page,
      'limit': limit,
    });
    final data = await request('GET', '/series$query');
    return _parseSeriesList(data);
  }

  Future<AnimeSeries> detail(String idOrSlug) async {
    final cleaned = Uri.encodeComponent(idOrSlug.trim().replaceAll(RegExp(r'/+$'), ''));
    final data = await request('GET', '/series/$cleaned');
    if (data is! Map<String, dynamic>) {
      throw AnimeloversApiException('Detail anime tidak ditemukan');
    }
    return AnimeSeries.fromJson(data);
  }

  Future<List<AnimeEpisode>> episodes(int seriesId) async {
    final data = await request('GET', '/episodes${_buildQuery({'series_id': seriesId})}');
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().map(AnimeEpisode.fromJson).toList();
  }

  Future<AnimeEpisode> stream(int seriesId, String episodeNumber) async {
    final all = await episodes(seriesId);
    final withStream = all.where((e) => e.streams.isNotEmpty).toList();
    final found = withStream.cast<AnimeEpisode?>().firstWhere(
          (e) => e != null && (e.episode == episodeNumber || e.indexEps.toString() == episodeNumber),
          orElse: () => null,
        );
    if (found == null) {
      throw AnimeloversApiException('Episode $episodeNumber belum memiliki link video');
    }
    return found;
  }

  void dispose() {
    _http.close();
  }
}
