import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

const square = [Point2(0, 0), Point2(10, 0), Point2(10, 10), Point2(0, 10)];

void main() {
  test('polyline keeps only points beyond the tolerance', () {
    const line = [Point2(0, 0), Point2(5, 1), Point2(10, 0)];
    expect(simplifyPolyline(line, 1.5), const [Point2(0, 0), Point2(10, 0)]);
    expect(simplifyPolyline(line, 0.5), line);
    expect(() => simplifyPolyline(line, -1), throwsArgumentError);
  });

  test('polygon drops points on its sides and the closing copy', () {
    const outline = [
      Point2(0, 0),
      Point2(5, 0),
      Point2(10, 0),
      Point2(10, 5),
      Point2(10, 10),
      Point2(0, 10),
      Point2(0, 5),
      Point2(0, 0),
    ];
    expect(simplifyPolygon(outline, 0.1), square);
  });

  test('contains includes the outline', () {
    expect(polygonContains(square, const Point2(5, 5)), isTrue);
    expect(polygonContains(square, const Point2(10, 5)), isTrue);
    expect(polygonContains(square, const Point2(11, 5)), isFalse);
    expect(polygonContains(const [Point2(0, 0)], const Point2(0, 0)), isFalse);
  });

  test('bounding box', () {
    expect(
      boundingBox(const [Point2(3, -2), Point2(-1, 4), Point2(2, 2)]),
      const Rect2(-1, -2, 3, 4),
    );
    expect(() => boundingBox(const []), throwsArgumentError);
  });

  test('self intersection', () {
    expect(isSelfIntersecting(square), isFalse);
    const bowtie = [Point2(0, 0), Point2(10, 10), Point2(10, 0), Point2(0, 10)];
    expect(isSelfIntersecting(bowtie), isTrue);
    const spike = [Point2(0, 0), Point2(10, 0), Point2(5, 0), Point2(5, 5)];
    expect(isSelfIntersecting(spike), isTrue);
  });
}
