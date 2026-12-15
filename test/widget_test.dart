import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:optiq/application/library_controller.dart';
import 'package:optiq/capture/image_capture.dart';
import 'package:optiq/documents/document_repository.dart';
import 'package:optiq/export/pdf_export.dart';
import 'package:optiq/export/share_export.dart';
import 'package:optiq/ocr/text_recognition.dart';
import 'package:optiq/ui/optiq_app.dart';

class _EmptyRepository implements DocumentRepository {
  @override
  Future<List<DocumentEntry>> list() async => [];
  @override
  Future<Uint8List> read(DocumentEntry entry) => throw UnimplementedError();
  @override
  Future<void> save(String filename, Uint8List pdf) =>
      throw UnimplementedError();
}

class _Capture implements ImageCapture {
  @override
  Future<XFile?> pick(ImageSource source) async => null;
  @override
  Future<XFile?> recover() async => null;
}

ScanDraft _draft(String text) => (
  photo: XFile('ios/RunnerUITests/ocr-sample.png'),
  text: text,
  suggestion: 'Sample',
);

void main() {
  testWidgets('Review copies the full English OCR result', (tester) async {
    const recognized = 'Please keep this receipt.\nTotal: 12.50';
    final clipboard = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add(
          (call.arguments as Map<dynamic, dynamic>)['text'] as String,
        );
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(home: ScanReviewScreen(draft: _draft(recognized))),
    );
    expect(find.text('Save PDF').hitTestable(), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Copy text'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Copy text'));
    await tester.pump();
    expect(clipboard, [recognized]);
    expect(find.text('Text copied'), findsOneWidget);
    expect(find.text('Save PDF').hitTestable(), findsOneWidget);
  });

  testWidgets('Empty OCR is retry guidance, not a clipboard action', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ScanReviewScreen(draft: _draft('   '))),
    );
    await tester.scrollUntilVisible(
      find.text('No text found. Try a sharper photo in even light.'),
      150,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Copy text'), findsNothing);
    expect(find.text('Save PDF').hitTestable(), findsOneWidget);
  });

  testWidgets('The library loads and cancelled capture returns to idle', (
    tester,
  ) async {
    final controller = LibraryController(
      openDocuments: () async => _EmptyRepository(),
      capture: _Capture(),
      ocr: const MlKitOcrEngine(),
      pdf: const PdfExporter(),
      sharing: const ShareExporter(),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(Optiq(controller: controller));
    await tester.pumpAndSettle();
    expect(find.text('No documents yet'), findsOneWidget);
    await tester.tap(find.text('Import image'));
    await tester.pumpAndSettle();
    expect(controller.busy, isFalse);
    expect(controller.error, isNull);
  });
}
