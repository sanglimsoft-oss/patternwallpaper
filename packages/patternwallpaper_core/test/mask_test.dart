import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

List<Point2> box(double l, double t, double r, double b) => [
      Point2(l, t),
      Point2(r, t),
      Point2(r, b),
      Point2(l, b),
    ];

void main() {
  test('pixel aligned square is hard edged', () {
    final mask = rasterizeMask(box(1, 1, 3, 3), width: 4, height: 4);
    expect(mask.alpha, [
      0, 0, 0, 0, //
      0, 255, 255, 0, //
      0, 255, 255, 0, //
      0, 0, 0, 0,
    ]);
  });

  test('half covered pixels are half transparent', () {
    final mask = rasterizeMask(box(0.5, 0, 2, 0.5), width: 2, height: 1);
    // Coverage 0.25 and 0.5 of 255.
    expect(mask.alpha, [64, 128]);
  });

  test('outline outside the mask is clipped', () {
    final mask = rasterizeMask(box(-10, -10, 10, 10), width: 3, height: 2);
    expect(mask.alpha, everyElement(255));
  });

  test('feather ramps the edge', () {
    final mask = rasterizeMask(
      box(0, 0, 3, 5),
      width: 6,
      height: 5,
      feather: 1,
    );
    expect([
      for (var x = 0; x < 6; x++) mask.at(x, 2)
    ], [
      255,
      255,
      170,
      85,
      0,
      0,
    ]);
  });

  test('rejects invalid input and coordinates', () {
    final square = box(0, 0, 1, 1);
    expect(
      () => rasterizeMask(square, width: 0, height: 1),
      throwsArgumentError,
    );
    expect(
      () => rasterizeMask(square, width: 1, height: 1, feather: -1),
      throwsArgumentError,
    );
    expect(
      () => rasterizeMask(const [Point2(0, 0)], width: 1, height: 1),
      throwsArgumentError,
    );
    final mask = rasterizeMask(square, width: 1, height: 1);
    expect(() => mask.at(1, 0), throwsRangeError);
  });
}
