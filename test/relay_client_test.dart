import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_tv/services/relay_client.dart';
import 'package:karaoke_tv/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shelf/shelf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test answers real HTTP with 400; this test talks to a local server.
  HttpOverrides.global = null;

  late Settings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = Settings(await SharedPreferences.getInstance());
  });

  // Echoes what the TV's HTTP handler received.
  Response echo(Request r) => Response.ok(
        jsonEncode({'method': r.method, 'path': r.url.path, 'q': r.url.query, 'pin': r.headers['x-pin']}),
        headers: {'content-type': 'application/json'},
      );

  test('room and secret are random and stay the same', () {
    final room = settings.relayRoom;
    expect(room, matches(RegExp(r'^[A-Za-z0-9]{12}$')));
    expect(settings.relaySecret, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(settings.relayRoom, room);
    settings.newRelayRoom();
    expect(settings.relayRoom, isNot(room));
  });

  test('a relayed request runs through the TV handler', () async {
    final reply = await handleRelayRequest(echo, {
      'id': 7,
      'method': 'POST',
      'path': '/api/queue',
      'query': '?x=1',
      'headers': {'x-pin': '1234', 'content-type': ''},
      'body': '{}',
    });
    expect(reply['id'], 7);
    expect(reply['status'], 200);
    expect(jsonDecode(reply['body'] as String), {'method': 'POST', 'path': 'api/queue', 'q': 'x=1', 'pin': '1234'});
  });

  test('connects to the relay with room + secret and answers over the socket', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final tvSocket = Completer<WebSocket>();
    late Uri seen;
    server.listen((req) async {
      seen = req.uri;
      tvSocket.complete(await WebSocketTransformer.upgrade(req));
    });
    settings.relayUrl = 'http://127.0.0.1:${server.port}/';
    final relay = RelayClient(settings: settings, handler: echo)..start();
    final ws = await tvSocket.future.timeout(const Duration(seconds: 5));
    expect(seen.path, '/tv/${settings.relayRoom}');
    expect(seen.queryParameters['secret'], settings.relaySecret);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(relay.connected, isTrue);
    expect(relay.publicUrl, 'http://127.0.0.1:${server.port}/r/${settings.relayRoom}');

    final answer = ws.first;
    ws.add(jsonEncode({'id': 1, 'method': 'GET', 'path': '/api/state', 'query': '', 'headers': {}, 'body': ''}));
    final reply = jsonDecode(await answer.timeout(const Duration(seconds: 5)) as String);
    expect(reply['id'], 1);
    expect(jsonDecode(reply['body'] as String)['path'], 'api/state');

    relay.dispose();
    await server.close(force: true);
  });
}
