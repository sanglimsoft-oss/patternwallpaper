import 'dart:math';

import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

void main() {
  final gradient = LinearGradientBackground(
    stops: const [GradientStop(0, 0xff000000), GradientStop(1, 0xff0000ff)],
    angle: 0,
  );

  test('gradient interpolates along its direction', () {
    expect(gradient.colorAt(0, 0, 100, 50), 0xff000000);
    expect(gradient.colorAt(50, 49, 100, 50), 0xff000080);
    expect(gradient.colorAt(100, 0, 100, 50), 0xff0000ff);
    final down = gradient.copyWith(angle: pi / 2);
    expect(down.colorAt(99, 50, 100, 50), 0xff0000ff);
  });

  test('JSON round trip', () {
    final copy = Background.fromJson(gradient.toJson());
    expect(copy.toJson(), gradient.toJson());
    expect(
      Background.fromJson(const {'type': 'solid', 'color': 5}).toJson(),
      {'type': 'solid', 'color': 5},
    );
  });

  test('rejects broken input', () {
    for (final json in <Map<String, Object?>>[
      {'type': 'image'},
      {'type': 'solid', 'color': -1},
      {'type': 'linearGradient', 'angle': 0, 'stops': <Object?>[]},
    ]) {
      expect(() => Background.fromJson(json), throwsFormatException);
    }
    expect(
      () => LinearGradientBackground(stops: const [GradientStop(0, 0)]),
      throwsArgumentError,
    );
  });
}
