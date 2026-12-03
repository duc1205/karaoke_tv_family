import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_tv/models/song.dart';
import 'package:karaoke_tv/utils/vn_text.dart';

void main() {
  test('strips Vietnamese diacritics', () {
    expect(normalizeVn('Đắp Mộ Cuộc Tình'), 'dap mo cuoc tinh');
    expect(normalizeVn('NƠI NÀY CÓ ANH'), 'noi nay co anh');
    expect(normalizeVn('Ướt Mi  Ỷ Lại'), 'uot mi y lai');
  });

  test('song search key matches unaccented query', () {
    final s = Song(code: '10001', title: 'Sầu Tím Thiệp Hồng', artist: 'Quang Lê', genre: 'Bolero');
    final q = tokens('sau tim thiep');
    expect(q.every(s.searchKey.contains), isTrue);
    expect(s.searchKey.contains('10001'), isTrue);
  });
}
