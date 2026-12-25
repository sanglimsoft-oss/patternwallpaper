import 'dart:typed_data';

import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

Uint8List _image(int size, bool Function(int x, int y) subject) {
  final out = Uint8List(size * size * 4);
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final v = subject(x, y) ? 20 : 240;
      out.setAll((y * size + x) * 4, [v, v, v, 255]);
    }
  }
  return out;
}

void main() {
  test('separates a dark square from a light background', () {
    final image = _image(40, (x, y) => x >= 10 && x < 30 && y >= 10 && y < 30);
    final mask = backgroundMask(image, width: 40, height: 40)!;
    expect(mask[20 * 40 + 20], 255);
    expect(mask[0], 0);
    expect(mask[20 * 40 + 5], 0);
  });

  test('drops small specks', () {
    final image = _image(
      40,
      (x, y) => (x >= 10 && x < 30 && y >= 10 && y < 30) || (x == 3 && y == 3),
    );
    expect(backgroundMask(image, width: 40, height: 40)![3 * 40 + 3], 0);
  });

  test('gives up on a flat image', () {
    final image = _image(20, (x, y) => false);
    expect(backgroundMask(image, width: 20, height: 20), isNull);
  });
}
