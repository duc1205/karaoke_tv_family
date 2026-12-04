import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

import '../models/song.dart';
import 'catalog_service.dart';
import 'karaoke_controller.dart';
import 'relay_client.dart';
import 'settings.dart';
import 'youtube_search.dart';

/// Tiny HTTP server on the TV so phones on the same Wi-Fi can search and
/// queue songs (scan the QR code shown on the TV). No cloud, no account.
class RemoteServer extends ChangeNotifier {
  RemoteServer({
    required this.karaoke,
    required this.catalog,
    required this.search,
    this.settings,
    this.port = 8080,
  });

  final Settings? settings;

  /// Public link through the relay, when [settings] has a relay address.
  RelayClient? relay;

  /// What the QR code opens: the public link when the TV is connected to
  /// the relay (works on 4G / any Wi-Fi), otherwise the home-Wi-Fi address.
  String? get shareUrl => relay?.publicUrl ?? url;

  /// True when [shareUrl] works outside the home Wi-Fi.
  bool get isPublic => relay?.publicUrl != null;

  final KaraokeController karaoke;
  final CatalogService catalog;
  final YoutubeSearch search;
  final int port;

  HttpServer? _server;
  String? url;
  String? error;

  Future<void> start() async {
    try {
      final html = await rootBundle.loadString('assets/remote/index.html');
      final player = await rootBundle.loadString('assets/remote/player.html');
      final handler = const Pipeline().addMiddleware(_cors()).addHandler(_router(html, player).call);
      if (settings != null) {
        relay = RelayClient(settings: settings!, handler: handler)
          ..addListener(notifyListeners)
          ..start();
      }
      _server = await io.serve(handler, InternetAddress.anyIPv4, port, shared: true);
      url = 'http://${await _lanIp() ?? 'localhost'}:$port';
    } catch (e) {
      error = '$e';
    }
    notifyListeners();
  }

  /// Re-detects the IP (Wi-Fi may connect after the app starts).
  Future<void> refreshUrl() async {
    if (_server == null) return;
    url = 'http://${await _lanIp() ?? 'localhost'}:$port';
    notifyListeners();
  }

  /// The TV's own YouTube player page (see YoutubeView).
  String get playerUrl => 'http://127.0.0.1:$port/player';

  Router _router(String html, String player) {
    final r = Router();
    Response json(Object? o) =>
        Response.ok(jsonEncode(o), headers: {'content-type': 'application/json; charset=utf-8'});

    r.get('/', (Request _) => Response.ok(html, headers: {'content-type': 'text/html; charset=utf-8'}));

    r.get('/player', (Request _) => Response.ok(player, headers: {'content-type': 'text/html; charset=utf-8'}));

    r.get('/api/state', (Request _) => json(karaoke.stateJson()));

    r.get('/api/catalog', (Request req) {
      final q = req.url.queryParameters['q'] ?? '';
      final genre = req.url.queryParameters['genre'];
      final artist = req.url.queryParameters['artist'];
      final list = q.isEmpty && (genre == null || genre.isEmpty) && (artist == null || artist.isEmpty)
          ? catalog.newest(limit: 60)
          : catalog.search(q, genre: genre, artist: artist, limit: 150);
      return json({
        'genres': catalog.allGenres,
        'songs': list.map((s) => s.toJson()).toList(),
      });
    });

    r.get('/api/youtube', (Request req) async {
      final q = req.url.queryParameters['q'] ?? '';
      try {
        final hits = await search.search(q);
        return json(hits.map((h) => h.toJson()).toList());
      } catch (e) {
        return Response.internalServerError(body: 'Lỗi tìm kiếm: $e');
      }
    });

    r.post('/api/queue', (Request req) async {
      final b = jsonDecode(await req.readAsString()) as Map<String, dynamic>;
      final by = (b['by'] as String?)?.trim();
      final who = by == null || by.isEmpty ? 'Điện thoại' : by;
      QueueItem? item;
      if (b['code'] != null) {
        final s = catalog.byCode('${b['code']}');
        if (s != null) item = QueueItem.fromSong(s, addedBy: who);
      } else if (b['videoId'] != null) {
        item = QueueItem(
          title: b['title'] as String? ?? 'Không tên',
          artist: b['artist'] as String? ?? '',
          videoId: b['videoId'] as String,
          addedBy: who,
        );
      }
      if (item == null) return Response.notFound('Không tìm thấy bài');
      karaoke.add(item, priority: b['priority'] == true);
      return json(karaoke.stateJson());
    });

    r.post('/api/queue/<id>/top', (Request _, String id) {
      karaoke.moveToTop(id);
      return json(karaoke.stateJson());
    });

    r.delete('/api/queue/<id>', (Request _, String id) {
      karaoke.remove(id);
      return json(karaoke.stateJson());
    });

    r.post('/api/control/<action>', (Request _, String action) {
      switch (action) {
        case 'next':
          karaoke.next();
        case 'toggle':
          karaoke.command(PlayerCommand.toggle);
        case 'replay':
          karaoke.command(PlayerCommand.replay);
        default:
          return Response.badRequest(body: 'unknown action');
      }
      return json(karaoke.stateJson());
    });

    return r;
  }

  Middleware _cors() => (inner) => (req) async {
        if (req.method == 'OPTIONS') return Response.ok('', headers: _corsHeaders);
        final res = await inner(req);
        return res.change(headers: _corsHeaders);
      };

  static const _corsHeaders = {
    'access-control-allow-origin': '*',
    'access-control-allow-methods': 'GET, POST, DELETE, OPTIONS',
    'access-control-allow-headers': 'content-type',
  };

  static Future<String?> _lanIp() async {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    String? fallback;
    for (final i in ifaces) {
      for (final a in i.addresses) {
        if (a.isLoopback) continue;
        final ip = a.address;
        if (ip.startsWith('192.168.') || ip.startsWith('10.') || ip.startsWith('172.')) return ip;
        fallback ??= ip;
      }
    }
    return fallback;
  }

  @override
  void dispose() {
    relay?.dispose();
    _server?.close(force: true);
    super.dispose();
  }
}
