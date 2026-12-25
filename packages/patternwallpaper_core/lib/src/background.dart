import 'dart:math';

import 'json.dart';

/// What is painted behind the pieces. Colours are 32-bit ARGB integers.
sealed class Background {
  const Background();

  /// Reads a background written by [toJson].
  factory Background.fromJson(Map<String, Object?> json) {
    switch (json['type']) {
      case 'solid':
        return SolidBackground(_color(json['color']));
      case 'linearGradient':
        final stops = [
          for (final item in asList(json['stops'], 'stops'))
            GradientStop._fromJson(asObject(item, 'stop')),
        ];
        final angle = asDouble(json['angle'], 'angle');
        try {
          return LinearGradientBackground(stops: stops, angle: angle);
        } on ArgumentError catch (e) {
          throw FormatException('Invalid gradient: ${e.message}');
        }
      default:
        throw FormatException('Unknown background type: ${json['type']}.');
    }
  }

  /// The colour at point (x, y) of a canvas of the given size.
  int colorAt(double x, double y, double width, double height);

  /// The JSON form of this background.
  Map<String, Object?> toJson();
}

int _color(Object? value) {
  final color = asInt(value, 'color');
  if (color < 0 || color > 0xffffffff) {
    throw const FormatException('"color" must be a 32-bit ARGB value.');
  }
  return color;
}

/// A single colour.
final class SolidBackground extends Background {
  /// Creates a solid background.
  const SolidBackground(this.color) : assert(color >= 0 && color <= 0xffffffff);

  /// ARGB colour.
  final int color;

  /// Returns a copy with another colour.
  SolidBackground copyWith({int? color}) =>
      SolidBackground(color ?? this.color);

  @override
  int colorAt(double x, double y, double width, double height) => color;

  @override
  Map<String, Object?> toJson() => {'type': 'solid', 'color': color};
}

/// A colour at a position between 0 and 1 along a gradient.
final class GradientStop {
  /// Creates a stop.
  const GradientStop(this.position, this.color);

  factory GradientStop._fromJson(Map<String, Object?> json) => GradientStop(
        asDouble(json['position'], 'position'),
        _color(json['color']),
      );

  /// Position from 0 to 1.
  final double position;

  /// ARGB colour.
  final int color;

  Map<String, Object?> _toJson() => {'position': position, 'color': color};
}

/// A linear gradient that spans the whole canvas.
final class LinearGradientBackground extends Background {
  /// Creates a gradient from at least two stops in ascending order.
  ///
  /// [angle] is in radians: 0 runs left to right, pi/2 top to bottom.
  LinearGradientBackground({
    required List<GradientStop> stops,
    this.angle = pi / 2,
  }) : stops = List.unmodifiable(stops) {
    if (stops.length < 2) throw ArgumentError('Needs at least two stops.');
    var last = 0.0;
    for (final s in stops) {
      if (!(s.position >= last && s.position <= 1)) {
        throw ArgumentError('Stop positions must ascend from 0 to 1.');
      }
      if (s.color < 0 || s.color > 0xffffffff) {
        throw ArgumentError('Stop colour is not a 32-bit ARGB value.');
      }
      last = s.position;
    }
    if (!angle.isFinite) throw ArgumentError('Angle must be finite.');
  }

  /// Colour stops in ascending order.
  final List<GradientStop> stops;

  /// Direction in radians.
  final double angle;

  /// Returns a copy with the given values replaced.
  LinearGradientBackground copyWith({
    List<GradientStop>? stops,
    double? angle,
  }) =>
      LinearGradientBackground(
        stops: stops ?? this.stops,
        angle: angle ?? this.angle,
      );

  @override
  int colorAt(double x, double y, double width, double height) {
    final dx = cos(angle);
    final dy = sin(angle);
    final span = width * dx.abs() + height * dy.abs();
    final t = span == 0
        ? 0.0
        : 0.5 + ((x - width / 2) * dx + (y - height / 2) * dy) / span;
    if (t <= stops.first.position) return stops.first.color;
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1];
      final b = stops[i];
      if (t > b.position) continue;
      return _lerp(
          a.color, b.color, (t - a.position) / (b.position - a.position));
    }
    return stops.last.color;
  }

  @override
  Map<String, Object?> toJson() => {
        'type': 'linearGradient',
        'angle': angle,
        'stops': [for (final s in stops) s._toJson()],
      };
}

int _lerp(int a, int b, double t) {
  var out = 0;
  // Multiplication instead of shifts keeps the alpha byte correct on the web.
  for (final unit in const [1, 0x100, 0x10000, 0x1000000]) {
    final ca = a ~/ unit % 256;
    final cb = b ~/ unit % 256;
    out += (ca + (cb - ca) * t).round() * unit;
  }
  return out;
}
