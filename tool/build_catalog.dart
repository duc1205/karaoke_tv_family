// Builds the song catalog the TVs download.
//
//   dart run tool/build_catalog.dart              # add new lines from catalog/sources, find videos
//   dart run tool/build_catalog.dart --recheck    # also re-verify every existing video, replace dead ones
//   dart run tool/build_catalog.dart --discover   # also add the newest karaoke uploads from YouTube
//   dart run tool/build_catalog.dart --no-resolve # only assign codes, no YouTube lookups
//   dart run tool/build_catalog.dart --max-search=60  # cap YouTube searches this run
//
// Set YOUTUBE_API_KEY to search with the official Data API (embeddable videos
// only). A search costs 100 of the free 10,000 daily quota units, so with a
// key the tool stops after 60 searches by default; the rest of the songs get
// their video in the next daily runs (songs never tried go first). Without it the key-less search is used; YouTube rate-limits that
// after a few dozen quick searches, so the tool slows down, stops early when
// blocked and saves what it has: songs without a video are filled in by the
// next run, and the app finds a video itself when someone sings them.
//
// Sources: catalog/sources/*.txt, one song per line: "Tên bài | Ca sĩ".
// The first line "# genre: Bolero" sets the genre of the file.
// Output: catalog/songs.json + catalog/manifest.json (served from GitHub raw)
// and a copy in assets/catalog/songs.json (bundled in the APK).
//
// Codes are permanent: a song keeps its code across rebuilds, new songs get
// the next free number, so codes printed in a family song book stay valid.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:karaoke_tv/utils/vn_text.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

const firstCode = 10001;
final today = DateTime.now().toIso8601String().substring(0, 10);

