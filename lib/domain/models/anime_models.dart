class AnimeGenre {
  const AnimeGenre({required this.name, required this.slug});

  final String name;
  final String slug;
}

class AnimeBanner {
  const AnimeBanner({
    required this.id,
    required this.title,
    required this.mediaUrl,
    required this.posterUrl,
    required this.seriesId,
    required this.link,
  });

  final int id;
  final String title;
  final String mediaUrl;
  final String posterUrl;
  final int seriesId;
  final String link;

  factory AnimeBanner.fromJson(Map<String, dynamic> json) {
    return AnimeBanner(
      id: _toInt(json['id']),
      title: (json['title'] ?? '').toString(),
      mediaUrl: (json['media_url'] ?? '').toString(),
      posterUrl: (json['poster_url'] ?? json['media_url'] ?? '').toString(),
      seriesId: _toInt(json['series_id']),
      link: (json['link'] ?? '').toString(),
    );
  }
}

class AnimeStreamSource {
  const AnimeStreamSource({
    required this.providerId,
    required this.resolution,
    required this.url,
    this.size,
  });

  final int providerId;
  final String resolution;
  final String url;
  final String? size;

  factory AnimeStreamSource.fromJson(Map<String, dynamic> json, String fallbackReso) {
    return AnimeStreamSource(
      providerId: _toInt(json['provide']),
      resolution: (json['reso'] ?? fallbackReso).toString(),
      url: (json['data'] ?? '').toString(),
      size: json['size']?.toString(),
    );
  }

  String get serverLabel {
    final lower = url.toLowerCase();
    if (lower.contains('animekita')) return 'AnimeKita Fast';
    if (lower.contains('pixeldrain')) return 'PixelDrain';
    if (lower.contains('blogger') || lower.contains('googlevideo')) return 'Google Stream';
    return 'Server #$providerId';
  }
}

class AnimeStreamQuality {
  const AnimeStreamQuality({
    required this.resolution,
    required this.sources,
  });

  final String resolution;
  final List<AnimeStreamSource> sources;

  factory AnimeStreamQuality.fromJson(Map<String, dynamic> json) {
    final reso = (json['reso'] ?? 'Auto').toString();
    final rawList = json['video_data'] as List<dynamic>? ?? const [];
    final sources = rawList
        .whereType<Map<String, dynamic>>()
        .map((e) => AnimeStreamSource.fromJson(e, reso))
        .where((s) => s.url.isNotEmpty)
        .toList();
    return AnimeStreamQuality(resolution: reso, sources: sources);
  }
}

class AnimeEpisode {
  const AnimeEpisode({
    required this.id,
    required this.seriesId,
    required this.episode,
    required this.indexEps,
    required this.url,
    required this.thumbnail,
    required this.views,
    this.title,
    this.streams = const [],
  });

  final int id;
  final int seriesId;
  final String episode;
  final int indexEps;
  final String url;
  final String thumbnail;
  final int views;
  final String? title;
  final List<AnimeStreamQuality> streams;

  String get unlockKey => '$seriesId:$episode';

  factory AnimeEpisode.fromJson(Map<String, dynamic> json) {
    final rawStreams = json['stream'] as List<dynamic>? ?? const [];
    final parsedStreams = rawStreams
        .whereType<Map<String, dynamic>>()
        .map(AnimeStreamQuality.fromJson)
        .where((q) => q.sources.isNotEmpty)
        .toList();

    return AnimeEpisode(
      id: _toInt(json['id']),
      seriesId: _toInt(json['series_id']),
      episode: (json['episode'] ?? json['indexEps'] ?? '1').toString(),
      indexEps: _toInt(json['indexEps'], fallback: _toInt(json['episode'], fallback: 1)),
      url: (json['url'] ?? '').toString(),
      thumbnail: (json['thumbnail'] ?? '').toString(),
      views: _toInt(json['views']),
      title: json['title']?.toString(),
      streams: parsedStreams,
    );
  }
}

class AnimeSeries {
  const AnimeSeries({
    required this.id,
    required this.slug,
    required this.title,
    required this.cover,
    required this.studio,
    required this.synopsis,
    required this.score,
    required this.type,
    required this.status,
    required this.releaseDate,
    required this.genres,
    required this.totalEpisode,
    required this.views,
    required this.watchers,
    this.episodes = const [],
  });

  final int id;
  final String slug;
  final String title;
  final String cover;
  final String studio;
  final String synopsis;
  final String score;
  final String type;
  final String status;
  final String releaseDate;
  final List<String> genres;
  final int totalEpisode;
  final int views;
  final int watchers;
  final List<AnimeEpisode> episodes;

  factory AnimeSeries.fromJson(Map<String, dynamic> json) {
    final rawGenres = json['genre'] as List<dynamic>? ?? const [];
    final rawEpisodes = json['episodes'] as List<dynamic>? ?? const [];

    return AnimeSeries(
      id: _toInt(json['id']),
      slug: (json['url'] ?? json['slug'] ?? '').toString(),
      title: (json['judul'] ?? json['title'] ?? 'Untitled Anime').toString(),
      cover: (json['cover'] ?? '').toString(),
      studio: (json['studio'] ?? 'Unknown Studio').toString(),
      synopsis: (json['sinopsis'] ?? 'Sinopsis belum tersedia.').toString(),
      score: (json['score'] ?? '-').toString(),
      type: (json['type'] ?? 'TV').toString(),
      status: (json['status'] ?? 'Ongoing').toString(),
      releaseDate: (json['rilis'] ?? '-').toString(),
      genres: rawGenres.map((e) => e.toString()).where((e) => e.isNotEmpty).toList(),
      totalEpisode: _toInt(json['total_episode']),
      views: _toInt(json['views']),
      watchers: _toInt(json['watchers']),
      episodes: rawEpisodes
          .whereType<Map<String, dynamic>>()
          .map(AnimeEpisode.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': slug,
        'judul': title,
        'cover': cover,
        'studio': studio,
        'sinopsis': synopsis,
        'score': score,
        'type': type,
        'status': status,
        'rilis': releaseDate,
        'genre': genres,
        'total_episode': totalEpisode,
        'views': views,
        'watchers': watchers,
      };
}

class AnimeHomeData {
  const AnimeHomeData({
    required this.trending,
    required this.ongoing,
    required this.movies,
    required this.recommendations,
    required this.banners,
  });

  final List<AnimeSeries> trending;
  final List<AnimeSeries> ongoing;
  final List<AnimeSeries> movies;
  final List<AnimeSeries> recommendations;
  final List<AnimeBanner> banners;
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}
