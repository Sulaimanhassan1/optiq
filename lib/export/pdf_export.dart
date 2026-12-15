import 'dart:isolate';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart' show ByteData, Uint8List;
import 'package:pdf/pdf.dart' show PdfColors, PdfPageFormat;
import 'package:pdf/widgets.dart' as pdf;

import '../enhancement/image_enhancer.dart';
import 'scan_transcript.dart';

class PdfExporter {
  const PdfExporter();

  Future<Uint8List> generate(
    Uint8List image, {
    required bool grayscale,
    String? searchableText,
  }) async {
    final lines = searchableText == null
        ? const <String>[]
        : layoutScanTranscript(searchableText);
    final font = lines.isEmpty
        ? null
        : await rootBundle.load('assets/fonts/DejaVuSansMono-Latin.ttf');
    return Isolate.run(() => _render(image, grayscale, lines, font));
  }
}

Future<Uint8List> _render(
  Uint8List image,
  bool grayscale,
  List<String> lines,
  ByteData? font,
) {
  final prepared = enhanceImage(image, grayscale: grayscale);
  final document = pdf.Document();
  document.addPage(
    pdf.Page(
      build: (_) => pdf.Center(
        child: pdf.Image(pdf.MemoryImage(prepared), fit: pdf.BoxFit.contain),
      ),
    ),
  );
  if (font != null) {
    final face = pdf.Font.ttf(font);
    const rowsPerPage = 42;
    final pages = (lines.length + rowsPerPage - 1) ~/ rowsPerPage;
    for (var i = 0; i < pages; i++) {
      final rows = lines.skip(i * rowsPerPage).take(rowsPerPage).toList();
      final pageNumber = i + 1;
      document.addPage(
        pdf.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pdf.EdgeInsets.all(42),
          build: (_) => pdf.Column(
            crossAxisAlignment: pdf.CrossAxisAlignment.start,
            children: [
              pdf.Text(
                'Recognized text',
                style: pdf.TextStyle(font: face, fontSize: 20),
              ),
              pdf.SizedBox(height: 5),
              pdf.Text(
                'Read from the original scan. Check against the image for accuracy.',
                style: pdf.TextStyle(
                  font: face,
                  fontSize: 10,
                  color: PdfColors.grey700,
                ),
              ),
              pdf.SizedBox(height: 4),
              pdf.Text(
                'Text page $pageNumber of $pages',
                style: pdf.TextStyle(
                  font: face,
                  fontSize: 9,
                  color: PdfColors.grey700,
                ),
              ),
              pdf.SizedBox(height: 18),
              for (final line in rows)
                pdf.SizedBox(
                  height: 15,
                  child: pdf.Text(
                    line,
                    style: pdf.TextStyle(font: face, fontSize: 10),
                  ),
                ),
            ],
          ),
        ),
      );
    }
  }
  return document.save();
}
