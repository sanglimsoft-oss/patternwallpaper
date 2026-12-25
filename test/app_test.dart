import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:patternwallpaper/app.dart';
import 'package:patternwallpaper/core/services.dart';
import 'package:patternwallpaper/data/project_store.dart';
import 'package:patternwallpaper/render/images.dart';
import 'package:patternwallpaper/render/pattern_painter.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

/// A dark square on a light background.
Future<Uint8List> _photo() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawColor(const Color(0xffeeeeee), BlendMode.src)
    ..drawRect(
      const Rect.fromLTWH(30, 30, 60, 60),
      Paint()..color = const Color(0xff202020),
    );
  final image = await recorder.endRecording().toImage(120, 120);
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
  final saved = <Uint8List>[];
  var shares = 0;

  @override
  Future<void> saveToPhotos(Uint8List png) async => saved.add(png);

  @override
  Future<void> share(Uint8List png, Rect? origin) async => shares++;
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
        await tester.pump(const Duration(milliseconds: 200));
      }
      return;
    }
  }
  fail('Not found: $finder');
}

void _screen(WidgetTester tester, Size size, String language) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.localesTestValue = [Locale(language)];
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

Widget _app(Directory dir, PhotoPicker picker, Exporter exporter) =>
    ProviderScope(
      overrides: [
        workerProvider.overrideWithValue(_inline),
        photoPickerProvider.overrideWithValue(picker),
        exporterProvider.overrideWithValue(exporter),
        projectStoreProvider.overrideWith((ref) async => ProjectStore(dir)),
      ],
      child: const App(),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await _until(tester, finder);
  await tester.ensureVisible(finder.last);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(finder.last);
  await tester.pump();
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('patterns'));
  tearDown(() => dir.deleteSync(recursive: true));

  for (final (language, size) in [
    ('en', const Size(360, 640)),
    ('ko', const Size(360, 640)),
    ('en', const Size(844, 390)),
  ]) {
    testWidgets('cuts, edits, saves and reopens ($language $size)', (
      tester,
    ) async {
      _screen(tester, size, language);
      String t(String en, String ko) => language == 'ko' ? ko : en;
      final photos = (await tester.runAsync(
        () async => [await _photo(), await _photo(), await _photo()],
      ))!;
      final exporter = _Exporter();
      await tester.pumpWidget(_app(dir, _Picker(photos), exporter));

      await _tap(tester, find.text(t('New pattern', '새 패턴')));

      // First photo: automatic cut.
      await _until(tester, find.byKey(const Key('stage')));
      await _tap(tester, find.text(t('Auto', '자동')));
      await _tap(tester, find.text(t('Use cut-out', '이 조각 쓰기')));

      // Second photo: lasso.
      await _until(tester, find.textContaining('2 / 3'));
      await _until(tester, find.byKey(const Key('stage')));
      await tester.pump(const Duration(seconds: 1));
      final stage = tester.getRect(find.byKey(const Key('stage')));
      final gesture = await tester.startGesture(
        stage.topLeft + const Offset(20, 20),
      );
      for (final point in [
        stage.topRight + const Offset(-20, 20),
        stage.bottomRight + const Offset(-20, -20),
        stage.bottomLeft + const Offset(20, -20),
      ]) {
        await gesture.moveTo(point);
      }
      await gesture.up();
      await _tap(tester, find.text(t('Use cut-out', '이 조각 쓰기')));

      // Third photo: eraser.
      await _until(tester, find.textContaining('3 / 3'));
      await _until(tester, find.byKey(const Key('stage')));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.text(t('Eraser', '지우개')));
      await tester.drag(find.byKey(const Key('stage')), const Offset(40, 0));
      await _tap(tester, find.text(t('Use cut-out', '이 조각 쓰기')));

      await _until(tester, find.byKey(const Key('preview')));
      await _tap(tester, find.text(t('Mirror', '대칭')));
      await _tap(tester, find.text(t('Shuffled', '섞기')));
      await _tap(tester, find.text(t('Size', '크기')));
      await _until(tester, find.byType(Slider).hitTestable());
      await tester.drag(find.byType(Slider).first, const Offset(40, 0));
      await _tap(tester, find.text(t('Background', '배경')));
      await _tap(tester, find.text(t('Gradient', '그라디언트')));

      await _tap(tester, find.widgetWithText(FilledButton, t('Save', '저장')));
      await _tap(tester, find.text(t('Screen size', '화면 크기')));
      await _until(tester, find.text(t('Saved', '저장 완료')));
      expect(exporter.saved, hasLength(1));
      await _tap(tester, find.text(t('Share', '공유')));
      expect(exporter.shares, 1);
      await _tap(tester, find.text(t('Keep editing', '계속 편집')));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, find.byType(BackButton));
      await _until(tester, find.text(t('New pattern', '새 패턴')));

      final store = ProjectStore(dir);
      final project = (await tester.runAsync(() async {
        final items = await store.list();
        expect(items.single.thumbnail, isNotNull);
        return store.load(items.single.id);
      }))!;
      expect(project.pieces, hasLength(3));
      expect(project.pieces[1].outline, isNotEmpty);
      expect(project.type, PatternType.mirror);
      expect(project.order, PieceOrder.random);
      expect(project.background, isA<LinearGradientBackground>());

      await _tap(
        tester,
        find.byWidgetPredicate(
          (w) => w is InkWell && '${w.key}'.contains('project-'),
        ),
      );
      await _until(tester, find.byKey(const Key('preview')));
      await _tap(tester, find.byType(BackButton));
      await _until(tester, find.text(t('New pattern', '새 패턴')));

      await _tap(tester, find.byIcon(Icons.delete_outline));
      await _tap(tester, find.text(t('Delete', '지우기')));
      await _until(tester, find.textContaining(t('Pick photos', '사진을 고르고')));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('skipping every photo creates nothing', (tester) async {
    _screen(tester, const Size(360, 640), 'en');
    final photos = (await tester.runAsync(() async => [await _photo()]))!;
    await tester.pumpWidget(_app(dir, _Picker(photos), _Exporter()));
    await _tap(tester, find.text('New pattern'));
    await _until(tester, find.byKey(const Key('stage')));
    await _tap(tester, find.text('Skip'));
    await _until(tester, find.textContaining('Pick photos'));
    expect(dir.listSync(), isEmpty);
  });

  testWidgets('a broken file does not stop the app', (tester) async {
    _screen(tester, const Size(360, 640), 'ko');
    final broken = Uint8List.fromList([1, 2, 3]);
    await tester.pumpWidget(_app(dir, _Picker([broken]), _Exporter()));
    await _tap(tester, find.text('새 패턴'));
    await _until(tester, find.text('이 파일은 열 수 없습니다.'));
    await _tap(tester, find.text('건너뛰기'));
    await _until(tester, find.textContaining('사진을 고르고'));
  });

  testWidgets('a piece that cannot be read is not thrown away', (tester) async {
    _screen(tester, const Size(360, 640), 'en');
    final store = ProjectStore(dir);
    await tester.runAsync(() async {
      final good = await store.writePiece('a', await _photo());
      await store.save(
        'a',
        Project(
          canvas: const Size2(360, 640),
          pieces: [
            PatternPiece(source: good, width: 1000, height: 1000),
            PatternPiece(source: 'piece_gone.png', width: 1000, height: 1000),
          ],
          scale: 0.1,
        ),
      );
    });
    await tester.pumpWidget(_app(dir, _Picker(const []), _Exporter()));
    await _tap(tester, find.byKey(const Key('project-a')));
    await _until(tester, find.byIcon(Icons.broken_image_outlined));
    await _tap(tester, find.text('Mirror'));
    await _tap(tester, find.byType(BackButton));
    await _until(tester, find.text('New pattern'));
    final project = (await tester.runAsync(() => store.load('a')))!;
    expect(project.type, PatternType.mirror);
    expect(project.pieces, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings fit a small screen', (tester) async {
    _screen(tester, const Size(360, 640), 'ko');
    await tester.pumpWidget(_app(dir, _Picker(const []), _Exporter()));
    await _tap(tester, find.byTooltip('설정'));
    await _until(tester, find.text('소스 코드'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('export retries at a lower resolution', (tester) async {
    await tester.runAsync(() async {
      final widths = <int>[];
      final result = await exportPattern(
        Project(canvas: const Size2(100, 200)),
        const {},
        render: (project, images, width) {
          widths.add(width);
          if (width > 60) throw StateError('out of memory');
          return renderPattern(project, images, width);
        },
      );
      expect(widths, [100, 75, 50]);
      expect((result.width, result.height), (50, 100));
    });
  });

  testWidgets('a lasso cut survives into the rendered wallpaper', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final source = await decodeImage(await _photo());
      final mask = rasterizeMask(
        const [Point2(0, 0), Point2(120, 0), Point2(0, 120)],
        width: 120,
        height: 120,
      );
      final cut = await imageFromPixels(
        applyMask(await pixelsOf(source), mask.alpha),
        120,
        120,
      );
      final image = await renderPattern(
        Project(
          canvas: const Size2(120, 120),
          pieces: [PatternPiece(source: 'a', width: 120, height: 120)],
          background: const SolidBackground(0xffff0000),
        ),
        {'a': cut},
        120,
      );
      final pixels = await pixelsOf(image);
      Color at(int x, int y) {
        final i = (y * 120 + x) * 4;
        return Color.fromARGB(255, pixels[i], pixels[i + 1], pixels[i + 2]);
      }

      expect(at(10, 10), const Color(0xffeeeeee));
      expect(at(110, 110), const Color(0xffff0000));
    });
  });
}
