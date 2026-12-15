import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'image_geometry.dart';

typedef _Point = math.Point<double>;

/// Returns a straightened page only for clean, high-contrast paper boundaries.
/// A null result means the caller should keep the original without an error.
Uint8List? suggestDocumentCrop(Uint8List bytes) {
  final decoder = img.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null || info.width * info.height > 16 * 1024 * 1024) return null;
  final decoded = decoder!.decodeFrame(0);
  if (decoded == null) return null;
  final source = normalizeGeometry(decoded);
  if (math.min(source.width, source.height) < 96) return null;
  final w = source.width;
  final h = source.height;
  final sample = math.max(w, h) <= 280
      ? source
      : img.copyResize(
          source,
          width: w >= h ? 280 : null,
          height: w >= h ? null : 280,
          interpolation: img.Interpolation.average,
        );
  final corners = _findPaper(sample);
  if (corners == null) return null;
  final scaleX = (w - 1) / (sample.width - 1);
  final scaleY = (h - 1) / (sample.height - 1);
  final center = corners.reduce((a, b) => a + b) * 0.25;
  final padded = corners.map((p) {
    // Retain a slim border instead of trimming ink printed near the edge.
    final expanded = center + (p - center) * 1.025;
    return _Point(
      (expanded.x * scaleX).clamp(0.0, w - 1.0),
      (expanded.y * scaleY).clamp(0.0, h - 1.0),
    );
  }).toList();
  final result = _straighten(source, padded);
  return result == null ? null : img.encodePng(result, level: 2);
}

List<_Point>? _findPaper(img.Image image) {
  final width = image.width;
  final height = image.height;
  if (math.min(width, height) < 28) return null;
  final count = width * height;
  final luma = Uint8List(count);
  final border = <int>[];
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final p = image.getPixel(x, y);
      final r = (p.rNormalized * 255).round();
      final g = (p.gNormalized * 255).round();
      final b = (p.bNormalized * 255).round();
      final v = p.aNormalized < .5 ? 0 : (77 * r + 150 * g + 29 * b) >> 8;
      luma[y * width + x] = v;
      if (x < 2 || y < 2 || x >= width - 2 || y >= height - 2) {
        border.add(v);
      }
    }
  }
  border.sort();
  final background = border[(border.length * .8).floor()];
  if (background > 150) return null;
  final cutoff = math.max(155, background + 52);
  final seen = Uint8List(count);
  final queue = Int32List(count);
  List<_Point>? best;
  var bestSize = 0;
  var nextSize = 0;
  for (var seed = 0; seed < count; seed++) {
    if (seen[seed] != 0 || luma[seed] < cutoff) continue;
    var read = 0, used = 1;
    var clipped = false;
    final scores = [1 << 30, 1 << 30, 1 << 30, 1 << 30];
    final indices = List<int>.filled(4, seed);
    queue[0] = seed;
    seen[seed] = 1;

    void visit(int index) {
      if (seen[index] != 0 || luma[index] < cutoff) return;
      seen[index] = 1;
      queue[used++] = index;
    }

    while (read < used) {
      final i = queue[read++];
      final x = i % width, y = i ~/ width;
      if (x < 3 || y < 3 || x >= width - 3 || y >= height - 3) clipped = true;
      final sums = [x + y, y - x, -x - y, x - y];
      for (var corner = 0; corner < 4; corner++) {
        if (sums[corner] < scores[corner]) {
          scores[corner] = sums[corner];
          indices[corner] = i;
        }
      }
      if (x != 0) visit(i - 1);
      if (x + 1 < width) visit(i + 1);
      if (y != 0) visit(i - width);
      if (y + 1 < height) visit(i + width);
    }
    if (clipped || used < count * .15) continue;
    final points = indices
        .map((i) => _Point((i % width).toDouble(), (i ~/ width).toDouble()))
        .toList();
    var twiceArea = 0.0;
    var valid = true;
    final shortest = math.min(width, height) * .18;
    for (var i = 0; i < 4; i++) {
      final a = points[i], b = points[(i + 1) % 4], c = points[(i + 2) % 4];
      final ab = b - a, bc = c - b;
      if (ab.magnitude < shortest || ab.x * bc.y - ab.y * bc.x < 1) {
        valid = false;
        break;
      }
      twiceArea += a.x * b.y - a.y * b.x;
    }
    final area = twiceArea / 2;
    if (!valid || area < count * .18 || area > count * .92) continue;
    // Thin strokes, separate glints, and irregular bright objects are poor crops.
    if (used < area * .75 || used > area * 1.10) continue;
    final top = points[0].distanceTo(points[1]);
    final bottom = points[2].distanceTo(points[3]);
    final left = points[0].distanceTo(points[3]);
    final right = points[1].distanceTo(points[2]);
    if (math.max(top, bottom) / math.min(top, bottom) > 1.9 ||
        math.max(left, right) / math.min(left, right) > 1.9) {
      continue;
    }
    if (used > bestSize) {
      nextSize = bestSize;
      best = points;
      bestSize = used;
    } else if (used > nextSize) {
      nextSize = used;
    }
  }
  return nextSize > bestSize * .7 ? null : best;
}

img.Image? _straighten(img.Image src, List<_Point> points) {
  final a = points[0], b = points[1], c = points[2], d = points[3];
  final width = math.max(a.distanceTo(b), d.distanceTo(c)).round();
  final height = math.max(a.distanceTo(d), b.distanceTo(c)).round();
  if (math.min(width, height) < 32 ||
      math.max(width, height) / math.min(width, height) > 4.5) {
    return null;
  }
  final delta = a - b + c - d;
  final db = b - c, dd = d - c;
  final det = db.x * dd.y - dd.x * db.y;
  if (det.abs() < 1e-6) return null;
  final g = (delta.x * dd.y - dd.x * delta.y) / det;
  final h = (db.x * delta.y - delta.x * db.y) / det;
  if ([1 + g, 1 + h, 1 + g + h].any((n) => n <= .2 || n >= 4)) return null;
  final bx = b.x * (1 + g) - a.x, by = b.y * (1 + g) - a.y;
  final dx = d.x * (1 + h) - a.x, dy = d.y * (1 + h) - a.y;
  final scale = math.min(1.0, 2400 / math.max(width, height));
  final output = img.Image(
    width: (width * scale).round(),
    height: (height * scale).round(),
  );
  for (var y = 0; y < output.height; y++) {
    final v = y / (output.height - 1);
    for (var x = 0; x < output.width; x++) {
      final u = x / (output.width - 1);
      final denominator = g * u + h * v + 1;
      final sx = ((bx * u + dx * v + a.x) / denominator).clamp(
        0.0,
        src.width - 1.0,
      );
      final sy = ((by * u + dy * v + a.y) / denominator).clamp(
        0.0,
        src.height - 1.0,
      );
      output.setPixel(
        x,
        y,
        src.getPixelInterpolate(
          sx,
          sy,
          interpolation: img.Interpolation.linear,
        ),
      );
    }
  }
  return output;
}
