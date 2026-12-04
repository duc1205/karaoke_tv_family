// Builds the song catalog the TVs download.
//
//   dart run tool/build_catalog.dart              # add new lines from catalog/sources, find videos
//   dart run tool/build_catalog.dart --recheck    # also re-verify every existing video, replace dead ones
//   dart run tool/build_catalog.dart --harvest    # grow the list from YouTube karaoke uploads (needs API key)
//   dart run tool/build_catalog.dart --harvest=40 # ... using at most 40 searches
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
// The source files are the list: a line removed from them removes the song,
// and its code is never given to another song ("lastCode" in songs.json).
//
// Harvest: searches YouTube for the queries in catalog/harvest_queries.txt
// ("Genre | query"), a few each day in rotation, and cleans the video titles
// (lib/utils/karaoke_title.dart). A song is added only once at least two
// different channels uploaded it, which filters out spam titles; songs seen
// on one channel so far wait in catalog/candidates.json.

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:karaoke_tv/utils/karaoke_title.dart';
import 'package:karaoke_tv/utils/vn_text.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

const firstCode = 10001;
final today = DateTime.now().toIso8601String().substring(0, 10);

Future<void> main(List<String> args) async {
  final recheck = args.contains('--recheck');
  final harvestArg = args.where((a) => a == '--harvest' || a.startsWith('--harvest=') || a == '--discover').firstOrNull;
  final harvestBudget = harvestArg == null ? 0 : int.tryParse(harvestArg.split('=').last) ?? 30;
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
  // Codes of removed songs are never reused.
  final maxCode = songs.fold<int>(firstCode - 1, (m, s) => int.parse('${s['code']}') > m ? int.parse('${s['code']}') : m);
  var nextCode = (old['lastCode'] as int? ?? 0) > maxCode ? (old['lastCode'] as int) + 1 : maxCode + 1;
  final fromSources = <String>{};

  void addSong(String title, String artist, String genre, {String? videoId, bool harvested = false}) {
    final k = keyOf(title, artist);
    if (!harvested) fromSources.add(k);
    final existing = byKey[k];
    if (existing != null) {
      // A line moved to another file changes the genre.
      if (!harvested && genre.isNotEmpty && existing['genre'] != genre) existing['genre'] = genre;
      return;
    }
    final s = <String, dynamic>{
      'code': '${nextCode++}',
      'title': title,
      'artist': artist,
      'videoId': ?videoId,
      if (genre.isNotEmpty) 'genre': genre,
      'addedAt': today,
      if (harvested) 'src': 'yt',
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

  // Songs no longer in the source files (and not harvested) are removed.
  songs.removeWhere((x) {
    final gone = x['src'] != 'yt' && !fromSources.contains(keyOf(x['title'] as String, x['artist'] as String? ?? ''));
    if (gone) {
      byKey.remove(keyOf(x['title'] as String, x['artist'] as String? ?? ''));
      stdout.writeln('- ${x['code']} ${x['title']} (bỏ khỏi danh sách)');
    }
    return gone;
  });
  titles
    ..clear()
    ..addAll(songs.map((x) => normalizeVn(x['title'] as String)));

  // 2. Harvest songs from YouTube karaoke uploads.
  if (harvestBudget > 0 && resolve && apiKey.isEmpty) {
    stderr.writeln('--harvest cần YOUTUBE_API_KEY, bỏ qua.');
  } else if (harvestBudget > 0 && resolve) {
    await harvest(
      apiKey: apiKey,
      budget: harvestBudget,
      known: titles,
      add: (title, artist, genre, videoId) => addSong(title, artist, genre, videoId: videoId, harvested: true),
    );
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
  final lastCode = nextCode - 1;
  if (jsonEncode(songs) == before && lastCode == (old['lastCode'] as int? ?? lastCode)) {
    stdout.writeln('Không có thay đổi (${songs.length} bài).');
    return;
  }
  final version = (old['version'] as int? ?? 0) + 1;
  final out = const JsonEncoder.withIndent(' ').convert({
    'version': version,
    'updatedAt': today,
    'lastCode': lastCode,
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

// --------------------------------------------------------------- harvest

/// Searches the next [budget] queries of catalog/harvest_queries.txt and adds
/// songs seen on at least two channels. State: catalog/candidates.json.
Future<void> harvest({
  required String apiKey,
  required int budget,
  required Set<String> known,
  required void Function(String title, String artist, String genre, String videoId) add,
}) async {
  final queries = File('catalog/harvest_queries.txt')
      .readAsLinesSync()
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .map((l) {
    final p = l.split('|').map((e) => e.trim()).toList();
    return p.length > 1 ? (p[0], p[1]) : ('', p[0]);
  }).toList();
  if (queries.isEmpty) return;

  final stateFile = File('catalog/candidates.json');
  final state = stateFile.existsSync()
      ? jsonDecode(stateFile.readAsStringSync()) as Map<String, dynamic>
      : <String, dynamic>{'cursor': 0, 'items': <String, dynamic>{}};
  final items = (state['items'] as Map).cast<String, dynamic>();
  var cursor = (state['cursor'] as int? ?? 0) % queries.length;
  var added = 0;

  for (var n = 0; n < budget && n < queries.length; n++) {
    final (genre, q) = queries[cursor];
    cursor = (cursor + 1) % queries.length;
    final List<Map<String, dynamic>> found;
    try {
      found = await apiSearch(apiKey, q);
    } catch (e) {
      stderr.writeln('harvest "$q" lỗi: ${short(e)}');
      if ('$e'.contains('403')) break; // quota used up
      continue;
    }
    for (final v in found) {
      final d = v['duration'] as Duration?;
      if (d == null || d.inSeconds < 90 || d.inMinutes >= 10) continue;
      final parsed = cleanKaraokeTitle(v['title'] as String);
      if (parsed == null) continue;
      final (title, artist) = parsed;
      final key = normalizeVn(title);
      if (known.contains(key)) continue;
      final c = (items[key] as Map?)?.cast<String, dynamic>() ??
          {'title': title, 'genre': genre, 'channels': <String>[], 'artists': <String, dynamic>{}, 'seen': today};
      final channels = (c['channels'] as List).cast<String>().toSet()..add(v['channel'] as String);
      c['channels'] = channels.toList();
      if (artist.isNotEmpty) {
        final a = (c['artists'] as Map).cast<String, dynamic>();
        a[artist] = (a[artist] as int? ?? 0) + 1;
        c['artists'] = a;
      }
      // Prefer an upload that says "karaoke" in its title.
      final score = normalizeVn(v['title'] as String).contains('karaoke') ? 1 : 0;
      if (c['videoId'] == null || score > (c['score'] as int? ?? 0)) {
        c['videoId'] = v['id'];
        c['score'] = score;
      }
      if ((c['genre'] as String).isEmpty) c['genre'] = genre;
      items[key] = c;
      if (channels.length >= 2) {
        final artists = (c['artists'] as Map).cast<String, dynamic>().entries.toList()
          ..sort((a, b) => (b.value as int).compareTo(a.value as int));
        add(c['title'] as String, artists.isEmpty ? '' : artists.first.key, c['genre'] as String, c['videoId'] as String);
        known.add(key);
        items.remove(key);
        added++;
      }
    }
  }
  // Forget songs seen on a single channel 90 days ago.
  items.removeWhere((_, v) => DateTime.now().difference(DateTime.parse('${(v as Map)['seen']}')).inDays > 90);
  state['cursor'] = cursor;
  state['items'] = items;
  stateFile.writeAsStringSync(const JsonEncoder.withIndent(' ').convert(state));
  stdout.writeln('Harvest: +$added bài, ${items.length} bài đang chờ kênh thứ hai.');
}

/// One Data API search (100 quota units) + durations (1 unit).
Future<List<Map<String, dynamic>>> apiSearch(String apiKey, String q) async {
  final r = await http.get(Uri.https('www.googleapis.com', '/youtube/v3/search', {
    'part': 'snippet',
    'type': 'video',
    'videoEmbeddable': 'true',
    'maxResults': '50',
    'regionCode': 'VN',
    'relevanceLanguage': 'vi',
    'q': q,
    'key': apiKey,
  }));
  if (r.statusCode != 200) throw Exception('API ${r.statusCode}');
  final list = ((jsonDecode(r.body)['items'] as List).cast<Map<String, dynamic>>())
      .map((i) => <String, dynamic>{
            'id': i['id']['videoId'],
            'title': unescapeHtml(i['snippet']['title'] as String),
            'channel': i['snippet']['channelTitle'] as String,
          })
      .toList();
  if (list.isEmpty) return list;
  final d = await http.get(Uri.https('www.googleapis.com', '/youtube/v3/videos', {
    'part': 'contentDetails',
    'id': list.map((e) => e['id']).join(','),
    'key': apiKey,
  }));
  if (d.statusCode == 200) {
    final durations = {
      for (final i in (jsonDecode(d.body)['items'] as List).cast<Map<String, dynamic>>())
        i['id'] as String: parseIsoDuration(i['contentDetails']['duration'] as String),
    };
    for (final e in list) {
      e['duration'] = durations[e['id']];
    }
  }
  return list;
}

/// "PT4M13S" -> 4:13.
Duration? parseIsoDuration(String s) {
  final m = RegExp(r'^PT(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?$').firstMatch(s);
  if (m == null) return null;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  return Duration(hours: g(1), minutes: g(2), seconds: g(3));
}

String unescapeHtml(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>');
