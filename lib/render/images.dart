import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Longest side a photo is decoded at.
const maxPhotoSide = 1600;

/// Decodes an image file, scaled down to [maxSide] if larger.
Future<ui.Image> decodeImage(Uint8List bytes, {int? maxSide}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final longest = max(width, height);
      if (maxSide == null || longest <= maxSide) {
        return const ui.TargetImageSize();
      }
      return width >= height
          ? ui.TargetImageSize(width: maxSide)
          : ui.TargetImageSize(height: maxSide);
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> encodePng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw StateError('Could not encode the image.');
  return data.buffer.asUint8List();
}

/// Premultiplied RGBA pixels.
Future<Uint8List> pixelsOf(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (data == null) throw StateError('Could not read the image.');
  return data.buffer.asUint8List();
}

Future<ui.Image> imageFromPixels(Uint8List rgba, int width, int height) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    rgba,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// Multiplies premultiplied pixels by an 8-bit mask.
Uint8List applyMask(Uint8List rgba, Uint8List mask) {
  final out = Uint8List(rgba.length);
  for (var i = 0; i < mask.length; i++) {
    final a = mask[i];
    if (a == 0) continue;
    for (var c = i * 4; c < i * 4 + 4; c++) {
      out[c] = (rgba[c] * a + 127) ~/ 255;
    }
  }
  return out;
}

/// The visible part of an image, or null when nothing is left.
({Uint8List rgba, int width, int height, int left, int top})? trimTransparent(
  Uint8List rgba,
  int width,
  int height,
) {
  var left = width, top = height, right = -1, bottom = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (rgba[(y * width + x) * 4 + 3] < 8) continue;
      left = min(left, x);
      right = max(right, x);
      top = min(top, y);
      bottom = max(bottom, y);
    }
  }
  if (right - left < 3 || bottom - top < 3) return null;
  final w = right - left + 1;
  final h = bottom - top + 1;
  final out = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    out.setRange(
      y * w * 4,
      (y + 1) * w * 4,
      rgba,
      ((y + top) * width + left) * 4,
    );
  }
  return (rgba: out, width: w, height: h, left: left, top: top);
}
