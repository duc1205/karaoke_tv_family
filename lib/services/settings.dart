import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the app downloads catalog updates from. Push catalog/ of this repo
/// to GitHub (branch main) and the TVs pick the new songs up automatically.
const kDefaultCatalogUrl =
    'https://raw.githubusercontent.com/duc1205/karaoke_tv_family/main/catalog/manifest.json';

/// Public relay (relay/src/index.js, deployed to Cloudflare from main) that
/// lets phones on any network reach the TV. Empty = home Wi-Fi only.
const kDefaultRelayUrl = String.fromEnvironment(
  'RELAY_URL',
  defaultValue: 'https://karaoke-tv-family.minhducdc2.workers.dev',
);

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

  /// Relay base URL, e.g. `https://karaoke-tv-family.NAME.workers.dev`.
  String get relayUrl => _prefs.getString('relayUrl') ?? kDefaultRelayUrl;
  set relayUrl(String v) => _set('relayUrl', v.trim());

  /// This TV's room on the relay: random, so the link can't be guessed.
  String get relayRoom => _prefs.getString('relayRoom') ?? _newRelayRoom();

  /// Proves to the relay that this TV owns [relayRoom].
  String get relaySecret {
    relayRoom; // creates both on first use
    return _prefs.getString('relaySecret')!;
  }

  /// New room link (the old QR code stops working).
  void newRelayRoom() {
    _newRelayRoom();
    notifyListeners();
  }

  String _newRelayRoom() {
    final room = _random(12, 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789');
    _prefs.setString('relayRoom', room);
    _prefs.setString('relaySecret', _random(32, '0123456789abcdef'));
    return room;
  }

  static String _random(int n, String alphabet) {
    final r = Random.secure();
    return List.generate(n, (_) => alphabet[r.nextInt(alphabet.length)]).join();
  }

  void _set(String k, String v) {
    _prefs.setString(k, v);
    notifyListeners();
  }
}
