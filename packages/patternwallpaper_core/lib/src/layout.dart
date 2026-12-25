import 'dart:math';

import 'geometry.dart';

/// How cells of the pattern are arranged.
enum PatternType {
  /// Straight rows and columns.
  grid,

  /// Every other row is shifted right by half a cell.
  brick,

  /// Every other column is shifted down by half a cell.
  halfDrop,

  /// A grid where every other column and row is flipped.
  mirror,
}

/// Which piece goes into which cell when there are several.
enum PieceOrder {
  /// Reading order: the sequence continues from one row into the next.
  sequential,

  /// Each row starts a fixed number of pieces later than the row above.
  rowShift,

  /// A seeded shuffle that stays put while the pattern is moved.
  random,
}

/// Where and how to draw one copy of a piece.
///
/// Apply to a piece centred on the origin in this order: flip, scale, rotate,
/// then translate to [center].
final class Placement {
  /// Creates a placement.
  const Placement({
    required this.piece,
    required this.column,
    required this.row,
    required this.center,
    required this.rotation,
    required this.scale,
    this.flipX = false,
    this.flipY = false,
  });

  /// Index into the list of piece sizes.
  final int piece;

  /// Lattice column, which may be negative.
  final int column;

  /// Lattice row, which may be negative.
  final int row;

  /// Centre of the piece on the canvas.
  final Point2 center;

  /// Clockwise rotation on screen, in radians.
  final double rotation;

  /// Uniform scale factor.
  final double scale;

  /// Whether the piece is mirrored left to right.
  final bool flipX;

  /// Whether the piece is mirrored top to bottom.
  final bool flipY;
}

