import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'distribution.dart';

/// Latest release of the app on GitHub. The release workflow
/// (.github/workflows/release.yml) attaches a signed APK to every tag "vX.Y.Z".
/// Override for testing: --dart-define=RELEASE_API=http://127.0.0.1:8000/latest.json
const kReleaseApi = String.fromEnvironment(
  'RELEASE_API',
  defaultValue: 'https://api.github.com/repos/duc1205/karaoke_tv_family/releases/latest',
);

enum UpdateStage { idle, checking, downloading, needsPermission, installing, error }

/// Checks GitHub Releases for a newer APK, downloads it and opens the system
/// installer (Android asks the user to confirm). Android keeps the app data
/// (queue, favorites, settings) because the new APK has the same signing key.
class AppUpdater extends ChangeNotifier {
  AppUpdater({http.Client? client, this.releaseApi = kReleaseApi, bool? enabled})
      : _http = client ?? http.Client(),
        enabled = enabled ?? !isPlayBuild;

  /// Off in Google Play builds: Play forbids apps updating themselves.
  final bool enabled;

  final http.Client _http;
  final String releaseApi;
  static const _channel = MethodChannel('karaoke_tv/updater');

  String currentVersion = '';
  String? latestVersion;
  String? apkUrl;
  String releaseNotes = '';
  UpdateStage stage = UpdateStage.idle;
  double progress = 0;
  String? error;
  DateTime? lastCheck;

  bool get hasUpdate =>
      latestVersion != null && apkUrl != null && compareVersions(latestVersion!, currentVersion) > 0;

  bool get busy => stage == UpdateStage.checking || stage == UpdateStage.downloading;

  Future<void> init() async {
    try {
      currentVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      currentVersion = '0.0.0';
    }
    notifyListeners();
  }

  /// Returns true when a newer version is available.
  Future<bool> check() async {
    if (!enabled) return false;
    if (busy) return hasUpdate;
    _set(UpdateStage.checking);
    try {
      final r = await _http
          .get(Uri.parse(releaseApi), headers: {'accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 404) {
        latestVersion = null; // no release published yet
      } else if (r.statusCode != 200) {
        throw Exception('HTTP ${r.statusCode}');
      } else {
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        latestVersion = '${j['tag_name'] ?? ''}'.replaceFirst(RegExp('^v'), '');
        releaseNotes = '${j['body'] ?? ''}'.trim();
        final assets = (j['assets'] as List? ?? const []).cast<Map<String, dynamic>>();
        apkUrl = assets
            .map((a) => '${a['browser_download_url'] ?? ''}')
            .where((u) => u.endsWith('.apk'))
            .firstOrNull;
      }
      lastCheck = DateTime.now();
      _set(UpdateStage.idle);
    } catch (e) {
      _set(UpdateStage.error, '$e');
    }
    return hasUpdate;
  }

  /// Downloads the APK and opens the installer. When the app is not yet
  /// allowed to install apps, opens that setting instead
  /// ([UpdateStage.needsPermission]); call again after the user allows it.
  Future<void> downloadAndInstall() async {
    if (!enabled || !hasUpdate || busy) return;
    try {
      if (!(await _channel.invokeMethod<bool>('canInstall') ?? false)) {
        final opened = await _channel.invokeMethod<bool>('openInstallSettings') ?? false;
        _set(
          UpdateStage.needsPermission,
          opened
              ? null
              : 'Hãy bật "Cho phép cài ứng dụng không rõ nguồn gốc" cho Karaoke Gia Đình trong Cài đặt của TV.',
        );
        return;
      }
      final file = await _download();
      _set(UpdateStage.installing);
      await _channel.invokeMethod<bool>('install', {'path': file.path});
    } catch (e) {
      _set(UpdateStage.error, '$e');
    }
  }

  Future<File> _download() async {
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File('${dir.path}/karaoke-tv-$latestVersion.apk');

    progress = 0;
    _set(UpdateStage.downloading);
    final res = await _http.send(http.Request('GET', Uri.parse(apkUrl!)));
    if (res.statusCode != 200) throw Exception('Tải APK lỗi HTTP ${res.statusCode}');
    final total = res.contentLength ?? 0;
    final sink = file.openWrite();
    var got = 0;
    var lastNotify = 0.0;
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) {
          progress = got / total;
          if (progress - lastNotify >= 0.02) {
            lastNotify = progress;
            notifyListeners();
          }
        }
      }
    } finally {
      await sink.close();
    }
    if (total > 0 && got != total) throw Exception('Tải APK không đủ ($got/$total byte)');
    return file;
  }

  void _set(UpdateStage s, [String? err]) {
    stage = s;
    error = err;
    notifyListeners();
  }
}

/// Compares "1.2.10" with "1.2.9" numerically. Missing parts count as 0.
int compareVersions(String a, String b) {
  List<int> parts(String v) =>
      v.split(RegExp(r'[.+-]')).take(3).map((p) => int.tryParse(p) ?? 0).toList();
  final pa = parts(a), pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}
