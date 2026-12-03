import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_tv/models/song.dart';
import 'package:karaoke_tv/services/karaoke_controller.dart';
import 'package:karaoke_tv/services/settings.dart';
import 'package:karaoke_tv/services/youtube_search.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late KaraokeController k;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    k = KaraokeController(prefs, YoutubeSearch(Settings(prefs)));
  });

  QueueItem item(String id) => QueueItem(title: 'Bài $id', videoId: id);

  test('first song plays, the rest queue; priority jumps the line', () {
    k.add(item('a'));
    k.add(item('b'));
    k.add(item('c'), priority: true);
    expect(k.current!.videoId, 'a');
    expect(k.queue.map((q) => q.videoId), ['c', 'b']);
  });

  test('ended advances, history records, empty queue stops', () {
    k.add(item('a'));
    k.add(item('b'));
    k.onEnded('a');
    expect(k.current!.videoId, 'b');
    k.onEnded('b');
    expect(k.current, isNull);
    expect(k.history.map((h) => h.videoId), ['b', 'a']);
  });

  test('stale ended event for another video is ignored', () {
    k.add(item('a'));
    k.add(item('b'));
    k.onEnded('zzz');
    expect(k.current!.videoId, 'a');
  });

  test('state survives restart', () async {
    k.add(item('a'));
    k.add(item('b'));
    k.toggleFavorite(item('x'));
    final prefs = await SharedPreferences.getInstance();
    final k2 = KaraokeController(prefs, YoutubeSearch(Settings(prefs)));
    expect(k2.queue.map((q) => q.videoId), ['a', 'b']);
    expect(k2.favorites.length, 1);
    expect(k2.current, isNull);
  });

  test('leftover queue from last session plays before a new pick', () async {
    k.add(item('a'));
    k.add(item('b'));
    final prefs = await SharedPreferences.getInstance();
    final k2 = KaraokeController(prefs, YoutubeSearch(Settings(prefs)));
    k2.add(item('new'));
    expect(k2.current!.videoId, 'a');
    expect(k2.queue.map((q) => q.videoId), ['b', 'new']);
  });
}
