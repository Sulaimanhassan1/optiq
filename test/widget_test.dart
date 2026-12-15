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
  correctedImage: null,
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

    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Copy text').hitTestable(), findsOneWidget);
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
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(
      find
          .text('No text found. Try a sharper photo in even light.')
          .hitTestable(),
      findsOneWidget,
    );
    expect(find.text('Copy text'), findsNothing);
    expect(find.text('Add searchable text'), findsNothing);
    expect(find.text('Save PDF').hitTestable(), findsOneWidget);
  });

  testWidgets('Crop is optional, reversible and passed to Save PDF', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final crop = img.encodePng(img.Image(width: 16, height: 20));
    ScanChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              choice = await Navigator.of(context).push<ScanChoice>(
                MaterialPageRoute(
                  builder: (_) => ScanReviewScreen(
                    draft: (
                      photo: _draft('').photo,
                      text: 'Printed words',
                      suggestion: 'Sample',
                      correctedImage: crop,
                    ),
                  ),
                ),
              );
            },
            child: const Text('Open review'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(find.text('Preview · Original'), findsOneWidget);
    final toggle = find.text('Use suggested crop');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Preview · Cropped'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Preview · Original'), findsOneWidget);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save PDF'));
    await tester.pumpAndSettle();
    expect(choice?.useSuggestedCrop, isTrue);
  });

  testWidgets('Searchable text is opt-in and reaches the save choice', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    ScanChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              choice = await Navigator.of(context).push<ScanChoice>(
                MaterialPageRoute(
                  builder: (_) => ScanReviewScreen(
                    draft: _draft('Text from the original document.'),
                  ),
                ),
              );
            },
            child: const Text('Open review'),
          ),
        ),
      ),
    );
    final option = find.widgetWithText(SwitchListTile, 'Add searchable text');
    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(option).value, isFalse);
    await tester.tap(find.text('Save PDF'));
    await tester.pumpAndSettle();
    expect(choice?.includeSearchableText, isFalse);

    await tester.tap(find.text('Open review'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(option).value, isTrue);
    await tester.tap(find.text('Save PDF'));
    await tester.pumpAndSettle();
    expect(choice?.includeSearchableText, isTrue);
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
