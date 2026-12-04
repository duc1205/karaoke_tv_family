import '../utils/vn_text.dart';

/// A song in the curated catalog ("danh sách bài hát" like a karaoke shop).
class Song {
  Song({
    required this.code,
    required this.title,
    required this.artist,
    this.videoId,
    this.genre = '',
    this.addedAt = '',
  })  : searchKey = normalizeVn('$code $title $artist $genre'),
        initials = initialsOf(title),
        sortKey = normalizeVn(title),
        artists = splitArtists(artist);

  /// Short numeric code typed on the remote (e.g. "10025").
  final String code;
  final String title;
  final String artist;

  /// YouTube video id of a karaoke version. When null, the app searches
  /// YouTube for "title artist karaoke" at play time.
  final String? videoId;
  final String genre;

  /// yyyy-MM-dd the song entered the catalog; drives the "Bài mới" tab.
  final String addedAt;

  /// Diacritic-free text used for searching.
  final String searchKey;

  /// First letters of the title words ("nnca"), for the shop-style search.
  final String initials;

  /// Title without diacritics, for A→Z order ("Đắp Mộ…" sorts as "dap mo…").
  final String sortKey;

  /// Individual singers of [artist] ("A & B" -> [A, B]).
  final List<String> artists;

  factory Song.fromJson(Map<String, dynamic> j) => Song(
        code: '${j['code']}',
        title: j['title'] as String? ?? '',
        artist: j['artist'] as String? ?? '',
        videoId: (j['videoId'] as String?)?.trim().isEmpty ?? true ? null : j['videoId'] as String,
        genre: j['genre'] as String? ?? '',
        addedAt: j['addedAt'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'title': title,
        'artist': artist,
        if (videoId != null) 'videoId': videoId,
        if (genre.isNotEmpty) 'genre': genre,
        if (addedAt.isNotEmpty) 'addedAt': addedAt,
      };
}

/// A YouTube search hit.
class VideoHit {
  const VideoHit({
    required this.videoId,
    required this.title,
    required this.channel,
    this.duration,
  });

  final String videoId;
  final String title;
  final String channel;
  final Duration? duration;

  String get thumbnail => 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';

  Map<String, dynamic> toJson() => {
        'videoId': videoId,
        'title': title,
        'channel': channel,
        'duration': duration?.inSeconds,
        'thumbnail': thumbnail,
      };
}

/// An entry in the singing queue ("hàng chờ").
class QueueItem {
  QueueItem({
    String? id,
    required this.title,
    this.artist = '',
    this.videoId,
    this.code,
    this.addedBy = 'TV',
  }) : id = id ?? '${DateTime.now().microsecondsSinceEpoch}${_seq++}';

  static int _seq = 0;

  final String id;
  final String title;
  final String artist;
  String? videoId;
  final String? code;
  final String addedBy;

  /// Stable identity for favorites/history.
  String get key => code != null ? 'c:$code' : 'v:$videoId';

  String? get thumbnail => videoId == null ? null : 'https://i.ytimg.com/vi/$videoId/mqdefault.jpg';

  factory QueueItem.fromSong(Song s, {String addedBy = 'TV'}) => QueueItem(
        title: s.title,
        artist: s.artist,
        videoId: s.videoId,
        code: s.code,
        addedBy: addedBy,
      );

  factory QueueItem.fromHit(VideoHit h, {String addedBy = 'TV'}) => QueueItem(
        title: h.title,
        artist: h.channel,
        videoId: h.videoId,
        addedBy: addedBy,
      );

  factory QueueItem.fromJson(Map<String, dynamic> j) => QueueItem(
        id: j['id'] as String?,
        title: j['title'] as String? ?? '',
        artist: j['artist'] as String? ?? '',
        videoId: j['videoId'] as String?,
        code: j['code'] as String?,
        addedBy: j['addedBy'] as String? ?? 'TV',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'videoId': videoId,
        'code': code,
        'addedBy': addedBy,
        'thumbnail': thumbnail,
      };
}
