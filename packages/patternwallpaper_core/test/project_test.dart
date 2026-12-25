import 'dart:convert';

import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:test/test.dart';

void main() {
  final project = Project(
    canvas: const Size2(100, 100),
    pieces: [
      PatternPiece(
        source: 'leaf.png',
        width: 50,
        height: 50,
        outline: const [Point2(0, 0), Point2(50, 0), Point2(25, 50)],
      ),
    ],
    type: PatternType.mirror,
    order: PieceOrder.random,
    seed: 3,
    offset: const Point2(1, 2),
  );

  test('round trip ignores unknown fields', () {
    final json = project.toJson()..['extra'] = true;
    final copy = Project.decode(jsonEncode(json));
    expect(copy.encode(), project.encode());
    expect(copy.pieces.single.outline, project.pieces.single.outline);
  });

  test('layout follows the settings', () {
    expect(project.layout(), hasLength(9));
    expect(project.copyWith(offset: const Point2(0, 0)).layout(), hasLength(4));
    expect(project.copyWith(pieces: const []).layout(), isEmpty);
  });

  test('lists cannot be modified', () {
    expect(() => project.pieces.clear(), throwsUnsupportedError);
  });

  test('broken input throws FormatException', () {
    expect(() => Project.decode('{'), throwsFormatException);
    expect(() => Project.decode('[]'), throwsFormatException);
    for (final change in <String, Object?>{
      'version': 2,
      'scale': 0,
      'type': 'spiral',
      'pieces': 'none',
      'seed': 1.5,
    }.entries) {
      final json = project.toJson()..[change.key] = change.value;
      expect(
        () => Project.fromJson(json),
        throwsFormatException,
        reason: change.key,
      );
    }
  });
}
