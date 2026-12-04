import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shelf/shelf.dart';

import 'settings.dart';

/// Keeps the TV connected to the public relay (relay/src/index.js on
/// Cloudflare), so phones on any network can open
/// `<relay>/r/<room>` and pick songs. Requests from phones arrive over the
/// WebSocket and go through the same handler as the home-Wi-Fi server.
class RelayClient extends ChangeNotifier {
  RelayClient({required this.settings, required this.handler});

  final Settings settings;
  final Handler handler;

  WebSocket? _ws;
  Timer? _retry;
  Timer? _ping;
  Duration _backoff = const Duration(seconds: 2);
  bool _running = false;

  bool connected = false;
  String? error;

  /// The link in the QR code while connected, e.g.
  /// https://karaoke-tv-family.example.workers.dev/r/AbC123xyz789
  String? get publicUrl => connected ? '${_base()}/r/${settings.relayRoom}' : null;

  String _base() => settings.relayUrl.replaceAll(RegExp(r'/+$'), '');

  void start() {
    if (_running) return;
    _running = true;
    settings.addListener(_onSettings);
    _connect();
  }

  String _lastConfig = '';
  void _onSettings() {
    // Relay address or room changed in Settings: reconnect.
    final config = '${settings.relayUrl}|${settings.relayRoom}';
    if (config == _lastConfig) return;
    _lastConfig = config;
    _reconnectNow();
  }

  void _reconnectNow() {
    _retry?.cancel();
    _ping?.cancel();
    _ws?.close();
    _ws = null;
    connected = false;
    _backoff = const Duration(seconds: 2);
    notifyListeners();
    _connect();
  }

  Future<void> _connect() async {
    if (!_running) return;
    _lastConfig = '${settings.relayUrl}|${settings.relayRoom}';
    if (settings.relayUrl.isEmpty) {
      error = 'Chưa đặt địa chỉ máy chủ';
      notifyListeners();
      return;
    }
    final ws = Uri.parse(_base().replaceFirst(RegExp('^http'), 'ws'));
    final uri = ws.replace(
      path: '${ws.path}/tv/${settings.relayRoom}',
      queryParameters: {'secret': settings.relaySecret},
    );
    try {
      final socket = await WebSocket.connect(uri.toString()).timeout(const Duration(seconds: 15));
      if (!_running) {
        await socket.close();
        return;
      }
      _ws = socket;
      connected = true;
      error = null;
      _backoff = const Duration(seconds: 2);
      notifyListeners();
      debugPrint('[relay] connected: $publicUrl');
      // Keeps NAT / proxies from dropping an idle socket.
      _ping = Timer.periodic(const Duration(seconds: 30), (_) => socket.add('ping'));
      socket.listen(
        (data) => _onMessage(socket, data),
        onDone: () => _onClosed(socket),
        onError: (Object _) => _onClosed(socket),
        cancelOnError: true,
      );
    } catch (e) {
      error = '$e';
      debugPrint('[relay] connect failed: $e');
      _scheduleRetry();
    }
  }

  void _onClosed(WebSocket socket) {
    if (_ws != socket) return;
    _ping?.cancel();
    _ws = null;
    connected = false;
    notifyListeners();
    debugPrint('[relay] closed (${socket.closeCode} ${socket.closeReason})');
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (!_running) return;
    _retry?.cancel();
    _retry = Timer(_backoff, _connect);
    final next = _backoff * 2;
    _backoff = next > const Duration(minutes: 1) ? const Duration(minutes: 1) : next;
    notifyListeners();
  }

  Future<void> _onMessage(WebSocket socket, Object? data) async {
    if (data is! String || data == 'pong') return;
    Map<String, dynamic> m;
    try {
      m = jsonDecode(data) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final reply = await handleRelayRequest(handler, m);
    if (socket.readyState == WebSocket.open) socket.add(jsonEncode(reply));
  }

  @override
  void dispose() {
    _running = false;
    settings.removeListener(_onSettings);
    _retry?.cancel();
    _ping?.cancel();
    _ws?.close();
    super.dispose();
  }
}

/// Runs one relayed request {id, method, path, query, headers, body} through
/// [handler] and returns {id, status, contentType, body}.
@visibleForTesting
Future<Map<String, Object?>> handleRelayRequest(Handler handler, Map<String, dynamic> m) async {
  Response res;
  try {
    final path = '${m['path'] ?? '/'}';
    final query = '${m['query'] ?? ''}';
    final headers = <String, String>{
      for (final e in ((m['headers'] as Map?) ?? const {}).entries)
        if ('${e.value}'.isNotEmpty) '${e.key}': '${e.value}',
    };
    final request = Request(
      '${m['method'] ?? 'GET'}',
      Uri.parse('http://relay${path.startsWith('/') ? path : '/$path'}$query'),
      headers: headers,
      body: '${m['body'] ?? ''}',
    );
    res = await handler(request);
  } catch (e) {
    res = Response.internalServerError(body: 'Lỗi trên TV: $e');
  }
  return {
    'id': m['id'],
    'status': res.statusCode,
    'contentType': res.headers['content-type'],
    'body': await res.readAsString(),
  };
}
