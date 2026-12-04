import 'dart:math';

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

  /// 4-digit PIN the phone page needs (it is inside the QR code, so scanning
  /// is enough). Created on first start so every TV has its own.
  String get remotePin {
    var pin = _prefs.getString('remotePin');
    if (pin == null) {
      pin = _newPin();
      _prefs.setString('remotePin', pin);
    }
    return pin;
  }

  void newRemotePin() => _set('remotePin', _newPin());

  /// Ask phones for the PIN (on by default).
  bool get requirePin => _prefs.getBool('requirePin') ?? true;
  set requirePin(bool v) {
    _prefs.setBool('requirePin', v);
    notifyListeners();
  }

  static String _newPin() => '${1000 + Random.secure().nextInt(9000)}';

  void _set(String k, String v) {
    _prefs.setString(k, v);
    notifyListeners();
  }
}
