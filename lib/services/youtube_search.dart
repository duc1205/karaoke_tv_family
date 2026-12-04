import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yt;

import '../models/song.dart';
import 'distribution.dart';
import 'settings.dart';

/// Thrown when searching needs an API key and none is set (store builds).
class SearchUnavailable implements Exception {
  @override
  String toString() => 'SearchUnavailable';
}

/// Searches YouTube. Uses the official Data API when a key is configured
/// (100 searches/day on the free quota, embeddable videos only), otherwise
/// the key-less search of youtube_explode_dart.
///
/// [officialOnly] (Google Play builds) never uses the key-less search: it
/// reads YouTube's web pages, which YouTube's terms do not allow.
class YoutubeSearch {
  YoutubeSearch(this._settings, {bool? officialOnly, http.Client? client})
      : officialOnly = officialOnly ?? isPlayBuild,
        _http = client ?? http.Client();

  final Settings _settings;
  final bool officialOnly;
  final http.Client _http;
  yt.YoutubeExplode? _ytInstance;
  yt.YoutubeExplode get _yt => _ytInstance ??= yt.YoutubeExplode();

  /// The user's own key (Settings) wins over the key built into the app.
  String get _key => _settings.apiKey.isNotEmpty ? _settings.apiKey : kBuiltInApiKey;
  bool get _usingBuiltInKey => _settings.apiKey.isEmpty && kBuiltInApiKey.isNotEmpty;

  /// False when this build can only search with a key and has none.
  bool get available => !officialOnly || _key.isNotEmpty;

  /// Adds the karaoke suffix unless the query already mentions it.
  String withSuffix(String query) {
    final suffix = _settings.searchSuffix;
    final q = query.trim();
    if (suffix.isEmpty) return q;
    final lower = q.toLowerCase();
    if (lower.contains('karaoke') || lower.contains('beat')) return q;
    return '$q $suffix';
  }

  Future<List<VideoHit>> search(String query, {bool addSuffix = true}) async {
    final q = addSuffix ? withSuffix(query) : query.trim();
    if (q.isEmpty) return const [];
    final key = q.toLowerCase();
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < const Duration(hours: 6)) {
      return cached.$2;
    }
    final hits = await _searchUncached(q);
    if (_cache.length > 200) _cache.remove(_cache.keys.first);
    _cache[key] = (DateTime.now(), hits);
    return hits;
  }

  /// Saves quota and makes the phone + TV searching the same thing instant.
  final Map<String, (DateTime, List<VideoHit>)> _cache = {};

  Future<List<VideoHit>> _searchUncached(String q) async {
    if (_key.isNotEmpty) {
      try {
        return await _searchApi(q);
      } catch (e) {
        if (officialOnly) rethrow;
        debugPrint('YouTube API search failed, falling back: $e');
      }
    }
    if (officialOnly) throw SearchUnavailable();
    final list = await _yt.search.search(q);
    return list
        .where((v) => !v.isLive && (v.duration == null || v.duration!.inMinutes < 20))
        .map((v) => VideoHit(
              videoId: v.id.value,
              title: v.title,
              channel: v.author,
              duration: v.duration,
            ))
        .toList();
  }

  Future<List<String>> suggestions(String query) async {
    // There is no official suggestion API; store builds go without.
    if (query.trim().length < 2 || officialOnly) return const [];
    try {
      return await _yt.search.getQuerySuggestions(query);
    } catch (_) {
      return const [];
    }
  }

  Future<List<VideoHit>> _searchApi(String q) async {
    final uri = Uri.https('www.googleapis.com', '/youtube/v3/search', {
      'part': 'snippet',
      'type': 'video',
      'videoEmbeddable': 'true',
      'maxResults': '25',
      'regionCode': 'VN',
      'relevanceLanguage': 'vi',
      'q': q,
      'key': _key,
    });
    final res = await _http
        .get(uri, headers: {
          // Lets a key restricted to this Android app accept the request.
          if (_usingBuiltInKey && kAndroidCertSha1.isNotEmpty) ...{
            'X-Android-Package': kAndroidPackage,
            'X-Android-Cert': kAndroidCertSha1,
          },
        })
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
    final items = (jsonDecode(res.body)['items'] as List).cast<Map<String, dynamic>>();
    return items
        .map((i) => VideoHit(
              videoId: i['id']['videoId'] as String,
              title: _unescape(i['snippet']['title'] as String),
              channel: _unescape(i['snippet']['channelTitle'] as String),
            ))
        .toList();
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  void dispose() => _ytInstance?.close();
}
