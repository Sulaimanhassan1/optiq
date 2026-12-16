import 'package:flutter/services.dart' show Uint8List;
import 'package:material_ui/material_ui.dart';

import '../preview/pdf_page_renderer.dart';

class PdfPreviewScreen extends StatefulWidget {
  const PdfPreviewScreen({
    super.key,
    required this.filename,
    required this.pdf,
    required this.renderer,
  });

  final String filename;
  final Uint8List pdf;
  final PdfPageRenderer renderer;

  @override
  State<PdfPreviewScreen> createState() => _PdfPreviewScreenState();
}

class _PdfPreviewScreenState extends State<PdfPreviewScreen> {
  var _index = 0;
  var _pageCount = 0;
  var _loading = true;
  Uint8List? _image;

  @override
  void initState() {
    super.initState();
    _load(0);
  }

  Future<void> _load(int index) async {
    setState(() {
      _index = index;
      _loading = true;
      _image = null;
    });
    try {
      final page = await widget.renderer.render(widget.pdf, index);
      if (!mounted) return;
      setState(() {
        _pageCount = page.pageCount;
        _image = page.png;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    final pageLabel = _pageCount == 0
        ? 'Page ${_index + 1}'
        : 'Page ${_index + 1} of $_pageCount';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.filename,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Rendering PDF page',
                      ),
                    )
                  : image == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Couldn’t preview this page.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: () => _load(_index),
                              child: const Text('Try again'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : InteractiveViewer(
                      key: ValueKey(_index),
                      minScale: 1,
                      maxScale: 4,
                      child: Center(
                        child: Image.memory(
                          image,
                          fit: BoxFit.contain,
                          semanticLabel: pageLabel,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text('Couldn’t display this page.'),
                          ),
                        ),
                      ),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Previous page',
                    onPressed: !_loading && _index > 0
                        ? () => _load(_index - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Flexible(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(pageLabel, textAlign: TextAlign.center),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next page',
                    onPressed: !_loading && _index + 1 < _pageCount
                        ? () => _load(_index + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
