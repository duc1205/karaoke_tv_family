import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_tv/utils/vn_text.dart';
import 'package:karaoke_tv/models/song.dart';
import 'package:karaoke_tv/services/catalog_service.dart';
import 'package:karaoke_tv/services/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('initials of a Vietnamese title', () {
    expect(initialsOf('Nơi Này Có Anh'), 'nnca');
    expect(initialsOf('Đắp Mộ Cuộc Tình'), 'dmct');
    expect(Song(code: '1', title: 'Lạc Trôi', artist: '').initials, 'lt');
  });

  test('splits duets and features into singers', () {
    expect(splitArtists('Jack & K-ICM'), ['Jack', 'K-ICM']);
    expect(splitArtists('A, B'), ['A', 'B']);
    expect(splitArtists('Đen ft. MIN'), ['Đen', 'MIN']);
    expect(splitArtists('Sơn Tùng M-TP'), ['Sơn Tùng M-TP']);
    expect(splitArtists('Xuân Mai'), ['Xuân Mai']); // "x" only as a separate word
  });

  test('catalog search: words, then initials; singer filter', () async {
    SharedPreferences.setMockInitialValues({});
    final c = CatalogService(await Settings.load())
      ..applyForTest({
        'version': 1,
        'songs': [
          {'code': '10001', 'title': 'Nơi Này Có Anh', 'artist': 'Sơn Tùng M-TP'},
          {'code': '10002', 'title': 'Lạc Trôi', 'artist': 'Sơn Tùng M-TP'},
          {'code': '10003', 'title': 'Hoa Nở Không Màu', 'artist': 'Hoài Lâm'},
          {'code': '10004', 'title': 'Nắng Nhẹ Chiều Anh Hát', 'artist': 'Jack & K-ICM'},
        ],
      });
    List<String> codes(Iterable<Song> l) => l.map((s) => s.code).toList();
    expect(codes(c.search('nnca')), ['10001', '10004']); // exact initials first, then prefix
    expect(codes(c.search('lt')), ['10002']);
    expect(codes(c.search('lac troi')), ['10002']);
    expect(codes(c.search('1000')).length, 4);
    expect(codes(c.search('', artist: 'son tung m-tp')), ['10002', '10001']); // A→Z: Lạc Trôi, Nơi Này Có Anh
    // Whole list A→Z by title without diacritics; digits keep code order.
    expect(c.search('').map((s) => s.title), ['Hoa Nở Không Màu', 'Lạc Trôi', 'Nắng Nhẹ Chiều Anh Hát', 'Nơi Này Có Anh']);
    expect(codes(c.search('1000')), ['10001', '10002', '10003', '10004']);
    expect(codes(c.search('', artist: 'K-ICM')), ['10004']);
    expect(c.artists.first, ('Sơn Tùng M-TP', 2));
    expect(c.searchArtists('hoai').single.$1, 'Hoài Lâm');
  });
}
