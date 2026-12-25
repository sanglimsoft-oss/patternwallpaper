# patternwallpaper_core

Core logic of the SanglimSoft Pattern Wallpaper app, in pure Dart with no dependencies.

- Grid, brick, half-drop and mirror layouts with gap, scale, rotation and offset
- Several pieces in reading order, shifted per row, or shuffled from a seed
- Lasso geometry: Douglas-Peucker simplification, inside test, bounding box, self-intersection check
- Polygon to anti-aliased, optionally feathered alpha mask
- Simple subject mask for photos with an even background
- Solid and linear-gradient backgrounds, and the `project.json` model

```dart
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

void main() {
  final outline = simplifyPolygon(const [
    Point2(2, 2),
    Point2(60, 4),
    Point2(30, 62),
  ], 1.5);
  final mask = rasterizeMask(outline, width: 64, height: 64, feather: 2);

  final placements = computeLayout(
    canvas: const Size2(1080, 2400),
    pieces: [Size2(mask.width.toDouble(), mask.height.toDouble())],
    type: PatternType.halfDrop,
    scale: 3,
    rotation: 0.3,
  );
  print('${placements.length} copies');
}
```

To draw a `Placement`, centre the piece on the origin, then flip, scale, rotate and move it to `center`.

## Limits

- The package computes geometry and masks; decoding and drawing images is up to your app.
- Cells are as large as the largest piece, so smaller pieces leave space around them.
- A layout is limited to 20,000 cells by default.
- The self-intersection check compares every pair of edges; simplify long strokes first.
- Feathering is a single box blur, not a Gaussian.

## License

Apache-2.0. The SanglimSoft name, app names and icons are not included; see `NOTICE`.