/// Computes every copy needed to cover a canvas with a repeating pattern.
///
/// All cells are as large as the largest piece plus the gap, and each piece is
/// centred in its cell. Without [rotation] and [offset] the top-left cell
/// starts at the canvas origin. [rotation] turns the whole pattern around the
/// canvas centre. Only copies that overlap the canvas are returned, sorted by
/// row and then column.
///
/// [random] is required for [PieceOrder.random]; pass a freshly seeded
/// generator to get the same result again. Throws [ArgumentError] for invalid
/// input or when more than [maxCells] cells would have to be visited.
List<Placement> computeLayout({
  required Size2 canvas,
  required List<Size2> pieces,
  PatternType type = PatternType.grid,
  double gapX = 0,
  double gapY = 0,
  double scale = 1,
  double rotation = 0,
  Point2 offset = const Point2(0, 0),
  PieceOrder order = PieceOrder.sequential,
  int rowShift = 1,
  Random? random,
  int maxCells = 20000,
}) {
  if (!canvas.isPositive) throw ArgumentError.value(canvas, 'canvas');
  if (pieces.isEmpty || !pieces.every((p) => p.isPositive)) {
    throw ArgumentError.value(pieces, 'pieces');
  }
  if (!(scale > 0 && scale.isFinite)) throw ArgumentError.value(scale, 'scale');
  if (![gapX, gapY, rotation, offset.x, offset.y].every((v) => v.isFinite)) {
    throw ArgumentError('Gap, rotation and offset must be finite.');
  }
  if (order == PieceOrder.random && random == null) {
    throw ArgumentError.notNull('random');
  }

  final cellW = pieces.map((p) => p.width).reduce(max) * scale;
  final cellH = pieces.map((p) => p.height).reduce(max) * scale;
  final pitchX = cellW + gapX * 1.0;
  final pitchY = cellH + gapY * 1.0;
  if (pitchX <= 0 || pitchY <= 0) {
    throw ArgumentError('A negative gap must be smaller than the cell.');
  }

  final cos0 = cos(rotation);
  final sin0 = sin(rotation);
  final cx = canvas.width / 2;
  final cy = canvas.height / 2;
  final originX = cellW / 2 + offset.x;
  final originY = cellH / 2 + offset.y;

  // Canvas corners in the unrotated pattern frame.
  final corners = [
    for (final (x, y) in [(-cx, -cy), (cx, -cy), (cx, cy), (-cx, cy)])
      Point2(cx + x * cos0 + y * sin0, cy - x * sin0 + y * cos0),
  ];
  final minX = corners.map((p) => p.x).reduce(min) - cellW / 2;
  final maxX = corners.map((p) => p.x).reduce(max) + cellW / 2;
  final minY = corners.map((p) => p.y).reduce(min) - cellH / 2;
  final maxY = corners.map((p) => p.y).reduce(max) + cellH / 2;

  final firstColumnD = (minX - originX) / pitchX - 1;
  final lastColumnD = (maxX - originX) / pitchX + 1;
  final firstRowD = (minY - originY) / pitchY - 1;
  final lastRowD = (maxY - originY) / pitchY + 1;
  final cells = (lastColumnD - firstColumnD + 1) * (lastRowD - firstRowD + 1);
  if (!(cells <= maxCells)) {
    throw ArgumentError('The pattern needs more than $maxCells cells.');
  }

  final columnsAcross = max(1, (canvas.width / pitchX).ceil());
  final seed = order == PieceOrder.random ? random!.nextInt(0x7fffffff) : 0;
  final count = pieces.length;

  final result = <Placement>[];
  for (var row = firstRowD.floor(); row <= lastRowD.ceil(); row++) {
    for (var col = firstColumnD.floor(); col <= lastColumnD.ceil(); col++) {
      var x = originX + col * pitchX;
      var y = originY + row * pitchY;
      if (type == PatternType.brick && row.isOdd) x += pitchX / 2;
      if (type == PatternType.halfDrop && col.isOdd) y += pitchY / 2;
      final center = Point2(
        cx + (x - cx) * cos0 - (y - cy) * sin0,
        cy + (x - cx) * sin0 + (y - cy) * cos0,
      );
      final index = switch (order) {
        PieceOrder.sequential => (row * columnsAcross + col) % count,
        PieceOrder.rowShift => (col + row * rowShift) % count,
        PieceOrder.random => _cellHash(seed, col, row) % count,
      };
      final size = pieces[index];
      if (!_overlaps(
        center,
        size.width * scale / 2,
        size.height * scale / 2,
        cos0,
        sin0,
        canvas,
      )) {
        continue;
      }
      result.add(
        Placement(
          piece: index,
          column: col,
          row: row,
          center: center,
          rotation: rotation,
          scale: scale,
          flipX: type == PatternType.mirror && col.isOdd,
          flipY: type == PatternType.mirror && row.isOdd,
        ),
      );
    }
  }
  return List.unmodifiable(result);
}

/// Separating-axis test; merely touching an edge does not count as visible.
bool _overlaps(
  Point2 c,
  double halfW,
  double halfH,
  double cos0,
  double sin0,
  Size2 canvas,
) {
  const eps = 1e-7;
  final cx = canvas.width / 2;
  final cy = canvas.height / 2;
  final dx = c.x - cx;
  final dy = c.y - cy;
  final ac = cos0.abs();
  final as_ = sin0.abs();
  return dx.abs() < cx + halfW * ac + halfH * as_ - eps &&
      dy.abs() < cy + halfW * as_ + halfH * ac - eps &&
      (dx * cos0 + dy * sin0).abs() < halfW + cx * ac + cy * as_ - eps &&
      (dy * cos0 - dx * sin0).abs() < halfH + cx * as_ + cy * ac - eps;
}

/// Mixes a seed and a cell into 30 bits, using only operations that behave the
/// same on native and JavaScript targets.
int _cellHash(int seed, int column, int row) {
  var h = seed & 0x3fffffff;
  for (final v in [column, row]) {
    h = (h ^ (v & 0x3fffffff)) & 0x3fffffff;
    h = _mul(h ^ (h >> 15), 0x2c1b3c6d);
    h = _mul(h ^ (h >> 13), 0x297a2d39);
    h ^= h >> 16;
  }
  return h;
}

int _mul(int a, int b) =>
    ((a & 0xffff) * b + ((((a >> 16) * b) & 0x3fff) << 16)) & 0x3fffffff;
