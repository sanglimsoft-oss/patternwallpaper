import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patternwallpaper/features/editor/editor_controller.dart';

void main() {
  test('a new canvas keeps the piece size relative to its width', () {
    final project = Project(
      canvas: const Size2(1000, 2000),
      pieces: [PatternPiece(source: 'a.png', width: 100, height: 100)],
    ).withSizing(0.2, 0.1);

    final wide = project.resizeCanvas(const Size2(2000, 1000));

    expect(wide.canvas.width, 2000);
    expect(wide.sizeFraction, closeTo(0.2, 1e-9));
    expect(wide.gapFraction, closeTo(0.1, 1e-9));
  });
}
