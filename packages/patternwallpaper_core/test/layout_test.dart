import 'dart:math';

import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

const canvas = Size2(100, 100);
const square = [Size2(50, 50)];

List<(int, int)> cells(List<Placement> list) => [
      for (final p in list) (p.column, p.row),
    ];

void main() {
  test('grid covers the canvas and drops pieces that only touch it', () {
    final result = computeLayout(canvas: canvas, pieces: square);
    expect(cells(result), [(0, 0), (1, 0), (0, 1), (1, 1)]);
    expect(result.first.center, const Point2(25, 25));
    expect(result.last.center, const Point2(75, 75));
  });

  test('offset brings partly visible pieces in', () {
    final result = computeLayout(
      canvas: canvas,
      pieces: square,
      offset: const Point2(10, 0),
    );
    // Centres at x = -15, 35, 85 in two rows.
    expect(result, hasLength(6));
    expect(result.first.center, const Point2(-15, 25));
  });

  test('brick shifts odd rows by half a cell', () {
    final result = computeLayout(
      canvas: canvas,
      pieces: square,
      type: PatternType.brick,
    );
    expect(
      [for (final p in result.where((p) => p.row == 1)) p.center.x],
      [0, 50, 100],
    );
  });

  test('half drop shifts odd columns by half a cell', () {
    final result = computeLayout(
      canvas: canvas,
      pieces: square,
      type: PatternType.halfDrop,
    );
    expect(
      [for (final p in result.where((p) => p.column == 1)) p.center.y],
      [0, 50, 100],
    );
  });

  test('mirror flips every other column and row', () {
    final result = computeLayout(
      canvas: canvas,
      pieces: square,
      type: PatternType.mirror,
    );
    expect(
      [for (final p in result) (p.flipX, p.flipY)],
      [(false, false), (true, false), (false, true), (true, true)],
    );
  });

  test('gap and scale set the pitch', () {
    final result = computeLayout(
      canvas: canvas,
      pieces: const [Size2(10, 10)],
      scale: 2,
      gapX: 30,
      gapY: 30,
    );
    // Cell 20, pitch 50: centres at 10 and 60.
    expect(
      [for (final p in result) p.center],
      const [Point2(10, 10), Point2(60, 10), Point2(10, 60), Point2(60, 60)],
    );
  });

  test('rotated patterns leave no point of the canvas uncovered', () {
    const rotation = 0.7;
    final result = computeLayout(
      canvas: canvas,
      pieces: const [Size2(30, 20)],
      rotation: rotation,
      type: PatternType.brick,
    );
    for (var x = 0.5; x < 100; x += 3) {
      for (var y = 0.5; y < 100; y += 3) {
        final covered = result.any((p) {
          final dx = x - p.center.x;
          final dy = y - p.center.y;
          return (dx * cos(rotation) + dy * sin(rotation)).abs() <= 15.001 &&
              (dy * cos(rotation) - dx * sin(rotation)).abs() <= 10.001;
        });
        expect(covered, isTrue, reason: '($x, $y)');
      }
    }
  });

  group('order', () {
    const three = [Size2(50, 50), Size2(50, 50), Size2(50, 50)];

    test('sequential continues across rows', () {
      final result = computeLayout(canvas: canvas, pieces: three);
      expect([for (final p in result) p.piece], [0, 1, 2, 0]);
    });

    test('row shift offsets each row', () {
      final result = computeLayout(
        canvas: canvas,
        pieces: three,
        order: PieceOrder.rowShift,
      );
      expect([for (final p in result) p.piece], [0, 1, 1, 2]);
    });

    test('random repeats for a seed and survives panning', () {
      Map<(int, int), int> run(Point2 offset) => {
            for (final p in computeLayout(
              canvas: const Size2(400, 400),
              pieces: three,
              order: PieceOrder.random,
              offset: offset,
              random: Random(7),
            ))
              (p.column, p.row): p.piece,
          };
      final still = run(const Point2(0, 0));
      expect(run(const Point2(0, 0)), still);
      final moved = run(const Point2(20, 20));
      for (final key in still.keys.where(moved.containsKey)) {
        expect(moved[key], still[key]);
      }
      expect(still.values.toSet(), {0, 1, 2});
    });

    test('random needs a generator', () {
      expect(
        () => computeLayout(
          canvas: canvas,
          pieces: three,
          order: PieceOrder.random,
        ),
        throwsArgumentError,
      );
    });
  });

  test('rejects invalid input', () {
    expect(
      () => computeLayout(canvas: canvas, pieces: const []),
      throwsArgumentError,
    );
    expect(
      () => computeLayout(canvas: const Size2(0, 1), pieces: square),
      throwsArgumentError,
    );
    expect(
      () => computeLayout(canvas: canvas, pieces: square, scale: 0),
      throwsArgumentError,
    );
    expect(
      () => computeLayout(canvas: canvas, pieces: square, gapX: -50),
      throwsArgumentError,
    );
    expect(
      () => computeLayout(canvas: canvas, pieces: square, scale: 0.001),
      throwsArgumentError,
    );
  });
}
