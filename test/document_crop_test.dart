import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:optiq/vision/document_crop.dart';

img.Image _paper(List<math.Point<int>> points) {
  final canvas = img.Image(width: 440, height: 380);
  for (var y = 0; y < canvas.height; y++) {
    for (var x = 0; x < canvas.width; x++) {
      var inside = true;
      for (var i = 0; i < 4; i++) {
        final a = points[i], b = points[(i + 1) % 4];
        if ((b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x) < 0) {
          inside = false;
          break;
        }
      }
      final ink =
          inside && x > 115 && x < 255 && (y == 150 || y == 184 || y == 218);
      final value = inside && !ink ? 241 : 48;
      canvas.setPixelRgb(x, y, value, value, value);
    }
  }
  return canvas;
}

void main() {
  test('suggests a smaller, straightened page and retains interior ink', () {
    final input = _paper(const [
      math.Point(95, 35),
      math.Point(360, 72),
      math.Point(330, 337),
      math.Point(67, 300),
    ]);
    final result = suggestDocumentCrop(img.encodePng(input));
    expect(result, isNotNull);
    final crop = img.decodePng(result!)!;
    expect(crop.width, inInclusiveRange(250, 285));
    expect(crop.height, inInclusiveRange(250, 285));
    final midEdges = [
      crop.getPixel(crop.width ~/ 2, 8),
      crop.getPixel(8, crop.height ~/ 2),
      crop.getPixel(crop.width - 9, crop.height ~/ 2),
      crop.getPixel(crop.width ~/ 2, crop.height - 9),
    ];
    expect(midEdges.every((p) => p.r > 230), isTrue);
    final innerInk = crop.where(
      (p) =>
          p.x > 24 &&
          p.y > 24 &&
          p.x < crop.width - 24 &&
          p.y < crop.height - 24 &&
          p.r < 123,
    );
    expect(innerInk.length, greaterThan(70));
  });

  test('does not propose a crop for a page cut off at the frame edge', () {
    final input = _paper(const [
      math.Point(0, 30),
      math.Point(322, 54),
      math.Point(354, 344),
      math.Point(0, 352),
    ]);
    expect(suggestDocumentCrop(img.encodePng(input)), isNull);
  });

  test('leaves the original when two plausible pages compete', () {
    final canvas = img.Image(width: 500, height: 350);
    img.fill(canvas, color: img.ColorRgb8(45, 45, 45));
    final white = img.ColorRgb8(242, 242, 242);
    img.fillRect(canvas, x1: 35, y1: 52, x2: 219, y2: 302, color: white);
    img.fillRect(canvas, x1: 277, y1: 44, x2: 465, y2: 306, color: white);
    expect(suggestDocumentCrop(img.encodePng(canvas)), isNull);
  });

  test('does not guess a crop when background and page are both bright', () {
    final image = img.Image(width: 320, height: 360);
    img.fill(image, color: img.ColorRgb8(225, 225, 225));
    expect(suggestDocumentCrop(img.encodePng(image)), isNull);
  });
}
