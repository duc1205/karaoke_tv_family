import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the app downloads catalog updates from. Push catalog/ of this repo
/// to GitHub (branch main) and the TVs pick the new songs up automatically.
const kDefaultCatalogUrl =
    'https://raw.githubusercontent.com/duc1205/karaoke_tv_family/main/catalog/manifest.json';

class Settings extends ChangeNotifier {
  Settings(this._prefs);

  final SharedPreferences _prefs;

  static Future<Settings> load() async => Settings(await SharedPreferences.getInstance());

  /// Optional YouTube Data API v3 key. With a key, search uses the official
  /// API and filters out videos that cannot be embedded.
  String get apiKey => _prefs.getString('apiKey') ?? '';
  set apiKey(String v) => _set('apiKey', v.trim());

  String get catalogUrl => _prefs.getString('catalogUrl') ?? kDefaultCatalogUrl;
  set catalogUrl(String v) => _set('catalogUrl', v.trim().isEmpty ? kDefaultCatalogUrl : v.trim());

  /// Appended to YouTube searches typed on the TV or phone.
  String get searchSuffix => _prefs.getString('searchSuffix') ?? 'karaoke';
  set searchSuffix(String v) => _set('searchSuffix', v.trim());

  int get remotePort => _prefs.getInt('remotePort') ?? 8080;

  void _set(String k, String v) {
    _prefs.setString(k, v);
    notifyListeners();
  }
}
