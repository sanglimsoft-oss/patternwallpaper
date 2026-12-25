import 'dart:math';
import 'dart:typed_data';

import 'geometry.dart';

/// An 8-bit alpha mask stored row by row.
final class AlphaMask {
  AlphaMask._(this.width, this.height, this.alpha);

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;

  /// One byte per pixel, 0 outside and 255 inside. Read-only.
  final Uint8List alpha;

  /// The alpha value at column [x] and row [y].
  int at(int x, int y) {
    RangeError.checkValidIndex(x, null, 'x', width);
    RangeError.checkValidIndex(y, null, 'y', height);
    return alpha[y * width + x];
  }
}

const _subRows = 4;

/// Renders a polygon into an anti-aliased alpha mask with the even-odd rule.
///
/// Coordinates are pixel edges: pixel (0, 0) covers the square from (0, 0) to
/// (1, 1). A [feather] radius above zero softens the outline further with a
/// box blur; the mask border is extended outwards while blurring.
AlphaMask rasterizeMask(
  List<Point2> polygon, {
  required int width,
  required int height,
  int feather = 0,
}) {
  if (width <= 0 || height <= 0 || width > (1 << 26) ~/ height) {
    throw ArgumentError('Invalid mask size ${width}x$height.');
  }
  if (feather < 0) throw ArgumentError.value(feather, 'feather');
  if (polygon.length < 3 ||
      !polygon.every((p) => p.x.isFinite && p.y.isFinite)) {
    throw ArgumentError.value(polygon, 'polygon');
  }

  var alpha = Uint8List(width * height);
  final row = Float64List(width);
  final crossings = <double>[];
  for (var y = 0; y < height; y++) {
    row.fillRange(0, width, 0);
    for (var s = 0; s < _subRows; s++) {
      final sy = y + (s + 0.5) / _subRows;
      crossings.clear();
      for (var i = 0; i < polygon.length; i++) {
        final a = polygon[i];
        final b = polygon[(i + 1) % polygon.length];
        if ((a.y <= sy) != (b.y <= sy)) {
          crossings.add(a.x + (sy - a.y) / (b.y - a.y) * (b.x - a.x));
        }
      }
      crossings.sort();
      for (var k = 0; k + 1 < crossings.length; k += 2) {
        final from = crossings[k].clamp(0.0, width.toDouble());
        final to = crossings[k + 1].clamp(0.0, width.toDouble());
        for (var x = from.floor(); x < to.ceil(); x++) {
          row[x] += min(to, x + 1.0) - max(from, x.toDouble());
        }
      }
    }
    for (var x = 0; x < width; x++) {
      alpha[y * width + x] = (row[x] * 255 / _subRows).round().clamp(0, 255);
    }
  }

  if (feather > 0) {
    alpha = _blur(alpha, height, width, width, 1, feather);
    alpha = _blur(alpha, width, height, 1, width, feather);
  }
  return AlphaMask._(width, height, alpha.asUnmodifiableView());
}

/// One-dimensional sliding-window box blur over [lines] lines of [length].
Uint8List _blur(
  Uint8List source,
  int lines,
  int length,
  int lineStep,
  int step,
  int radius,
) {
  final out = Uint8List(source.length);
  final window = 2 * radius + 1;
  for (var line = 0; line < lines; line++) {
    final base = line * lineStep;
    int sample(int i) => source[base + i.clamp(0, length - 1) * step];
    var sum = 0;
    for (var i = -radius; i <= radius; i++) {
      sum += sample(i);
    }
    for (var i = 0; i < length; i++) {
      out[base + i * step] = (sum + radius) ~/ window;
      sum += sample(i + radius + 1) - sample(i - radius);
    }
  }
  return out;
}
