import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

import '../../core/l10n.dart';
import '../../core/services.dart';
import '../../render/images.dart';

/// What the cut-out screen hands back.
class CutResult {
  const CutResult(this.png, this.width, this.height, this.outline);

  final Uint8List png;
  final int width;
  final int height;

  /// Lasso outline in source pixels; empty for automatic cuts.
  final List<Point2> outline;
}

enum CutMode { auto, lasso, erase }

typedef _Stroke = ({Path path, double width});

class CutoutPage extends ConsumerStatefulWidget {
  const CutoutPage({super.key, required this.bytes, this.position});

  final Uint8List bytes;

  /// "2 / 3" when several photos are being cut.
  final String? position;

  @override
  ConsumerState<CutoutPage> createState() => _CutoutPageState();
}

class _CutoutPageState extends ConsumerState<CutoutPage> {
  ui.Image? _source;

  /// The system's subject mask of this photo. It does not depend on the
  /// strength, so it is asked for once; [_lifted] stays true when it has none.
  Uint8List? _liftedMask;
  bool _lifted = false;

  /// The photo with the current automatic or lasso mask applied.
  ui.Image? _cut;
  CutMode _mode = CutMode.lasso;
  List<Point2> _outline = const [];
  final List<_Stroke> _strokes = [];
  final List<Point2> _drawing = [];
  double _brush = 0.05;
  double _tolerance = 40;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final image = await decodeImage(widget.bytes, maxSide: maxPhotoSide);
      if (!mounted) return image.dispose();
      setState(() {
        _source = image;
        _busy = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _source?.dispose();
    _cut?.dispose();
    super.dispose();
  }

  void _say(String text) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _setCut(ui.Image? image, List<Point2> outline) {
    _cut?.dispose();
    _cut = image;
    _outline = outline;
    // Eraser strokes stay, so trying another cut does not lose them.
  }

  /// Leaves once; Skip, back or a second tap must not pop the page below.
  void _close([CutResult? result]) {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    Navigator.of(context).pop(result);
  }

  Future<void> _auto() async {
    final source = _source!;
    final w = source.width, h = source.height;
    setState(() => _busy = true);
    try {
      final pixels = await pixelsOf(source);
      if (!_lifted) {
        _liftedMask = await ref
            .read(subjectLifterProvider)
            .mask(await encodePng(source), w, h);
        _lifted = true;
      }
      var mask = _liftedMask;
      mask ??= await _fallbackMask(
        ref.read(workerProvider),
        pixels,
        w,
        h,
        _tolerance,
      );
      if (!mounted) return;
      if (mask == null) {
        _say(
          context.t(
            'No subject found. Change the strength or use the lasso.',
            '피사체를 찾지 못했습니다. 강도를 바꾸거나 올가미를 쓰세요.',
          ),
        );
      } else {
        final masked = await _applyMask(ref.read(workerProvider), pixels, mask);
        final image = await imageFromPixels(masked, w, h);
        if (!mounted) return image.dispose();
        _setCut(image, const []);
      }
    } catch (_) {
      if (mounted) {
        _say(context.t('Automatic cut-out failed.', '자동 오려내기에 실패했습니다.'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lasso(List<Point2> points, double tolerance) async {
    final source = _source!;
    final w = source.width, h = source.height;
    final outline = simplifyPolygon(points, tolerance);
    if (outline.length < 3) return;
    final box = boundingBox(outline);
    if (box.width < 8 || box.height < 8) return;
    setState(() => _busy = true);
    try {
      final pixels = await pixelsOf(source);
      final cut = await _lassoPixels(
        ref.read(workerProvider),
        pixels,
        outline,
        w,
        h,
      );
      final image = await imageFromPixels(cut, w, h);
      if (!mounted) return image.dispose();
      _setCut(image, outline);
    } catch (_) {
      if (mounted) _say(context.t('Could not cut that.', '오려내지 못했습니다.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _done() async {
    final source = _source!;
    final w = source.width, h = source.height;
    setState(() => _busy = true);
    try {
      final recorder = ui.PictureRecorder();
      _paintCut(Canvas(recorder), _cut ?? source, _strokes);
      final picture = recorder.endRecording();
      final flat = await picture.toImage(w, h);
      picture.dispose();
      final pixels = await pixelsOf(flat);
      flat.dispose();
      final trimmed = await _trim(ref.read(workerProvider), pixels, w, h);
      if (!mounted) return;
      if (trimmed == null) {
        _say(context.t('Nothing is left to keep.', '남은 부분이 없습니다.'));
        setState(() => _busy = false);
        return;
      }
      final image = await imageFromPixels(
        trimmed.rgba,
        trimmed.width,
        trimmed.height,
      );
      final png = await encodePng(image);
      image.dispose();
      _close(CutResult(png, trimmed.width, trimmed.height, _outline));
    } catch (_) {
      if (!mounted) return;
      _say(context.t('Could not keep this cut-out.', '오려낸 조각을 만들지 못했습니다.'));
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    return Scaffold(
      appBar: AppBar(
        title: Text([context.t('Cut out', '오려내기'), ?widget.position].join(' ')),
        actions: [
          IconButton(
            tooltip: context.t('Undo', '되돌리기'),
            icon: const Icon(Icons.undo),
            onPressed: _busy || (_strokes.isEmpty && _cut == null)
                ? null
                : () => setState(() {
                    if (_strokes.isNotEmpty) {
                      _strokes.removeLast();
                    } else {
                      _setCut(null, const []);
                    }
                  }),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _failed
                  ? Center(
                      child: Text(
                        context.t(
                          'This file cannot be opened.',
                          '이 파일은 열 수 없습니다.',
                        ),
                      ),
                    )
                  : Stack(
                      children: [
                        if (source != null) Positioned.fill(child: _stage()),
                        if (_busy)
                          const Center(child: CircularProgressIndicator()),
                      ],
                    ),
            ),
            _controls(),
          ],
        ),
      ),
    );
  }

  Widget _stage() {
    final source = _source!;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: AspectRatio(
          aspectRatio: source.width / source.height,
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = source.width / box.maxWidth;
              Point2 toImage(Offset o) => Point2(o.dx * scale, o.dy * scale);
              return GestureDetector(
                key: const Key('stage'),
                onPanStart: _busy || _mode == CutMode.auto
                    ? null
                    : (d) => setState(() {
                        final p = toImage(d.localPosition);
                        if (_mode == CutMode.lasso) {
                          _drawing
                            ..clear()
                            ..add(p);
                        } else {
                          _strokes.add((
                            path: Path()
                              ..moveTo(p.x, p.y)
                              ..lineTo(p.x + 0.1, p.y),
                            width: _brush * max(source.width, source.height),
                          ));
                        }
                      }),
                onPanUpdate: _busy || _mode == CutMode.auto
                    ? null
                    : (d) => setState(() {
                        final p = toImage(d.localPosition);
                        if (_mode == CutMode.lasso) {
                          _drawing.add(p);
                        } else if (_strokes.isNotEmpty) {
                          _strokes.last.path.lineTo(p.x, p.y);
                        }
                      }),
                onPanEnd: _busy || _mode != CutMode.lasso
                    ? null
                    : (_) {
                        final points = List.of(_drawing);
                        setState(_drawing.clear);
                        _lasso(points, scale * 1.5);
                      },
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _CutPainter(
                    source: source,
                    cut: _cut,
                    strokes: _strokes,
                    drawing: _drawing,
                    line: Theme.of(context).colorScheme.primary,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    final ready = _source != null && !_busy;
    final hint = switch (_mode) {
      CutMode.auto => context.t(
        'Works best on a plain background.',
        '배경이 단순할수록 잘 됩니다.',
      ),
      CutMode.lasso => context.t(
        'Draw around what you want to keep.',
        '남길 부분을 손가락으로 둘러 그리세요.',
      ),
      CutMode.erase => context.t(
        'Rub out what you do not want.',
        '필요 없는 부분을 문질러 지우세요.',
      ),
    };
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.45,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<CutMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: CutMode.auto,
                  label: Text(context.t('Auto', '자동')),
                ),
                ButtonSegment(
                  value: CutMode.lasso,
                  label: Text(context.t('Lasso', '올가미')),
                ),
                ButtonSegment(
                  value: CutMode.erase,
                  label: Text(context.t('Eraser', '지우개')),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: ready
                  ? (s) {
                      setState(() => _mode = s.first);
                      if (s.first == CutMode.auto) _auto();
                    }
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(hint, textAlign: TextAlign.center),
            ),
            if (_mode == CutMode.auto)
              _slider(
                context.t('Strength', '강도'),
                _tolerance,
                10,
                110,
                (v) => _tolerance = v,
                onEnd: ready ? _auto : null,
              ),
            if (_mode == CutMode.erase)
              _slider(
                context.t('Brush', '굵기'),
                _brush,
                0.01,
                0.15,
                (v) => _brush = v,
              ),
            Row(
              children: [
                TextButton(
                  onPressed: _busy ? null : _close,
                  child: Text(context.t('Skip', '건너뛰기')),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: ready ? _done : null,
                    child: Text(
                      _cut == null && _strokes.isEmpty
                          ? context.t('Use whole photo', '사진 전체 쓰기')
                          : context.t('Use cut-out', '이 조각 쓰기'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    void Function(double) set, {
    VoidCallback? onEnd,
  }) => Row(
    children: [
      Text(label),
      Expanded(
        child: Slider(
          value: value,
          min: min,
          max: max,
          onChanged: (v) => setState(() => set(v)),
          onChangeEnd: onEnd == null ? null : (_) => onEnd(),
        ),
      ),
    ],
  );
}

// Top-level so the isolate closures capture only plain data.
Future<Uint8List?> _fallbackMask(
  Worker run,
  Uint8List pixels,
  int w,
  int h,
  double tolerance,
) => run(
  () => backgroundMask(pixels, width: w, height: h, tolerance: tolerance),
);

Future<Uint8List> _applyMask(Worker run, Uint8List pixels, Uint8List mask) =>
    run(() => applyMask(pixels, mask));

Future<Uint8List> _lassoPixels(
  Worker run,
  Uint8List pixels,
  List<Point2> outline,
  int w,
  int h,
) => run(
  () => applyMask(
    pixels,
    rasterizeMask(outline, width: w, height: h, feather: 1).alpha,
  ),
);

Future<({Uint8List rgba, int width, int height, int left, int top})?> _trim(
  Worker run,
  Uint8List pixels,
  int w,
  int h,
) => run(() => trimTransparent(pixels, w, h));

/// Draws the cut image with the eraser strokes removed, in image pixels.
void _paintCut(Canvas canvas, ui.Image image, List<_Stroke> strokes) {
  final bounds = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  canvas.saveLayer(bounds, Paint());
  canvas.drawImage(image, Offset.zero, Paint());
  for (final s in strokes) {
    canvas.drawPath(
      s.path,
      Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = s.width,
    );
  }
  canvas.restore();
}

class _CutPainter extends CustomPainter {
  _CutPainter({
    required this.source,
    required this.cut,
    required this.strokes,
    required this.drawing,
    required this.line,
  });

  final ui.Image source;
  final ui.Image? cut;
  final List<_Stroke> strokes;
  final List<Point2> drawing;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final factor = size.width / source.width;
    canvas.clipRect(Offset.zero & size);
    canvas.scale(factor);
    // The full photo stays faintly visible as a guide.
    canvas.drawImage(source, Offset.zero, Paint()..color = Colors.black26);
    _paintCut(canvas, cut ?? source, strokes);
    if (drawing.length > 1) {
      final path = Path()..moveTo(drawing.first.x, drawing.first.y);
      for (final p in drawing.skip(1)) {
        path.lineTo(p.x, p.y);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 / factor,
      );
    }
  }

  // The stroke and point lists are mutated in place.
  @override
  bool shouldRepaint(_CutPainter old) => true;
}
