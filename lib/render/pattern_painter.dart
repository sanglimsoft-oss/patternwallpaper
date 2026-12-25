import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

import 'images.dart';

/// Longest side of a piece in pattern units, so all photos start equally big.
const pieceUnit = 1000.0;

/// Draws the whole wallpaper in canvas pixels.
void paintPattern(
  Canvas canvas,
  Project project,
  Map<String, ui.Image> images,
) {
  final size = Size(project.canvas.width, project.canvas.height);
  final rect = Offset.zero & size;
  canvas.save();
  canvas.clipRect(rect);
  canvas.drawRect(rect, backgroundPaint(project.background, size));
  final paint = Paint()..filterQuality = FilterQuality.medium;
  // Pieces without a picture take no cell, so they leave no holes.
  final drawable = project.copyWith(
    pieces: [
      for (final p in project.pieces)
        if (images.containsKey(p.source)) p,
    ],
  );
  List<Placement> placements;
  try {
    placements = drawable.layout();
  } on ArgumentError catch (e) {
    // Hair-thin pieces or damaged spacing: keep the background, do not crash.
    debugPrint('No layout: $e');
    placements = const [];
  }
  for (final p in placements) {
    final piece = drawable.pieces[p.piece];
    final image = images[piece.source]!;
    canvas.save();
    canvas.translate(p.center.x, p.center.y);
    canvas.rotate(p.rotation);
    canvas.scale(p.scale * (p.flipX ? -1 : 1), p.scale * (p.flipY ? -1 : 1));
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: Offset.zero,
        width: piece.width,
        height: piece.height,
      ),
      paint,
    );
    canvas.restore();
  }
  canvas.restore();
}

Paint backgroundPaint(Background background, Size size) {
  switch (background) {
    case SolidBackground(:final color):
      return Paint()..color = Color(color);
    case LinearGradientBackground(:final stops, :final angle):
      // Same span as LinearGradientBackground.colorAt in the core package.
      final d = Offset(cos(angle), sin(angle));
      final span = size.width * d.dx.abs() + size.height * d.dy.abs();
      final center = size.center(Offset.zero);
      return Paint()
        ..shader = ui.Gradient.linear(
          center - d * (span / 2),
          center + d * (span / 2),
          [for (final s in stops) Color(s.color)],
          [for (final s in stops) s.position],
        );
  }
}

/// Renders the wallpaper [width] pixels wide, keeping the canvas aspect ratio.
Future<ui.Image> renderPattern(
  Project project,
  Map<String, ui.Image> images,
  int width,
) async {
  final factor = width / project.canvas.width;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(factor);
  paintPattern(canvas, project, images);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      width,
      max(1, (project.canvas.height * factor).round()),
    );
  } finally {
    picture.dispose();
  }
}

/// Encodes the wallpaper, retrying smaller when the device cannot manage it.
Future<({Uint8List png, int width, int height})> exportPattern(
  Project project,
  Map<String, ui.Image> images, {
  int multiplier = 1,
  Future<ui.Image> Function(Project, Map<String, ui.Image>, int) render =
      renderPattern,
}) async {
  final full = project.canvas.width * multiplier;
  Object? failure;
  for (final factor in const [1.0, 0.75, 0.5, 0.35]) {
    ui.Image? image;
    try {
      image = await render(project, images, (full * factor).round());
      return (
        png: await encodePng(image),
        width: image.width,
        height: image.height,
      );
    } catch (e) {
      // Out-of-memory surfaces as an Error or an Exception; retry either way.
      failure = e;
    } finally {
      image?.dispose();
    }
  }
  throw StateError('Export failed: $failure');
}

class PatternPainter extends CustomPainter {
  PatternPainter(this.project, this.images);

  final Project project;
  final Map<String, ui.Image> images;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / project.canvas.width);
    paintPattern(canvas, project, images);
  }

  @override
  bool shouldRepaint(PatternPainter old) =>
      old.project != project || old.images != images;
}
