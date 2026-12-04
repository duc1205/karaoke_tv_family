import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karaoke_tv/models/song.dart';
import 'package:karaoke_tv/services/app_updater.dart';
import 'package:karaoke_tv/services/karaoke_controller.dart';
import 'package:karaoke_tv/services/settings.dart';
import 'package:karaoke_tv/services/youtube_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Settings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await Settings.load();
  });

  test('store build without a key never scrapes YouTube', () async {
    var calls = 0;
    final s = YoutubeSearch(settings, officialOnly: true, client: MockClient((_) async {
      calls++;
      return http.Response('', 500);
    }));
    expect(s.available, isFalse);
    await expectLater(s.search('noi nay co anh'), throwsA(isA<SearchUnavailable>()));
    expect(await s.suggestions('noi nay'), isEmpty);
    expect(calls, 0);
  });

  test('store build with a key uses the Data API and reports its errors', () async {
    settings.apiKey = 'k';
    final requests = <Uri>[];
    final ok = YoutubeSearch(settings, officialOnly: true, client: MockClient((r) async {
      requests.add(r.url);
      return http.Response(
          jsonEncode({
            'items': [
              {
                'id': {'videoId': 'abc'},
                'snippet': {'title': 'Karaoke A &amp; B', 'channelTitle': 'Kênh'},
              },
            ],
          }),
          200);
    }));
    final hits = await ok.search('a b');
    expect(hits.single.videoId, 'abc');
    expect(hits.single.title, 'Karaoke A & B');
    expect(requests.single.host, 'www.googleapis.com');

    final quota = YoutubeSearch(settings,
        officialOnly: true, client: MockClient((_) async => http.Response('{"error":"quotaExceeded"}', 403)));
    await expectLater(quota.search('x y'), throwsA(predicate((e) => '$e'.contains('403'))));
  });

  test('store build does not self-update', () async {
    final u = AppUpdater(enabled: false, client: MockClient((_) async => fail('no request expected')));
    expect(await u.check(), isFalse);
  });

  test('store build without a key refuses songs that have no video yet', () async {
    final prefs = await SharedPreferences.getInstance();
    final k = KaraokeController(prefs, YoutubeSearch(settings, officialOnly: true));
    expect(k.add(QueueItem(title: 'Chưa có video', code: '10001')), isFalse);
    expect(k.current, isNull);
    expect(k.queue, isEmpty);
    expect(k.add(QueueItem(title: 'Có video', code: '10002', videoId: 'abc')), isTrue);
    expect(k.current?.title, 'Có video');
  });
}
