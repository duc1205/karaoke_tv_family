import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:karaoke_tv/services/catalog_service.dart';
import 'package:karaoke_tv/services/karaoke_controller.dart';
import 'package:karaoke_tv/services/remote_server.dart';
import 'package:karaoke_tv/services/settings.dart';
import 'package:karaoke_tv/services/youtube_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test answers every real HTTP request with 400; this test talks
  // to a local server on purpose.
  HttpOverrides.global = null;
  late Settings settings;
  late RemoteServer server;
  late String base;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    settings = Settings(prefs);
    final search = YoutubeSearch(settings);
    server = RemoteServer(
      karaoke: KaraokeController(prefs, search),
      catalog: CatalogService(settings),
      search: search,
      settings: settings,
      port: 0,
    );
    await server.start();
    base = 'http://127.0.0.1:${server.boundPort}';
  });

  tearDown(() => server.dispose());

  Future<int> get(String path, {String? pin}) async =>
      (await http.get(Uri.parse('$base$path'), headers: {'x-pin': ?pin})).statusCode;

  test('every TV gets its own 4-digit PIN, inside the QR link', () {
    expect(settings.remotePin, matches(RegExp(r'^\d{4}$')));
    expect(server.pairUrl, endsWith('/?pin=${settings.remotePin}'));
  });

  test('phone page loads, API needs the PIN', () async {
    expect(await get('/'), 200);
    expect(await get('/api/state'), 401);
    expect(await get('/api/state', pin: settings.remotePin), 200);
    expect(await get('/api/state?pin=${settings.remotePin}'), 200);
  });

  test('5 wrong PINs lock the client out', () async {
    final wrong = settings.remotePin == '1111' ? '2222' : '1111';
    for (var i = 0; i < 5; i++) {
      expect(await get('/api/state', pin: wrong), 401);
    }
    expect(await get('/api/state', pin: settings.remotePin), 429);
  });

  test('PIN can be turned off or changed', () async {
    final old = settings.remotePin;
    settings.newRemotePin();
    expect(await get('/api/state', pin: old), old == settings.remotePin ? 200 : 401);
    settings.requirePin = false;
    expect(server.pin, isNull);
    expect(await get('/api/state'), 200);
  });
}
