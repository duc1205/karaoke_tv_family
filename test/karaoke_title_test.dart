import 'package:flutter_test/flutter_test.dart';
import 'package:karaoke_tv/utils/karaoke_title.dart';

void main() {
  void ok(String raw, String title, [String artist = '']) =>
      expect(cleanKaraokeTitle(raw), (title, artist), reason: raw);
  void no(String raw) => expect(cleanKaraokeTitle(raw), isNull, reason: raw);

  test('typical channel titles', () {
    ok('Karaoke Nơi Này Có Anh - Sơn Tùng M-TP | Beat Chuẩn', 'Nơi Này Có Anh', 'Sơn Tùng M-TP');
    ok('KARAOKE ĐẮP MỘ CUỘC TÌNH TONE NAM', 'Đắp Mộ Cuộc Tình');
    ok('Đắp Mộ Cuộc Tình Karaoke Tone Nữ Nhạc Sống Dễ Hát', 'Đắp Mộ Cuộc Tình');
    ok('Lạc Trôi Karaoke | Sơn Tùng M-TP', 'Lạc Trôi', 'Sơn Tùng M-TP');
    ok('[Karaoke] Sầu Tím Thiệp Hồng (Song Ca) - Quang Lê ft Lệ Quyên', 'Sầu Tím Thiệp Hồng', 'Quang Lê ft Lệ Quyên');
    ok('Xuân Đã Về Karaoke - Changmie (st. Minh Kỳ) - Karaoke Nhạc Xuân 2022', 'Xuân Đã Về', 'Changmie');
  });

  test('spam words at the end go, real title words stay', () {
    ok('Karaoke Anh Thôi Nhân Nhượng Mới Hay Dễ Hát', 'Anh Thôi Nhân Nhượng');
    ok('Karaoke Hạt Mưa Vương Vấn Nhạc Trẻ 8x 9x Phối Hay', 'Hạt Mưa Vương Vấn');
    ok('Karaoke Hạnh Phúc Mới', 'Hạnh Phúc Mới');
    ok('Karaoke Tình Ca Phương Nam', 'Tình Ca Phương Nam');
    ok('Karaoke Chiều Sân Ga Trữ Tình Bolero Dễ Hát', 'Chiều Sân Ga');
  });

  test('medleys, English songs and junk are skipped', () {
    no('Liên Khúc Dễ Hát Nửa Đêm Ngoài Phố Tuyệt Phẩm');
    no('LK Bolero Trữ Tình Karaoke Tuyển Chọn');
    no('Karaoke Shape Of You - Ed Sheeran');
    no('Karaoke Organ');
    no('Top 20 bài karaoke hay nhất 2024');
  });
}
