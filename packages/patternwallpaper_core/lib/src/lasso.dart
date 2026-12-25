import 'dart:math';

import 'geometry.dart';

/// Simplifies an open polyline with the Douglas-Peucker algorithm.
///
/// Points closer than [tolerance] to the simplified line are dropped. Both
/// ends are always kept.
List<Point2> simplifyPolyline(List<Point2> points, double tolerance) {
  if (!(tolerance >= 0)) throw ArgumentError.value(tolerance, 'tolerance');
  if (points.length < 3) return List.of(points);
  final keep = List<bool>.filled(points.length, false);
  keep.first = keep.last = true;
  // An explicit stack avoids deep recursion on long freehand strokes.
  final stack = [(0, points.length - 1)];
  while (stack.isNotEmpty) {
    final (start, end) = stack.removeLast();
    var farthest = -1;
    var distance = tolerance;
    for (var i = start + 1; i < end; i++) {
      final d = _segmentDistance(points[i], points[start], points[end]);
      if (d > distance) {
        farthest = i;
        distance = d;
      }
    }
    if (farthest < 0) continue;
    keep[farthest] = true;
    stack
      ..add((start, farthest))
      ..add((farthest, end));
  }
  return [
    for (var i = 0; i < points.length; i++)
      if (keep[i]) points[i],
  ];
}

/// Simplifies a closed outline such as a finished lasso stroke.
///
/// The result does not repeat the first point. It can have fewer than three
/// points when the whole outline is within [tolerance] of a line.
List<Point2> simplifyPolygon(List<Point2> points, double tolerance) {
  if (!(tolerance >= 0)) throw ArgumentError.value(tolerance, 'tolerance');
  final ring = normalizeRing(points);
  if (ring.length < 4) return ring;
  var split = 1;
  for (var i = 2; i < ring.length; i++) {
    if (ring[i].distanceTo(ring[0]) > ring[split].distanceTo(ring[0])) {
      split = i;
    }
  }
  final first = simplifyPolyline(ring.sublist(0, split + 1), tolerance);
  final second = simplifyPolyline([
    ...ring.sublist(split),
    ring[0],
  ], tolerance);
  return [...first, ...second.sublist(1, second.length - 1)];
}

/// Removes consecutive duplicates, including a closing copy of the first point.
List<Point2> normalizeRing(List<Point2> points) {
  final ring = <Point2>[];
  for (final p in points) {
    if (ring.isEmpty || ring.last != p) ring.add(p);
  }
  while (ring.length > 1 && ring.first == ring.last) {
    ring.removeLast();
  }
  return ring;
}

/// The smallest axis-aligned rectangle holding all [points].
Rect2 boundingBox(List<Point2> points) {
  if (points.isEmpty) throw ArgumentError.value(points, 'points', 'is empty');
  var left = points.first.x, right = points.first.x;
  var top = points.first.y, bottom = points.first.y;
  for (final p in points) {
    left = min(left, p.x);
    right = max(right, p.x);
    top = min(top, p.y);
    bottom = max(bottom, p.y);
  }
  return Rect2(left, top, right, bottom);
}

/// Even-odd inside test; points on the outline count as inside.
bool polygonContains(List<Point2> polygon, Point2 p) {
  if (polygon.length < 3) return false;
  var inside = false;
  for (var i = 0; i < polygon.length; i++) {
    final a = polygon[i];
    final b = polygon[(i + 1) % polygon.length];
    if (_segmentDistance(p, a, b) < 1e-9) return true;
    if ((a.y > p.y) != (b.y > p.y) &&
        p.x < a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)) {
      inside = !inside;
    }
  }
  return inside;
}

/// Whether a closed outline crosses or touches itself.
///
/// Compares every pair of edges, so simplify long strokes first.
bool isSelfIntersecting(List<Point2> polygon) {
  final ring = normalizeRing(polygon);
  final n = ring.length;
  if (n < 3) return false;
  for (var i = 0; i < n; i++) {
    final a = ring[i], b = ring[(i + 1) % n], c = ring[(i + 2) % n];
    // Neighbouring edges only overlap when the outline doubles back.
    if (_cross(a, b, c) == 0 &&
        (b.x - a.x) * (c.x - b.x) + (b.y - a.y) * (c.y - b.y) < 0) {
      return true;
    }
    for (var j = i + 2; j < n; j++) {
      if (i == 0 && j == n - 1) continue;
      if (_segmentsTouch(a, b, ring[j], ring[(j + 1) % n])) return true;
    }
  }
  return false;
}

double _cross(Point2 o, Point2 a, Point2 b) =>
    (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

bool _segmentsTouch(Point2 a, Point2 b, Point2 c, Point2 d) {
  final d1 = _cross(c, d, a).sign;
  final d2 = _cross(c, d, b).sign;
  final d3 = _cross(a, b, c).sign;
  final d4 = _cross(a, b, d).sign;
  if (d1 * d2 < 0 && d3 * d4 < 0) return true;
  bool within(Point2 p, Point2 q, Point2 r) =>
      r.x >= min(p.x, q.x) &&
      r.x <= max(p.x, q.x) &&
      r.y >= min(p.y, q.y) &&
      r.y <= max(p.y, q.y);
  return (d1 == 0 && within(c, d, a)) ||
      (d2 == 0 && within(c, d, b)) ||
      (d3 == 0 && within(a, b, c)) ||
      (d4 == 0 && within(a, b, d));
}

double _segmentDistance(Point2 p, Point2 a, Point2 b) {
  final dx = b.x - a.x;
  final dy = b.y - a.y;
  final length2 = dx * dx + dy * dy;
  if (length2 == 0) return p.distanceTo(a);
  final t = (((p.x - a.x) * dx + (p.y - a.y) * dy) / length2).clamp(0.0, 1.0);
  return p.distanceTo(Point2(a.x + t * dx, a.y + t * dy));
}
