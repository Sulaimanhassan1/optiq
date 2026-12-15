import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:optiq/export/pdf_export.dart';
import 'package:optiq/export/scan_transcript.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('wraps words and long tokens without losing non-space characters', () {
    final id = List.filled(104, 'X').join();
    final result = layoutScanTranscript('First paragraph.\r\n\r\n$id\nCafé');
    expect(result.take(2), ['First paragraph.', '']);
    expect(result.skip(2).take(2).join(), id);
    expect(result.last, 'Café');
    expect(result.every((line) => line.runes.length <= 78), isTrue);
  });

  test('rejects blank and oversized transcripts safely', () {
    expect(canIncludeScanTranscript('  \r\n \t '), isFalse);
    expect(canIncludeScanTranscript(List.filled(24001, 'x').join()), isFalse);
    expect(canIncludeScanTranscript(List.filled(601, 'x').join('\n')), isFalse);
    expect(layoutScanTranscript('  \t '), isEmpty);
  });

  test(
    'image-only PDF stays one page and opt-in transcript paginates',
    () async {
      final png = img.encodePng(img.Image(width: 32, height: 24));
      final text = List.generate(
        100,
        (i) => 'Café copy line ${i + 1}',
      ).join('\n');
      final base = await const PdfExporter().generate(png, grayscale: false);
      final plain = await const PdfExporter().generate(
        png,
        grayscale: false,
        searchableText: ' ',
      );
      final searchable = await const PdfExporter().generate(
        png,
        grayscale: false,
        searchableText: text,
      );
      bool hasCount(List<int> bytes, int n) =>
          RegExp('/Count\\s+$n\\b').hasMatch(latin1.decode(bytes));
      expect(hasCount(base, 1), isTrue);
      expect(hasCount(plain, 1), isTrue);
      expect(hasCount(searchable, 4), isTrue);
      expect(searchable.length, greaterThan(base.length));
    },
  );
}
