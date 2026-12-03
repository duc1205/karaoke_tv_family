// ignore_for_file: avoid_print
// Quick check that key-less YouTube search works: dart run tool/search_smoke.dart "query"
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Future<void> main(List<String> args) async {
  final yt = YoutubeExplode();
  final res = await yt.search.search(args.isEmpty ? 'sầu tím thiệp hồng karaoke' : args.join(' '));
  for (final v in res.take(5)) {
    print('${v.id} ${v.duration} ${v.title}');
  }
  yt.close();
}
