import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';

import '../../core/services.dart';
import '../../data/project_store.dart';
import '../../render/images.dart';
import '../../render/pattern_painter.dart';
import '../cutout/cutout_page.dart';

/// Size and gap as the user sees them, independent of the canvas resolution.
extension ProjectControls on Project {
  double get _maxWidth => pieces.fold(0, (m, p) => max(m, p.width));
  double get _maxHeight => pieces.fold(0, (m, p) => max(m, p.height));
  double get _longest => max(_maxWidth, _maxHeight);

  /// Longest side of the largest piece as a share of the canvas width.
  double get sizeFraction =>
      pieces.isEmpty ? 0.3 : _longest * scale / canvas.width;

  /// Gap as a share of the piece size; negative means overlap.
  double get gapFraction => pieces.isEmpty ? 0 : gapX / (_longest * scale);

  /// Moves the pattern to a canvas of another size, keeping the piece size and
  /// spacing relative to the canvas width.
  Project resizeCanvas(Size2 next) {
    if (next.width == canvas.width && next.height == canvas.height) return this;
    final ratio = next.width / canvas.width;
    return copyWith(
      canvas: next,
      offset: Point2(offset.x * ratio, offset.y * ratio),
    ).withSizing(sizeFraction, gapFraction);
  }

  Project withSizing(double size, double gap) {
    if (pieces.isEmpty) return this;
    final next = size * canvas.width / _longest;
    // Overlap is limited by the short side of a cell, or the layout breaks.
    final floor = -0.6 * min(_maxWidth, _maxHeight) * next;
    final pixels = max(gap * _longest * next, floor);
    return copyWith(scale: next, gapX: pixels, gapY: pixels);
  }
}

class EditorState {
  const EditorState(this.project, this.images);

  final Project project;

  /// Decoded cut-outs by file name.
  final Map<String, ui.Image> images;
}

/// Holds one open wallpaper and saves every change.
class Editor extends AsyncNotifier<EditorState> {
  Editor(this.id);

  final String id;
  late ProjectStore _store;
  Timer? _timer;
  Future<void> _writes = Future.value();
  Project? _unsaved;
  final Map<String, ui.Image> _images = {};

  @override
  Future<EditorState> build() async {
    ref.onDispose(() {
      _timer?.cancel();
      unawaited(flush().whenComplete(_disposeImages));
    });
    _store = await ref.watch(projectStoreProvider.future);
    final project = await _store.load(id);
    // A cut-out that cannot be read now is not drawn, but stays in the project:
    // dropping it here would delete the file on the next save.
    for (final piece in project.pieces) {
      try {
        final image = await decodeImage(
          await _store.readPiece(id, piece.source),
        );
        // The page was closed while loading.
        if (!ref.mounted) {
          image.dispose();
          break;
        }
        _images[piece.source] = image;
      } catch (e) {
        debugPrint('Missing piece ${piece.source}: $e');
      }
    }
    return EditorState(project, Map.unmodifiable(_images));
  }

  void _disposeImages() {
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  void change(Project Function(Project) edit) {
    final current = state.value;
    if (current == null) return;
    final project = edit(current.project);
    state = AsyncData(EditorState(project, Map.unmodifiable(_images)));
    _unsaved = project;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), () => unawaited(flush()));
  }

  /// Adds a cut-out, or replaces the piece at [index].
  Future<void> putPiece(CutResult cut, {int? index}) async {
    final piece = await storePiece(_store, id, cut);
    _images[piece.source] = await decodeImage(cut.png);
    change((p) {
      final pieces = [...p.pieces];
      final size = p.sizeFraction, gap = p.gapFraction;
      if (index == null) {
        pieces.add(piece);
      } else {
        pieces[index] = piece;
      }
      return p.copyWith(pieces: pieces).withSizing(size, gap);
    });
  }

  void removePiece(int index) =>
      change((p) => p.copyWith(pieces: [...p.pieces]..removeAt(index)));

  /// Writes pending changes; safe to call at any time.
  Future<void> flush() {
    _timer?.cancel();
    final project = _unsaved;
    _unsaved = null;
    if (project == null) return _writes;
    final images = {
      for (final p in project.pieces) p.source: ?_images[p.source],
    };
    return _writes = _writes.then((_) async {
      try {
        Uint8List? thumbnail;
        try {
          final image = await renderPattern(project, images, 240);
          thumbnail = await encodePng(image);
          image.dispose();
        } catch (e) {
          debugPrint('No thumbnail: $e');
        }
        await _store.save(id, project, thumbnail: thumbnail);
        await _store.prune(id, project);
      } catch (e) {
        debugPrint('Save failed: $e');
      }
    });
  }
}

final editorProvider = AsyncNotifierProvider.autoDispose
    .family<Editor, EditorState, String>(
      Editor.new,
      // A damaged file does not get better by reading it again.
      retry: (_, _) => null,
    );

/// Saves the PNG of a cut-out and describes it in pattern units.
Future<PatternPiece> storePiece(
  ProjectStore store,
  String id,
  CutResult cut,
) async {
  final factor = pieceUnit / max(cut.width, cut.height);
  return PatternPiece(
    source: await store.writePiece(id, cut.png),
    width: cut.width * factor,
    height: cut.height * factor,
    outline: cut.outline,
  );
}
