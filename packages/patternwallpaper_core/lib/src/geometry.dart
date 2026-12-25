import 'dart:math';

/// An immutable point in canvas or image pixels, with y growing downwards.
final class Point2 {
  /// Creates a point.
  const Point2(this.x, this.y);

  /// Horizontal coordinate.
  final double x;

  /// Vertical coordinate.
  final double y;

  /// Returns a copy with the given coordinates replaced.
  Point2 copyWith({double? x, double? y}) => Point2(x ?? this.x, y ?? this.y);

  /// Distance to [other].
  double distanceTo(Point2 other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) =>
      other is Point2 && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Point2($x, $y)';
}

/// An immutable width and height.
final class Size2 {
  /// Creates a size.
  const Size2(this.width, this.height);

  /// Width in pixels.
  final double width;

  /// Height in pixels.
  final double height;

  /// Whether both sides are finite and greater than zero.
  bool get isPositive =>
      width.isFinite && height.isFinite && width > 0 && height > 0;

  @override
  bool operator ==(Object other) =>
      other is Size2 && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'Size2($width, $height)';
}

/// An immutable axis-aligned rectangle.
final class Rect2 {
  /// Creates a rectangle from its edges.
  const Rect2(this.left, this.top, this.right, this.bottom);

  /// Left edge.
  final double left;

  /// Top edge.
  final double top;

  /// Right edge.
  final double right;

  /// Bottom edge.
  final double bottom;

  /// Horizontal extent.
  double get width => right - left;

  /// Vertical extent.
  double get height => bottom - top;

  @override
  bool operator ==(Object other) =>
      other is Rect2 &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() => 'Rect2($left, $top, $right, $bottom)';
}
