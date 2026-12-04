import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/song.dart';
import 'youtube_search.dart';

enum PlayerCommand { play, pause, toggle, replay }

/// Queue, now-playing, favorites and history. Shared by the TV UI and the
/// phone remote server; the player widget listens to [current] and [commands].
class KaraokeController extends ChangeNotifier {
  KaraokeController(this._prefs, this._search) {
    _restore();
  }

  final SharedPreferences _prefs;
  final YoutubeSearch _search;

  final List<QueueItem> queue = [];
  QueueItem? current;
  bool paused = false;

  /// Bumped every time a (new) video should be loaded, so the player reloads
  /// even when the same song is queued twice in a row.
  int playToken = 0;

  /// Message shown briefly on the TV (e.g. "Đã thêm: ...").
  final ValueNotifier<String?> toast = ValueNotifier(null);

  final List<QueueItem> history = [];
  final Map<String, QueueItem> favorites = {};

  final _commands = StreamController<PlayerCommand>.broadcast();
  Stream<PlayerCommand> get commands => _commands.stream;

  final Set<String> _failedIds = {};
  int _retries = 0;

  // ---------------------------------------------------------------- queue

  /// Returns false (and says why) for a song that can't be played: no video
  /// yet and this build can't search YouTube (store build without API key).
  bool add(QueueItem item, {bool priority = false}) {
    if (item.videoId == null && !_search.available) {
      _say('"${item.title}" chưa có video. Nhập YouTube API key ở "Điện thoại & Cài đặt" để hát bài này');
      return false;
    }
    if (current == null) {
      // Songs left over from last time keep their turn.
      priority ? queue.insert(0, item) : queue.add(item);
      _start(queue.removeAt(0));
      _say('Đang phát: ${current!.title}');
    } else {
      priority ? queue.insert(0, item) : queue.add(item);
      _say(priority ? 'Hát tiếp theo: ${item.title}' : 'Đã thêm #${queue.length}: ${item.title}');
    }
    _changed();
    return true;
  }

  void playNow(QueueItem item) {
    if (current != null) _pushHistory(current!);
    _start(item);
    _changed();
  }

  void remove(String id) {
    queue.removeWhere((q) => q.id == id);
    _changed();
  }

  void moveToTop(String id) {
    final i = queue.indexWhere((q) => q.id == id);
    if (i > 0) {
      queue.insert(0, queue.removeAt(i));
      _changed();
    }
  }

  void clearQueue() {
    queue.clear();
    _changed();
  }

  /// Skips to the next song in the queue (or stops when it is empty).
  void next() {
    if (current != null) {
      _say('Qua bài: ${current!.title}');
      _pushHistory(current!);
    }
    if (queue.isEmpty) {
      current = null;
      paused = false;
      playToken++;
    } else {
      _start(queue.removeAt(0));
    }
    _changed();
  }

  void command(PlayerCommand c) {
    if (current == null) return;
    if (c == PlayerCommand.toggle) c = paused ? PlayerCommand.play : PlayerCommand.pause;
    if (c == PlayerCommand.pause) paused = true;
    if (c == PlayerCommand.play || c == PlayerCommand.replay) paused = false;
    _commands.add(c);
    notifyListeners();
  }

  /// Called by the player when YouTube reports play/pause from its side.
  void reportPaused(bool value) {
    if (paused != value) {
      paused = value;
      notifyListeners();
    }
  }

  // --------------------------------------------------------- playback flow

  void _start(QueueItem item) {
    current = item;
    paused = false;
    _retries = 0;
    _failedIds.clear();
    playToken++;
    if (item.videoId == null) _resolve(item);
  }

  /// Catalog songs without a fixed video id: pick the best YouTube match.
  Future<void> _resolve(QueueItem item) async {
    try {
      final hits = await _search.search('${item.title} ${item.artist}');
      final hit = hits.where((h) => !_failedIds.contains(h.videoId)).firstOrNull;
      if (current?.id != item.id) return;
      if (hit == null) {
        _say('Không tìm thấy video cho "${item.title}"');
        next();
        return;
      }
      item.videoId = hit.videoId;
      playToken++;
      _changed();
    } catch (e) {
      debugPrint('[karaoke] resolve failed: $e');
      if (current?.id != item.id) return;
      final err = '$e';
      _say(err.contains('SearchUnavailable')
          ? '"${item.title}" chưa có video, cần YouTube API key để tìm. Chuyển bài'
          : err.contains('google_abuse') || err.contains('429') || err.contains('quotaExceeded') || err.contains('403')
              ? 'YouTube đang tạm chặn tìm kiếm, bỏ qua "${item.title}"'
              : 'Lỗi mạng khi tìm "${item.title}", chuyển bài');
      next();
    }
  }

  /// Player says the video cannot be played here (deleted, embedding
  /// disabled...). Try another upload of the same song, then give up.
  void onPlaybackError(String videoId) {
    final item = current;
    if (item == null || item.videoId != videoId) return;
    _failedIds.add(videoId);
    if (_retries < 3) {
      _retries++;
      _say('Video lỗi, đang tìm bản khác...');
      item.videoId = null;
      _resolve(item);
    } else {
      _say('Không phát được "${item.title}", chuyển bài');
      next();
    }
  }

  void onEnded(String videoId) {
    if (current?.videoId == videoId) next();
  }

  // ---------------------------------------------------- favorites/history

  bool isFavorite(QueueItem item) => favorites.containsKey(item.key);

  void toggleFavorite(QueueItem item) {
    if (favorites.remove(item.key) == null) {
      favorites[item.key] = item;
      _say('Đã thêm vào Yêu thích');
    } else {
      _say('Đã bỏ khỏi Yêu thích');
    }
    _changed();
  }

  void _pushHistory(QueueItem item) {
    history.removeWhere((h) => h.key == item.key);
    history.insert(0, item);
    if (history.length > 200) history.removeLast();
  }

  // ------------------------------------------------------------ persistence

  void _say(String msg) {
    debugPrint('[karaoke] $msg');
    toast.value = msg;
  }

  void _changed() {
    notifyListeners();
    _prefs.setString(
      'state',
      jsonEncode({
        'queue': [if (current != null) current!.toJson(), ...queue.map((q) => q.toJson())],
        'history': history.map((q) => q.toJson()).toList(),
        'favorites': favorites.values.map((q) => q.toJson()).toList(),
      }),
    );
  }

  void _restore() {
    final raw = _prefs.getString('state');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      List<QueueItem> read(String k) =>
          ((j[k] as List?) ?? const []).cast<Map<String, dynamic>>().map(QueueItem.fromJson).toList();
      // The unfinished queue comes back paused-in-line; nothing autoplays.
      queue.addAll(read('queue'));
      history.addAll(read('history'));
      for (final f in read('favorites')) {
        favorites[f.key] = f;
      }
    } catch (e) {
      debugPrint('Ignoring broken saved state: $e');
    }
  }

  /// JSON for the phone remote.
  Map<String, dynamic> stateJson() => {
        'current': current?.toJson(),
        'paused': paused,
        'queue': queue.map((q) => q.toJson()).toList(),
      };

  @override
  void dispose() {
    _commands.close();
    super.dispose();
  }
}
