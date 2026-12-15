import 'dart:math' as math;

String _cleanScanText(String text) => text
    .replaceAll('\r\n', '\n')
    .replaceAll('\r', '\n')
    .replaceAll('\t', '    ')
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F]'), '')
    .trim();

/// The transcript is opt-in and bounded so a pathological OCR result cannot
/// create an excessively large export. Copy text is independent of this limit.
bool canIncludeScanTranscript(String text) {
  if (text.length > 24000) return false;
  final clean = _cleanScanText(text);
  return clean.isNotEmpty &&
      clean.length <= 24000 &&
      '\n'.allMatches(clean).length < 600;
}

/// Reflow scan text at word boundaries where possible. Keep paragraphs and
/// line breaks; very long tokens are split so they never run off the page.
List<String> layoutScanTranscript(String text) {
  if (!canIncludeScanTranscript(text)) return const [];
  final clean = _cleanScanText(text);
  const width = 78;
  final result = <String>[];
  for (final paragraph in clean.split('\n')) {
    final runes = paragraph.runes.toList();
    if (runes.isEmpty) {
      result.add('');
      continue;
    }
    var start = 0;
    while (start < runes.length) {
      var end = math.min(start + width, runes.length);
      if (end < runes.length && runes[end] != 32) {
        var blank = end - 1;
        while (blank > start && runes[blank] != 32) {
          blank--;
        }
        if (blank > start) end = blank;
      }
      result.add(String.fromCharCodes(runes, start, end).trimRight());
      start = end;
      while (start < runes.length && runes[start] == 32) {
        start++;
      }
    }
  }
  return result;
}
