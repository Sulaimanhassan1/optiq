import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../application/library_controller.dart';
import '../documents/document_repository.dart';
import '../export/scan_transcript.dart';
import '../preview/pdf_page_renderer.dart';
import 'pdf_preview_screen.dart';

class Optiq extends StatelessWidget {
  const Optiq({
    super.key,
    required this.controller,
    this.previewRenderer = const NativePdfPageRenderer(),
  });

  final LibraryController controller;
  final PdfPageRenderer previewRenderer;

  ThemeData _theme(Brightness brightness) => ThemeData(
    brightness: brightness,
    colorSchemeSeed: const Color(0xff087e74),
    visualDensity: VisualDensity.standard,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Optiq',
    debugShowCheckedModeBanner: false,
    theme: _theme(Brightness.light),
    darkTheme: _theme(Brightness.dark),
    home: LibraryScreen(
      controller: controller,
      previewRenderer: previewRenderer,
    ),
  );
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.controller,
    required this.previewRenderer,
  });
  final LibraryController controller;
  final PdfPageRenderer previewRenderer;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryController get library => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await library.load();
      if (mounted && library.ready && library.error == null) {
        await library.scan(null, _review);
      }
    });
  }

  Future<ScanChoice?> _review(ScanDraft draft) {
    if (!mounted) return Future.value(null);
    return Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => ScanReviewScreen(draft: draft)));
  }

  Future<void> _openPdf(DocumentEntry entry) async {
    final bytes = await library.openForPreview(entry);
    if (!mounted || bytes == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PdfPreviewScreen(
          filename: entry.filename,
          pdf: bytes,
          renderer: widget.previewRenderer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Optiq')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListenableBuilder(
            listenable: library,
            builder: (context, _) {
              final scheme = Theme.of(context).colorScheme;
              final canScan = library.ready && !library.busy;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 20),
                    Card(
                      margin: EdgeInsets.zero,
                      color: scheme.surfaceContainerLow,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          children: [
                            ExcludeSemantics(
                              child: CircleAvatar(
                                backgroundColor: scheme.primaryContainer,
                                foregroundColor: scheme.onPrimaryContainer,
                                child: const Icon(Icons.lock_outline),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Your documents',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.headlineSmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Encrypted PDFs stored on this device',
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (library.activity case final activity?) ...[
                      LinearProgressIndicator(semanticsLabel: activity),
                      const SizedBox(height: 8),
                      Semantics(liveRegion: true, child: Text(activity)),
                    ],
                    if (library.error case final error?)
                      Card(
                        color: scheme.errorContainer,
                        child: ListTile(
                          textColor: scheme.onErrorContainer,
                          title: Semantics(
                            liveRegion: true,
                            child: Text(error),
                          ),
                          trailing: TextButton(
                            onPressed: library.load,
                            child: const Text('Retry library'),
                          ),
                        ),
                      ),
                    Expanded(
                      child: library.entries.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.description_outlined,
                                      color: scheme.primary,
                                      size: 42,
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      library.ready
                                          ? 'No documents yet'
                                          : 'Document library',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    if (library.ready)
                                      const Text(
                                        'Scan a page or import a photo to recognize English text.',
                                        textAlign: TextAlign.center,
                                      ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              itemCount: library.entries.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, index) {
                                final entry = library.entries[index];
                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  leading: const Icon(
                                    Icons.picture_as_pdf_outlined,
                                  ),
                                  title: Text(entry.filename),
                                  subtitle: const Text('Open PDF'),
                                  onTap: canScan ? () => _openPdf(entry) : null,
                                  trailing: Builder(
                                    builder: (anchor) => IconButton(
                                      tooltip: 'Share PDF',
                                      icon: const Icon(Icons.ios_share),
                                      onPressed: canScan
                                          ? () {
                                              final render =
                                                  anchor.findRenderObject()!
                                                      as RenderBox;
                                              library.share(
                                                entry,
                                                render.localToGlobal(
                                                      Offset.zero,
                                                    ) &
                                                    render.size,
                                              );
                                            }
                                          : null,
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            onPressed: canScan
                                ? () =>
                                      library.scan(ImageSource.camera, _review)
                                : null,
                            icon: const Icon(Icons.document_scanner_outlined),
                            label: const Text('New scan'),
                          ),
                          OutlinedButton.icon(
                            onPressed: canScan
                                ? () =>
                                      library.scan(ImageSource.gallery, _review)
                                : null,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('Import image'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

class ScanReviewScreen extends StatefulWidget {
  const ScanReviewScreen({super.key, required this.draft});
  final ScanDraft draft;

  @override
  State<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends State<ScanReviewScreen> {
  late final _name = TextEditingController(text: widget.draft.suggestion);
  bool _grayscale = false;
  bool _useSuggestedCrop = false;
  bool _includeSearchableText = false;

  Future<void> _copyText() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.draft.text));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Text copied')));
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not copy text. Try selecting it.')),
      );
    }
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final corrected = widget.draft.correctedImage;
    final useCrop = _useSuggestedCrop && corrected != null;
    const imageLabel = 'Document preview';
    final image = corrected != null && _useSuggestedCrop
        ? Image.memory(
            corrected,
            height: 280,
            fit: BoxFit.contain,
            cacheWidth: 1100,
            semanticLabel: 'Cropped and straightened document preview',
          )
        : Image.file(
            File(widget.draft.photo.path),
            height: 280,
            fit: BoxFit.contain,
            cacheWidth: 1100,
            semanticLabel: imageLabel,
            errorBuilder: (_, _, _) =>
                const Center(child: Text('Preview unavailable')),
          );
    final theme = Theme.of(context);
    final hasText = widget.draft.text.trim().isNotEmpty;
    final canIncludeText = canIncludeScanTranscript(widget.draft.text);
    return Scaffold(
      appBar: AppBar(title: const Text('Review scan')),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(24, 8, 24, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 772),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, (
                  name: _name.text,
                  grayscale: _grayscale,
                  useSuggestedCrop: useCrop,
                  includeSearchableText:
                      _includeSearchableText && canIncludeText,
                )),
                child: const Text('Save PDF'),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  corrected == null
                      ? 'Page preview'
                      : useCrop
                      ? 'Preview · Cropped'
                      : 'Preview · Original',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (_grayscale)
                  ColorFiltered(
                    colorFilter: const ColorFilter.matrix([
                      .2126,
                      .7152,
                      .0722,
                      0,
                      0,
                      .2126,
                      .7152,
                      .0722,
                      0,
                      0,
                      .2126,
                      .7152,
                      .0722,
                      0,
                      0,
                      0,
                      0,
                      0,
                      1,
                      0,
                    ]),
                    child: image,
                  )
                else
                  image,
                if (corrected != null)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Use suggested crop'),
                    subtitle: const Text(
                      'Trim and straighten the page for the PDF.',
                    ),
                    value: _useSuggestedCrop,
                    onChanged: (value) =>
                        setState(() => _useSuggestedCrop = value),
                  ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Grayscale'),
                  value: _grayscale,
                  onChanged: (value) => setState(() => _grayscale = value),
                ),
                TextField(
                  controller: _name,
                  decoration: const InputDecoration(
                    labelText: 'Suggested filename',
                  ),
                ),
                if (canIncludeText)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Add searchable text'),
                    subtitle: const Text('Adds a text page after the scan.'),
                    value: _includeSearchableText,
                    onChanged: (value) =>
                        setState(() => _includeSearchableText = value),
                  ),
                const SizedBox(height: 20),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Extracted text',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'English and other Latin-script text, read from the original photo on this device.',
                        ),
                        if (hasText) ...[
                          const SizedBox(height: 8),
                          if (!canIncludeText)
                            const Text(
                              'Too long to add to the PDF. You can still copy the text.',
                            ),

                          OutlinedButton.icon(
                            onPressed: _copyText,
                            icon: const Icon(Icons.content_copy),
                            label: const Text('Copy text'),
                          ),
                          const SizedBox(height: 8),
                          SelectableText(widget.draft.text),
                        ] else ...[
                          const SizedBox(height: 8),
                          const Text(
                            'No text found. Try a sharper photo in even light.',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
