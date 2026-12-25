import 'dart:convert';
import 'dart:math';

import 'background.dart';
import 'geometry.dart';
import 'json.dart';
import 'layout.dart';

/// A cut-out piece: the photo it comes from and its lasso outline.
final class PatternPiece {
  /// Creates a piece.
  PatternPiece({
    required this.source,
    required this.width,
    required this.height,
    List<Point2> outline = const [],
  }) : outline = List.unmodifiable(outline) {
    if (!Size2(width, height).isPositive) {
      throw ArgumentError('Piece size must be positive.');
    }
  }

  factory PatternPiece._fromJson(Map<String, Object?> json) {
    final outline = <Point2>[];
    for (final item in asList(json['outline'] ?? const [], 'outline')) {
      final pair = asList(item, 'point');
      if (pair.length != 2) {
        throw const FormatException('A point needs two numbers.');
      }
      outline.add(Point2(asDouble(pair[0], 'x'), asDouble(pair[1], 'y')));
    }
    return PatternPiece(
      source: asString(json['source'], 'source'),
      width: asDouble(json['width'], 'width'),
      height: asDouble(json['height'], 'height'),
      outline: outline,
    );
  }

  /// Name of the source image, as understood by the app.
  final String source;

  /// Width of the cut-out in pixels.
  final double width;

  /// Height of the cut-out in pixels.
  final double height;

  /// Outline in source image pixels; empty for an uncut image.
  final List<Point2> outline;

  /// Returns a copy with the given values replaced.
  PatternPiece copyWith({
    String? source,
    double? width,
    double? height,
    List<Point2>? outline,
  }) =>
      PatternPiece(
        source: source ?? this.source,
        width: width ?? this.width,
        height: height ?? this.height,
        outline: outline ?? this.outline,
      );

  Map<String, Object?> _toJson() => {
        'source': source,
        'width': width,
        'height': height,
        'outline': [
          for (final p in outline) [p.x, p.y],
        ],
      };
}

/// A saved wallpaper, stored as `project.json`.
final class Project {
  /// Creates a project.
  Project({
    required this.canvas,
    List<PatternPiece> pieces = const [],
    this.type = PatternType.grid,
    this.gapX = 0,
    this.gapY = 0,
    this.scale = 1,
    this.rotation = 0,
    this.offset = const Point2(0, 0),
    this.order = PieceOrder.sequential,
    this.rowShift = 1,
    this.seed = 0,
    this.background = const SolidBackground(0xffffffff),
  }) : pieces = List.unmodifiable(pieces) {
    if (!canvas.isPositive) throw ArgumentError('Canvas must be positive.');
    if (!(scale > 0 && scale.isFinite)) {
      throw ArgumentError('Scale must be positive.');
    }
    if (![gapX, gapY, rotation, offset.x, offset.y].every((v) => v.isFinite)) {
      throw ArgumentError('Gap, rotation and offset must be finite.');
    }
  }

  /// Reads a project written by [toJson]; unknown fields are ignored.
  factory Project.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw FormatException('Unsupported version: ${json['version']}.');
    }
    final canvas = asObject(json['canvas'], 'canvas');
    try {
      return Project(
        canvas: Size2(
          asDouble(canvas['width'], 'width'),
          asDouble(canvas['height'], 'height'),
        ),
        pieces: [
          for (final item in asList(json['pieces'], 'pieces'))
            PatternPiece._fromJson(asObject(item, 'piece')),
        ],
        type: asEnum(PatternType.values, json['type'], 'type'),
        gapX: asDouble(json['gapX'], 'gapX'),
        gapY: asDouble(json['gapY'], 'gapY'),
        scale: asDouble(json['scale'], 'scale'),
        rotation: asDouble(json['rotation'], 'rotation'),
        offset: Point2(
          asDouble(json['offsetX'], 'offsetX'),
          asDouble(json['offsetY'], 'offsetY'),
        ),
        order: asEnum(PieceOrder.values, json['order'], 'order'),
        rowShift: asInt(json['rowShift'], 'rowShift'),
        seed: asInt(json['seed'], 'seed'),
        background: Background.fromJson(
          asObject(json['background'], 'background'),
        ),
      );
    } on ArgumentError catch (e) {
      throw FormatException('Invalid project: ${e.message}');
    }
  }

  /// Parses the text of a `project.json` file.
  factory Project.decode(String text) =>
      Project.fromJson(asObject(jsonDecode(text), 'project'));

  /// Wallpaper size in pixels.
  final Size2 canvas;

  /// Cut-out pieces in pattern order.
  final List<PatternPiece> pieces;

  /// Cell arrangement.
  final PatternType type;

  /// Horizontal gap between cells.
  final double gapX;

  /// Vertical gap between cells.
  final double gapY;

  /// Uniform piece scale.
  final double scale;

  /// Pattern rotation in radians.
  final double rotation;

  /// Pattern translation in canvas pixels.
  final Point2 offset;

  /// Piece ordering.
  final PieceOrder order;

  /// Pieces skipped per row for [PieceOrder.rowShift].
  final int rowShift;

  /// Seed for [PieceOrder.random].
  final int seed;

  /// Background paint.
  final Background background;

  /// Placements for the current settings; empty when there are no pieces.
  List<Placement> layout() => pieces.isEmpty
      ? const []
      : computeLayout(
          canvas: canvas,
          pieces: [for (final p in pieces) Size2(p.width, p.height)],
          type: type,
          gapX: gapX,
          gapY: gapY,
          scale: scale,
          rotation: rotation,
          offset: offset,
          order: order,
          rowShift: rowShift,
          random: Random(seed),
        );

  /// Returns a copy with the given values replaced.
  Project copyWith({
    Size2? canvas,
    List<PatternPiece>? pieces,
    PatternType? type,
    double? gapX,
    double? gapY,
    double? scale,
    double? rotation,
    Point2? offset,
    PieceOrder? order,
    int? rowShift,
    int? seed,
    Background? background,
  }) =>
      Project(
        canvas: canvas ?? this.canvas,
        pieces: pieces ?? this.pieces,
        type: type ?? this.type,
        gapX: gapX ?? this.gapX,
        gapY: gapY ?? this.gapY,
        scale: scale ?? this.scale,
        rotation: rotation ?? this.rotation,
        offset: offset ?? this.offset,
        order: order ?? this.order,
        rowShift: rowShift ?? this.rowShift,
        seed: seed ?? this.seed,
        background: background ?? this.background,
      );

  /// The JSON form, with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'canvas': {'width': canvas.width, 'height': canvas.height},
        'pieces': [for (final p in pieces) p._toJson()],
        'type': type.name,
        'gapX': gapX,
        'gapY': gapY,
        'scale': scale,
        'rotation': rotation,
        'offsetX': offset.x,
        'offsetY': offset.y,
        'order': order.name,
        'rowShift': rowShift,
        'seed': seed,
        'background': background.toJson(),
      };

  /// The text to store in `project.json`.
  String encode() => jsonEncode(toJson());
}
