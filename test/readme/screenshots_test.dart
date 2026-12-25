// Walks through the main screens with drawn photos. To save them for the README:
// SHOTS=1 flutter test test/readme
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patternwallpaper/app.dart';
import 'package:patternwallpaper/core/services.dart';
import 'package:patternwallpaper/data/project_store.dart';
import 'package:patternwallpaper/render/images.dart';

import 'shot.dart';

/// A drawn flower on a plain backdrop, which the automatic cut-out can remove.
Future<Uint8List> _flower(Color petal, Color heart, int petals) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xffeeeeee), BlendMode.src);
  const center = Offset(200, 200);
  for (var i = 0; i < petals; i++) {
    final angle = 2 * math.pi * i / petals;
    canvas.drawCircle(
      center + Offset(math.cos(angle), math.sin(angle)) * 90,
      58,
      Paint()..color = petal,
    );
  }
  canvas.drawCircle(center, 65, Paint()..color = heart);
  final image = await recorder.endRecording().toImage(400, 400);
  return encodePng(image);
}

class _Picker extends PhotoPicker {
  _Picker(this.photos);

  final List<Uint8List> photos;

  @override
  Future<List<Uint8List>> pick() async => photos;

  @override
  Future<List<Uint8List>> recoverLost() async => const [];
}

class _Exporter extends Exporter {
  @override
  Future<void> saveToPhotos(Uint8List png) async {}

  @override
  Future<void> share(Uint8List png, Rect? origin) async {}
}

Future<R> _inline<R>(R Function() job) async => job();

/// Lets real file and image work finish between frames.
Future<void> _until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 200; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) {
      for (var frame = 0; frame < 6; frame++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
      return;
    }
  }
  fail('Not found: $finder');
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _until(tester, finder);
  await tester.ensureVisible(finder.last);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(finder.last);
  await tester.pump();
}

void main() {
  late Directory dir;
  setUpAll(loadShotFonts);
  setUp(() => dir = Directory.systemTemp.createTempSync('patterns'));
  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('screenshots', (tester) async {
    usePhone(tester);
    final photos = (await tester.runAsync(
      () async => [
        await _flower(const Color(0xffe8768c), const Color(0xfff6c453), 6),
        await _flower(const Color(0xff5b8fd6), const Color(0xfff4efe4), 8),
        await _flower(const Color(0xfff0a04b), const Color(0xff6b4a3a), 10),
      ],
    ))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workerProvider.overrideWithValue(_inline),
          photoPickerProvider.overrideWithValue(_Picker(photos)),
          exporterProvider.overrideWithValue(_Exporter()),
          projectStoreProvider.overrideWith((ref) async => ProjectStore(dir)),
        ],
        child: const App(),
      ),
    );

    await _tap(tester, find.text('New pattern'));
    for (var i = 1; i <= photos.length; i++) {
      await _until(tester, find.textContaining('$i / 3'));
      await _until(tester, find.byKey(const Key('stage')));
      await _tap(tester, find.text('Auto'));
      if (i == 1) {
        await _until(tester, find.byKey(const Key('stage')));
        await saveShot(tester, 'cutout');
      }
      await _tap(tester, find.text('Use cut-out'));
    }

    await _until(tester, find.byKey(const Key('preview')));
    await saveShot(tester, 'editor');
  });
}
