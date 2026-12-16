import 'package:flutter/services.dart';

typedef RenderedPdfPage = ({Uint8List png, int pageCount});

abstract interface class PdfPageRenderer {
  Future<RenderedPdfPage> render(Uint8List pdf, int pageIndex);
}

class NativePdfPageRenderer implements PdfPageRenderer {
  const NativePdfPageRenderer();

  static const _channel = MethodChannel('optiq/pdf-preview');

  @override
  Future<RenderedPdfPage> render(Uint8List pdf, int pageIndex) async {
    final response = await _channel.invokeMapMethod<String, Object?>(
      'renderPage',
      {'pdf': pdf, 'page': pageIndex},
    );
    final bytes = response?['png'];
    final pageCount = response?['pageCount'];
    if (bytes is! Uint8List ||
        bytes.isEmpty ||
        pageCount is! int ||
        pageCount <= pageIndex) {
      throw const FormatException('Invalid PDF preview response.');
    }
    return (png: bytes, pageCount: pageCount);
  }
}
