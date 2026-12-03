/// Vietnamese text helpers: search without diacritics ("bỏ dấu").
library;

const _from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

final Map<int, int> _map = {
  for (var i = 0; i < _from.length; i++) _from.codeUnitAt(i): _to.codeUnitAt(i),
};

/// Lowercases, strips Vietnamese diacritics and collapses whitespace.
String normalizeVn(String input) {
  final lower = input.toLowerCase();
  final buf = StringBuffer();
  for (final unit in lower.codeUnits) {
    final mapped = _map[unit];
    if (mapped != null) {
      buf.writeCharCode(mapped);
    } else if (unit >= 0x0300 && unit <= 0x036f) {
      // Combining diacritical marks (decomposed input): drop them.
      continue;
    } else {
      buf.writeCharCode(unit);
    }
  }
  return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Splits a query into normalized tokens.
List<String> tokens(String input) =>
    normalizeVn(input).split(RegExp(r'[^a-z0-9]+')).where((t) => t.isNotEmpty).toList();

/// First letter of every word, like karaoke shop song books:
/// "Nơi Này Có Anh" -> "nnca".
String initialsOf(String title) => tokens(title).map((t) => t[0]).join();

/// "Jack & K-ICM", "A, B", "A ft. B", "A x B" -> each singer.
List<String> splitArtists(String artist) => artist
    .split(RegExp(r'\s*(?:&|,|;|/|\s+(?:ft\.?|feat\.?|x)\s+)\s*', caseSensitive: false))
    .map((a) => a.trim())
    .where((a) => a.isNotEmpty)
    .toList();
