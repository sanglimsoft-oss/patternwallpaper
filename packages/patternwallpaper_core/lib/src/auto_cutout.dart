import 'dart:math';
import 'dart:typed_data';

/// Guesses a subject mask for a photo with a fairly even background.
///
/// [rgba] holds 4 bytes per pixel, row by row. Colours that dominate the image
/// border are treated as background and flooded inwards from the edges, then
/// small specks are dropped and the edge is softened by one pixel.
///
/// [tolerance] is the colour distance (0 to 441) still counted as background.
/// Returns one byte per pixel (255 = subject), or null when the result would be
/// almost nothing or almost everything.
Uint8List? backgroundMask(
  Uint8List rgba, {
  required int width,
  required int height,
  double tolerance = 40,
}) {
  if (width < 3 || height < 3 || rgba.length != width * height * 4) {
    throw ArgumentError('Invalid image ${width}x$height.');
  }
  final count = width * height;
  final border = <int>[
    for (var x = 0; x < width; x++) ...[x, count - width + x],
    for (var y = 1; y < height - 1; y++) ...[y * width, y * width + width - 1],
  ];

  // Dominant border colours, from a coarse 4-bit-per-channel histogram.
  final bins = <int, List<int>>{};
  for (final i in border) {
    final p = i * 4;
    final key =
        (rgba[p] >> 4) << 8 | (rgba[p + 1] >> 4) << 4 | (rgba[p + 2] >> 4);
    final bin = bins.putIfAbsent(key, () => [0, 0, 0, 0]);
    bin[0]++;
    bin[1] += rgba[p];
    bin[2] += rgba[p + 1];
    bin[3] += rgba[p + 2];
  }
  final sorted = bins.values.toList()..sort((a, b) => b[0].compareTo(a[0]));
  final colors = <List<int>>[];
  var covered = 0;
  for (final b in sorted.take(12)) {
    colors.add([b[1] ~/ b[0], b[2] ~/ b[0], b[3] ~/ b[0]]);
    covered += b[0];
    if (covered >= border.length * 0.85) break;
  }

  final limit = tolerance * tolerance;
  bool isBackground(int i) {
    final p = i * 4;
    for (final c in colors) {
      final r = rgba[p] - c[0];
      final g = rgba[p + 1] - c[1];
      final b = rgba[p + 2] - c[2];
      if (r * r + g * g + b * b <= limit) return true;
    }
    return false;
  }

  final mask = Uint8List(count)..fillRange(0, count, 255);
  final stack = Int32List(count);
  var top = 0;
  void clear(int i) {
    if (mask[i] == 255 && isBackground(i)) {
      mask[i] = 0;
      stack[top++] = i;
    }
  }

  border.forEach(clear);
  while (top > 0) {
    final i = stack[--top];
    final x = i % width;
    if (x > 0) clear(i - 1);
    if (x < width - 1) clear(i + 1);
    if (i >= width) clear(i - width);
    if (i < count - width) clear(i + width);
  }

  // Keep only regions that are at least 5% as large as the largest one.
  final labels = Int32List(count);
  final sizes = <int>[0];
  for (var start = 0; start < count; start++) {
    if (mask[start] == 0 || labels[start] != 0) continue;
    final label = sizes.length;
    var size = 0;
    void visit(int i) {
      if (mask[i] != 0 && labels[i] == 0) {
        labels[i] = label;
        stack[top++] = i;
      }
    }

    visit(start);
    while (top > 0) {
      final i = stack[--top];
      size++;
      final x = i % width;
      if (x > 0) visit(i - 1);
      if (x < width - 1) visit(i + 1);
      if (i >= width) visit(i - width);
      if (i < count - width) visit(i + width);
    }
    sizes.add(size);
  }
  final largest = sizes.reduce(max);
  var kept = 0;
  for (var i = 0; i < count; i++) {
    if (mask[i] == 0) continue;
    if (sizes[labels[i]] * 20 < largest) {
      mask[i] = 0;
    } else {
      kept++;
    }
  }
  if (kept < count * 0.01 || kept > count * 0.99) return null;

  final soft = Uint8List(count);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final sx = (x + dx).clamp(0, width - 1);
          final sy = (y + dy).clamp(0, height - 1);
          sum += mask[sy * width + sx];
        }
      }
      soft[y * width + x] = (sum + 4) ~/ 9;
    }
  }
  return soft;
}
