import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:optiq/application/library_controller.dart';
import 'package:optiq/capture/image_capture.dart';
import 'package:optiq/documents/document_repository.dart';
import 'package:optiq/export/pdf_export.dart';
import 'package:optiq/export/share_export.dart';
import 'package:optiq/ocr/text_recognition.dart';
import 'package:optiq/preview/pdf_page_renderer.dart';
import 'package:optiq/ui/optiq_app.dart';
import 'package:optiq/ui/pdf_preview_screen.dart';

class _SavedDocument implements DocumentRepository {
  static const entry = (id: 'saved-fixture', filename: 'Saved scan.pdf');
  final bytes = Uint8List.fromList([37, 80, 68, 70]);
  final reads = <DocumentEntry>[];

  @override
  Future<List<DocumentEntry>> list() async => [entry];

  @override
  Future<Uint8List> read(DocumentEntry entry) async {
    reads.add(entry);
    return bytes;
  }

  @override
  Future<void> save(String filename, Uint8List pdf) =>
      throw UnimplementedError();
}

class _NoCapture implements ImageCapture {
  @override
  Future<XFile?> pick(ImageSource source) async => null;

  @override
  Future<XFile?> recover() async => null;
}

class _FakeRenderer implements PdfPageRenderer {
  _FakeRenderer({this.failFirst = false});

  final bool failFirst;
  final requests = <(Uint8List, int)>[];

  @override
  Future<RenderedPdfPage> render(Uint8List pdf, int pageIndex) async {
    requests.add((pdf, pageIndex));
    if (failFirst && requests.length == 1) {
      throw StateError('Mock render error');
    }
    return (png: img.encodePng(img.Image(width: 30, height: 40)), pageCount: 2);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Opens a saved PDF inside Optiq and advances one page at a time',
    (tester) async {
      final repository = _SavedDocument();
      final renderer = _FakeRenderer();
      final controller = LibraryController(
        openDocuments: () async => repository,
        capture: _NoCapture(),
        ocr: const MlKitOcrEngine(),
        pdf: const PdfExporter(),
        sharing: const ShareExporter(),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        Optiq(controller: controller, previewRenderer: renderer),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Share PDF'), findsOneWidget);
      await tester.tap(find.text('Saved scan.pdf'));
      await tester.pumpAndSettle();
      expect(repository.reads, [_SavedDocument.entry]);
      expect(find.byType(PdfPreviewScreen), findsOneWidget);
      expect(find.text('Page 1 of 2'), findsOneWidget);
      expect(renderer.requests, [(repository.bytes, 0)]);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Previous page',
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(find.text('Page 2 of 2'), findsOneWidget);
      expect(renderer.requests, [(repository.bytes, 0), (repository.bytes, 1)]);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Next page',
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Saved scan.pdf'), findsOneWidget);
      expect(find.byTooltip('Share PDF'), findsOneWidget);
    },
  );

  testWidgets('Preview failure can be retried without reopening the document', (
    tester,
  ) async {
    final renderer = _FakeRenderer(failFirst: true);
    final bytes = Uint8List.fromList([1]);
    await tester.pumpWidget(
      MaterialApp(
        home: PdfPreviewScreen(
          filename: 'Saved scan.pdf',
          pdf: bytes,
          renderer: renderer,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t preview this page.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Page 1 of 2'), findsOneWidget);
    expect(renderer.requests, [(bytes, 0), (bytes, 0)]);
  });

  test(
    'Native preview channel sends the bytes and requested page only',
    () async {
      const channel = MethodChannel('optiq/pdf-preview');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final bytes = Uint8List.fromList([37, 80, 68, 70]);
      final png = Uint8List.fromList([137, 80, 78, 71]);
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'renderPage');
        expect(call.arguments['page'], 1);
        expect(call.arguments['pdf'], bytes);
        return {'png': png, 'pageCount': 2};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final result = await const NativePdfPageRenderer().render(bytes, 1);
      expect(result.png, png);
      expect(result.pageCount, 2);
    },
  );
}
