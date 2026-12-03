import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karaoke_tv/services/app_updater.dart';

void main() {
  test('compareVersions is numeric', () {
    expect(compareVersions('1.2.10', '1.2.9'), greaterThan(0));
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('1.1', '1.1.0'), 0);
    expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    expect(compareVersions('0.9.0', '1.0.0'), lessThan(0));
  });

  AppUpdater updater(int status, Object body) => AppUpdater(
        client: MockClient((_) async => http.Response(jsonEncode(body), status)),
      )..currentVersion = '1.1.0';

  test('finds a newer release with an APK', () async {
    final u = updater(200, {
      'tag_name': 'v1.2.0',
      'body': 'notes',
      'assets': [
        {'browser_download_url': 'https://x/karaoke-tv-1.2.0.apk'},
      ],
    });
    expect(await u.check(), isTrue);
    expect(u.latestVersion, '1.2.0');
    expect(u.apkUrl, 'https://x/karaoke-tv-1.2.0.apk');
    expect(u.stage, UpdateStage.idle);
  });

  test('same version, or a release without APK, is not an update', () async {
    expect(
      await updater(200, {
        'tag_name': 'v1.1.0',
        'assets': [
          {'browser_download_url': 'https://x/a.apk'},
        ],
      }).check(),
      isFalse,
    );
    expect(await updater(200, {'tag_name': 'v9.0.0', 'assets': []}).check(), isFalse);
  });

  test('no release yet (404) is not an error', () async {
    final u = updater(404, {'message': 'Not Found'});
    expect(await u.check(), isFalse);
    expect(u.stage, UpdateStage.idle);
  });

  test('server error is reported', () async {
    final u = updater(500, {});
    expect(await u.check(), isFalse);
    expect(u.stage, UpdateStage.error);
  });
}
