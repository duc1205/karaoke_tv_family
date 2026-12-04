import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/song.dart';
import '../utils/vn_text.dart';
import 'settings.dart';

/// The curated song list. Ships with a bundled copy (assets/catalog) and
/// downloads newer versions from [Settings.catalogUrl]:
///
///   manifest.json  {"version": 7, "updatedAt": "...", "count": 812, "songs": "songs.json"}
///   songs.json     {"version": 7, "songs": [ {code,title,artist,videoId,genre,addedAt}, ... ]}
class CatalogService extends ChangeNotifier {
  CatalogService(this._settings);

  final Settings _settings;

  List<Song> _songs = const [];
  Map<String, Song> _byCode = const {};
  List<(String, int)> _artists = const [];
  int version = 0;
  String updatedAt = '';
  DateTime? lastCheck;
  String? lastError;
  bool checking = false;

  List<Song> get songs => _songs;
  Song? byCode(String code) => _byCode[code.trim()];

  List<String> get allGenres {
    final set = <String>{};
    for (final s in _songs) {
      if (s.genre.isNotEmpty) set.add(s.genre);
    }
    return set.toList()..sort();
  }

  /// Every singer with their number of songs, most songs first.
  List<(String, int)> get artists => _artists;

  /// Singers whose name contains [query] (no diacritics needed).
  List<(String, int)> searchArtists(String query) {
    final q = tokens(query);
    if (q.isEmpty) return _artists;
    return _artists.where((a) {
      final n = normalizeVn(a.$1);
      return q.every(n.contains) || initialsOf(a.$1).startsWith(q.join());
    }).toList();
  }

  Future<File> _cacheFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/catalog_songs.json');
  }

  /// Loads the newest of (bundled asset, downloaded cache).
  Future<void> load() async {
    final bundled = jsonDecode(await rootBundle.loadString('assets/catalog/songs.json'))
        as Map<String, dynamic>;
    var data = bundled;
    try {
      final f = await _cacheFile();
      if (await f.exists()) {
        final cached = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        if ((cached['version'] as int? ?? 0) > (bundled['version'] as int? ?? 0)) {
          data = cached;
        }
      }
    } catch (e) {
      debugPrint('Ignoring broken catalog cache: $e');
    }
    _apply(data);
  }

  @visibleForTesting
  void applyForTest(Map<String, dynamic> data) => _apply(data);

  void _apply(Map<String, dynamic> data) {
    final list = (data['songs'] as List)
        .cast<Map<String, dynamic>>()
        .map(Song.fromJson)
        .where((s) => s.title.isNotEmpty)
        .toList()
      // A→Z by title (no diacritics), then by code for equal titles.
      ..sort((a, b) {
        final c = a.sortKey.compareTo(b.sortKey);
        return c != 0 ? c : a.code.compareTo(b.code);
      });
    _songs = list;
    _byCode = {for (final s in list) s.code: s};
    final counts = <String, int>{};
    final names = <String, String>{}; // normalized -> first spelling seen
    for (final s in list) {
      for (final a in s.artists) {
        final k = normalizeVn(a);
        // Labels, not singers: "Thiếu nhi" (= the genre), "Dân ca Nam Bộ", "Đồng dao".
        if (k == normalizeVn(s.genre) || k.startsWith('dan ca') || k == 'dong dao') continue;
        names.putIfAbsent(k, () => a);
        counts[k] = (counts[k] ?? 0) + 1;
      }
    }
    _artists = [for (final e in counts.entries) (names[e.key]!, e.value)]
      ..sort((a, b) => b.$2 != a.$2 ? b.$2.compareTo(a.$2) : normalizeVn(a.$1).compareTo(normalizeVn(b.$1)));
    version = data['version'] as int? ?? 0;
    updatedAt = data['updatedAt'] as String? ?? '';
    notifyListeners();
  }

  /// Downloads a newer catalog if the server has one. Returns how many songs
  /// were added (0 when already up to date).
  Future<int> checkForUpdate() async {
    if (checking) return 0;
    checking = true;
    lastError = null;
    notifyListeners();
    try {
      final manifestUri = Uri.parse(_settings.catalogUrl);
      final res = await http.get(manifestUri).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw Exception('manifest HTTP ${res.statusCode}');
      final manifest = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final remoteVersion = manifest['version'] as int? ?? 0;
      if (remoteVersion <= version) return 0;

      final songsUri = manifestUri.resolve(manifest['songs'] as String? ?? 'songs.json');
      final sres = await http.get(songsUri).timeout(const Duration(seconds: 30));
      if (sres.statusCode != 200) throw Exception('songs HTTP ${sres.statusCode}');
      final body = utf8.decode(sres.bodyBytes);
      final data = jsonDecode(body) as Map<String, dynamic>;
      if ((data['songs'] as List?)?.isEmpty ?? true) throw Exception('empty catalog');

      final before = _songs.length;
      _apply(data);
      await (await _cacheFile()).writeAsString(body);
      return (_songs.length - before).clamp(0, 1 << 30);
    } catch (e) {
      lastError = '$e';
      return 0;
    } finally {
      checking = false;
      lastCheck = DateTime.now();
      notifyListeners();
    }
  }

  /// Matches, in this order: a code prefix or all words of title/artist
  /// (without diacritics), then the first letters of the title like the song
  /// books in karaoke shops ("nnca" -> Nơi Này Có Anh).
  List<Song> search(String query, {String? genre, String? artist, int limit = 200}) {
    final q = tokens(query);
    final code = query.trim();
    final singer = artist == null || artist.isEmpty ? null : normalizeVn(artist);
    // One run of 2+ letters can be initials.
    final ini = q.length == 1 && RegExp(r'^[a-z]{2,}$').hasMatch(q.first) ? q.first : null;
    final words = <Song>[], exactIni = <Song>[], prefixIni = <Song>[];
    for (final s in _songs) {
      if (genre != null && genre.isNotEmpty && s.genre != genre) continue;
      if (singer != null && !s.artists.any((a) => normalizeVn(a) == singer)) continue;
      if (q.isEmpty || q.every(s.searchKey.contains) || s.code.startsWith(code)) {
        words.add(s);
      } else if (ini != null && s.initials.startsWith(ini)) {
        (s.initials == ini ? exactIni : prefixIni).add(s);
      }
    }
    // Typing a code (digits): show the codes in order.
    if (RegExp(r'^\d+$').hasMatch(code)) words.sort((a, b) => a.code.compareTo(b.code));
    return [...words, ...exactIni, ...prefixIni].take(limit).toList();
  }

  /// Newest songs first.
  List<Song> newest({int limit = 100}) {
    final list = [..._songs]..sort((a, b) {
        final c = b.addedAt.compareTo(a.addedAt);
        return c != 0 ? c : b.code.compareTo(a.code);
      });
    return list.take(limit).toList();
  }
}
