/// Turns YouTube karaoke video titles into a clean song title (+ singer),
/// e.g. "KARAOKE Nơi Này Có Anh - Sơn Tùng M-TP | Beat Chuẩn Tone Nam"
/// -> ("Nơi Này Có Anh", "Sơn Tùng M-TP"). Used by tool/build_catalog.dart
/// to grow the song list from what Vietnamese karaoke channels upload.
library;

import 'vn_text.dart';

/// Vietnamese letters a title must contain at least one of, so English
/// songs (and most channel spam) are left out.
final _vietnamese = RegExp('[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]',
    caseSensitive: false);

/// Medleys, compilations, live shows: not one song.
final _notASong = RegExp(
    r'(^|\s)(lk|liên khúc|lien khuc|mashup|medley|nonstop|tuyển tập|tuyen tap|playlist|album|'
    r'tổng hợp|tong hop|top \d+|\d+ bài|\d+ bai)(\s|$)',
    caseSensitive: false);

/// Words channels add around the title, removed from the start and end of
/// a segment only.
const _noise = [
  'beat', 'beat chuẩn', 'beat gốc', 'beat hay', 'beat phối mới',
  'tone nam', 'tone nữ', 'tone nu', 'tone thấp', 'tone cao', 'tone', 'song ca', 'đơn ca',
  'thiếu giọng nam', 'thiếu giọng nữ', 'thiếu giọng', 'nhạc sống', 'nhac song', 'dễ hát', 'de hat',
  'hay nhất', 'mới nhất', 'phối mới', 'phối hay', 'phối chuẩn', 'tuyệt phẩm', 'đẳng cấp', 'cực hay',
  'siêu hay', 'nhạc trẻ', 'trữ tình', 'bolero', 'rumba', 'cha cha cha', 'cha cha', 'remix', 'disco',
  'organ', 'guitar', 'piano', 'acoustic', 'nhạc xuân', 'nhạc vàng', 'thiếu nhi',
  'full hd', 'hd', '4k', 'mv', 'official', 'lyrics', 'lyric', 'có lời', 'video',
  '8x 9x', '8x9x', '8x', '9x', '7x', 'ca sĩ giấu mặt', 'hát cùng', 'chất lượng cao', 'sl', 'st',
];

/// Also channel spam ("... Mới Hay Dễ Hát"), but real words in titles too
/// ("Hạnh Phúc Mới"): only removed when real noise was found as well.
const _maybeNoise = ['hay', 'mới', 'moi', 'chuẩn', 'gốc'];

RegExp _edges(List<String> words) {
  final w = words.map(RegExp.escape).join('|');
  return RegExp('^(?:(?:$w)(?![\\p{L}\\p{N}])[\\s.,:;!-]*)+|(?:[\\s.,:;!-]+(?:$w))+[\\s.,:;!-]*\$',
      caseSensitive: false, unicode: true);
}

final _karaokeRe = _edges(['karaoke', 'kara']);
final _noiseRe = _edges(_noise);
final _maybeRe = _edges(_maybeNoise);

String _tidy(String s) => s
    .replaceAll(RegExp(r'\b(19|20)\d{2}\b'), '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s.,:;!#-]+|[\s.,:;!#-]+$'), '')
    .trim();

String _strip(String s) {
  var out = _tidy(s);
  var found = false;
  for (var prev = ''; out != prev;) {
    prev = out;
    out = _tidy(out.replaceAll(_karaokeRe, '')); // every karaoke title has it: not a spam sign
    final next = _tidy(out.replaceAll(_noiseRe, ''));
    if (next != out) found = true;
    out = found ? _tidy(next.replaceAll(_maybeRe, '')) : next;
  }
  return out;
}

/// "NƠI NÀY CÓ ANH" -> "Nơi Này Có Anh"; mixed case is kept as written.
String _titleCase(String s) {
  final letters = s.replaceAll(RegExp(r'[^A-Za-zÀ-ỹĐđ]'), '');
  final upper = letters.isNotEmpty && letters == letters.toUpperCase();
  final lower = letters.isNotEmpty && letters == letters.toLowerCase();
  if (!upper && !lower) return s;
  return s
      .toLowerCase()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');
}

/// Parses a karaoke video title; null when it isn't one Vietnamese song.
(String, String)? cleanKaraokeTitle(String raw) {
  if (_notASong.hasMatch(raw)) return null;
  var s = raw
      .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)|【[^】]*】|「[^」]*」|《[^》]*》|\{[^}]*\}'), ' ')
      .replaceAll(RegExp(r'#\S+'), ' ')
      .replaceAll(RegExp(r'[^\p{L}\p{N}\s\-–—|｜:/,.&'']', unicode: true), ' ');
  final segments = s
      .split(RegExp(r'\s*[|｜/]\s*|\s+[-–—]\s+|\s*:\s+'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (segments.isEmpty) return null;
  // The segment that says "karaoke" usually holds the title.
  var i = segments.indexWhere((e) => normalizeVn(e).contains('karaoke'));
  if (i < 0 || _strip(segments[i]).isEmpty) i = segments.indexWhere((e) => _strip(e).isNotEmpty);
  if (i < 0) return null;
  final title = _titleCase(_strip(segments[i]));
  if (title.length < 2 || title.length > 45 || title.split(' ').length > 9) return null;
  if (!_vietnamese.hasMatch(title)) return null;
  // Next clean segment that looks like a name = singer.
  var artist = '';
  for (final seg in segments.skip(i + 1)) {
    final a = _strip(seg);
    if (a.isEmpty) continue;
    if (a.split(' ').length <= 5 && !normalizeVn(a).contains('karaoke')) artist = _titleCase(a);
    break;
  }
  return (title, artist);
}