Future<void> main(List<String> args) async {
  final recheck = args.contains('--recheck');
  final discover = args.contains('--discover');
  final resolve = !args.contains('--no-resolve');
  final apiKey = Platform.environment['YOUTUBE_API_KEY'] ?? '';
  final maxArg = args.where((a) => a.startsWith('--max-search=')).firstOrNull;
  var searchesLeft = maxArg != null ? int.parse(maxArg.split('=')[1]) : (apiKey.isEmpty ? 1 << 30 : 60);
  final yt = YoutubeExplode();
  final search = Searcher(yt, apiKey);

  final songsFile = File('catalog/songs.json');
  final old = songsFile.existsSync()
      ? jsonDecode(songsFile.readAsStringSync()) as Map<String, dynamic>
      : <String, dynamic>{'version': 0, 'songs': []};
  final songs = (old['songs'] as List).cast<Map<String, dynamic>>().map((e) => {...e}).toList();
  final before = jsonEncode(songs);

  String keyOf(String title, String artist) => '${normalizeVn(title)}|${normalizeVn(artist)}';
  final byKey = {for (final s in songs) keyOf(s['title'] as String, s['artist'] as String? ?? ''): s};
  final titles = {for (final s in songs) normalizeVn(s['title'] as String)};
  var nextCode = songs.fold<int>(firstCode - 1, (m, s) => int.parse('${s['code']}') > m ? int.parse('${s['code']}') : m) + 1;

  void addSong(String title, String artist, String genre, {String? videoId}) {
    final k = keyOf(title, artist);
    if (byKey.containsKey(k)) return;
    final s = <String, dynamic>{
      'code': '${nextCode++}',
      'title': title,
      'artist': artist,
      'videoId': ?videoId,
      if (genre.isNotEmpty) 'genre': genre,
      'addedAt': today,
    };
    songs.add(s);
    byKey[k] = s;
    titles.add(normalizeVn(title));
    stdout.writeln('+ ${s['code']} $title — $artist');
  }

  // 1. Curated lists.
  final sourceDir = Directory('catalog/sources');
  final files = sourceDir.listSync().whereType<File>().where((f) => f.path.endsWith('.txt')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    var genre = '';
    for (final raw in f.readAsLinesSync()) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) {
        final m = RegExp(r'^#\s*genre:\s*(.+)$').firstMatch(line);
        if (m != null) genre = m.group(1)!.trim();
        continue;
      }
      final parts = line.split('|').map((p) => p.trim()).toList();
      addSong(parts[0], parts.length > 1 ? parts[1] : '', genre);
    }
  }

  // 2. Newest karaoke uploads.
  if (discover && resolve) {
    final year = DateTime.now().year;
    for (final q in ['karaoke beat mới nhất $year', 'karaoke nhạc trẻ mới nhất $year', 'karaoke tone nữ mới $year']) {
      if (searchesLeft <= 0) break;
      searchesLeft--;
      final List<Hit> res;
      try {
        res = await search(q);
      } catch (e) {
        stderr.writeln('discover "$q" lỗi: ${short(e)}');
        break;
      }
      for (final v in res.take(15)) {
        final parsed = parseKaraokeTitle(v.title);
        if (parsed == null || titles.contains(normalizeVn(parsed.$1))) continue;
        if (v.duration != null && (v.duration!.inSeconds < 100 || v.duration!.inMinutes > 9)) continue;
        if (!await embeddable(v.id)) continue;
        addSong(parsed.$1, parsed.$2, 'Mới', videoId: v.id);
      }
      await Future<void>.delayed(const Duration(seconds: 3));
    }
  }

  // 3. Find / verify videos.
  var resolved = 0, failed = 0, errorsInRow = 0, waiting = 0;
  // Songs never searched first, then dead videos / old misses.
  final order = [...songs]..sort((a, b) {
      int rank(Map<String, dynamic> s) => s['videoId'] == null && s['noMatch'] == null ? 0 : 1;
      return rank(a).compareTo(rank(b));
    });
  for (final s in order) {
    if (!resolve) break;
    if (errorsInRow >= 3) {
      stderr.writeln('YouTube đang chặn tạm (rate limit). Dừng, lần chạy sau sẽ tìm tiếp.');
      break;
    }
    final id = s['videoId'] as String?;
    if (id != null && !recheck) continue;
    // A song with no match is retried after a week (new uploads appear).
    final noMatch = DateTime.tryParse('${s['noMatch'] ?? ''}');
    if (id == null && noMatch != null && !recheck && DateTime.now().difference(noMatch).inDays < 7) continue;
    if (id != null && await embeddable(id)) continue;
    if (searchesLeft <= 0) {
      waiting++;
      continue;
    }
    searchesLeft--;
    final title = s['title'] as String, artist = s['artist'] as String? ?? '';
    try {
      final best = await findKaraoke(search, title, artist);
      errorsInRow = 0;
      if (best != null) {
        s['videoId'] = best;
        s.remove('noMatch');
        resolved++;
        stdout.writeln('  ${s['code']} $title → $best');
      } else {
        s.remove('videoId'); // the app will search at play time
        s['noMatch'] = today; // don't retry every run
        failed++;
        stdout.writeln('  ${s['code']} $title → (không tìm được, app sẽ tự tìm khi hát)');
      }
    } catch (e) {
      failed++;
      errorsInRow++;
      stderr.writeln('  ${s['code']} $title → lỗi: ${short(e)}');
    }
    await Future<void>.delayed(Duration(milliseconds: apiKey.isEmpty ? 2500 : 200));
  }
  yt.close();

  songs.sort((a, b) => '${a['code']}'.compareTo('${b['code']}'));
  if (jsonEncode(songs) == before) {
    stdout.writeln('Không có thay đổi (${songs.length} bài).');
    return;
  }
  final version = (old['version'] as int? ?? 0) + 1;
  final out = const JsonEncoder.withIndent(' ').convert({
    'version': version,
    'updatedAt': today,
    'songs': songs,
  });
  songsFile.writeAsStringSync('$out\n');
  File('assets/catalog/songs.json').writeAsStringSync('$out\n');
  File('catalog/manifest.json').writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({
        'version': version,
        'updatedAt': today,
        'count': songs.length,
        'songs': 'songs.json',
      })}\n');
  stdout.writeln('Xong: v$version, ${songs.length} bài, tìm được $resolved video, $failed bài để app tự tìm'
      '${waiting > 0 ? ', $waiting bài chờ lần chạy sau (hết lượt tìm hôm nay)' : ''}.');
}

/// Picks the best embeddable karaoke upload for a song.
Future<String?> findKaraoke(Searcher search, String title, String artist) async {
  final want = tokens(title);
  final res = await search('$title $artist karaoke');
  final scored = <(int, String)>[];
  for (final v in res.take(12)) {
    final d = v.duration;
    if (d != null && (d.inSeconds < 90 || d.inMinutes > 12)) continue;
    final t = normalizeVn(v.title);
    final hits = want.where(t.contains).length;
    if (hits < (want.length * 0.7).ceil()) continue; // must really be this song
    var score = hits * 10;
    if (t.contains('karaoke')) score += 30;
    if (t.contains('beat') || t.contains('tone')) score += 10;
    if (t.contains('live') || t.contains('remix') || t.contains('cover') && !t.contains('karaoke')) score -= 15;
    if (t.contains('mv') || t.contains('official') && !t.contains('karaoke')) score -= 30;
    scored.add((score, v.id));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  for (final c in scored.take(4)) {
    if (await embeddable(c.$2)) return c.$2;
  }
  return null;
}

/// oEmbed answers 401 for videos whose owner disabled embedding, 404 for
/// deleted/private ones — exactly the ones the in-app player can't play.
Future<bool> embeddable(String id) async {
  final uri = Uri.parse('https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=$id');
  try {
    final r = await http.get(uri).timeout(const Duration(seconds: 10));
    return r.statusCode == 200;
  } catch (_) {
    return false;
  }
}

/// "Karaoke Nơi Này Có Anh - Sơn Tùng M-TP | Beat Chuẩn" → ("Nơi Này Có Anh", "Sơn Tùng M-TP")
(String, String)? parseKaraokeTitle(String raw) {
  var s = raw.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)|【[^】]*】'), ' ');
  final segments = s.split(RegExp(r'[|｜]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  if (segments.isEmpty) return null;
  // The segment that mentions karaoke usually holds "title - artist".
  s = segments.firstWhere((e) => normalizeVn(e).contains('karaoke'), orElse: () => segments.first);
  s = s.replaceAll(RegExp(r'karaoke|beat( chuẩn| gốc)?|tone (nam|nữ)|song ca|nhạc sống|hd|4k|mới nhất|\d{4}', caseSensitive: false), ' ');
  final parts = s.split(RegExp(r'\s[-–—]\s')).map((e) => e.replaceAll(RegExp(r'\s+'), ' ').trim()).where((e) => e.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  final title = parts.first;
  if (title.length < 2 || title.length > 60) return null;
  return (title, parts.length > 1 ? parts[1] : '');
}

class Hit {
  Hit(this.id, this.title, this.duration);
  final String id;
  final String title;
  final Duration? duration;
}

/// Data API when a key is set, otherwise youtube_explode_dart.
class Searcher {
  Searcher(this.yt, this.apiKey);
  final YoutubeExplode yt;
  final String apiKey;

  Future<List<Hit>> call(String q) async {
    if (apiKey.isEmpty) {
      final res = await yt.search.search(q, filter: TypeFilters.video);
      return res.where((v) => !v.isLive).map((v) => Hit(v.id.value, v.title, v.duration)).toList();
    }
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'videoEmbeddable': 'true',
      'maxResults': '12',
      'regionCode': 'VN',
      'q': q,
      'key': apiKey,
    });
    final r = await http.get(uri);
    if (r.statusCode != 200) throw Exception('API ${r.statusCode}');
    return ((jsonDecode(r.body)['items'] as List).cast<Map<String, dynamic>>())
        .map((i) => Hit(i['id']['videoId'] as String, i['snippet']['title'] as String, null))
        .toList();
  }
}

String short(Object e) {
  final s = '$e';
  return s.contains('google_abuse') ? 'bị YouTube chặn tạm (captcha)' : (s.length > 120 ? s.substring(0, 120) : s);
}
