import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/l10n.dart';
import '../../core/services.dart';
import '../../render/pattern_painter.dart';
import '../cutout/cut_flow.dart';
import '../cutout/cutout_page.dart';
import '../export/done_page.dart';
import 'editor_controller.dart';
import 'editor_panel.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  late final AppLifecycleListener _lifecycle;
  bool _saving = false;
  bool _leaving = false;

  Editor get _editor => ref.read(editorProvider(widget.id).notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onPause: () => _editor.flush());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final photos = await pickPhotos(context, ref);
    if (!mounted || photos.isEmpty) return;
    await cutPhotos(context, photos, _put);
  }

  Future<void> _put(CutResult cut, {int? index}) async {
    try {
      await _editor.putPiece(cut, index: index);
    } catch (e) {
      debugPrint('$e');
      _say(
        (context) => context.t(
          'Could not store the cut-out. Check free space.',
          '조각을 저장하지 못했습니다. 저장 공간을 확인하세요.',
        ),
      );
    }
  }

  void _say(String Function(BuildContext) text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text(context))));
  }

  Future<void> _pieceMenu(int index, EditorState state) async {
    final source = state.project.pieces[index].source;
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.content_cut),
              title: Text(context.t('Trim again', '다시 다듬기')),
              onTap: () => Navigator.pop(context, 'trim'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(context.t('Remove', '빼기')),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'remove') return _editor.removePiece(index);
    final store = await ref.read(projectStoreProvider.future);
    final Uint8List bytes;
    try {
      bytes = await store.readPiece(widget.id, source);
    } catch (e) {
      debugPrint('$e');
      _say(
        (context) =>
            context.t('This piece cannot be read.', '이 조각은 읽을 수 없습니다.'),
      );
      return;
    }
    if (!mounted) return;
    final cut = await Navigator.of(context).push<CutResult>(
      MaterialPageRoute(builder: (_) => CutoutPage(bytes: bytes)),
    );
    if (cut != null) await _put(cut, index: index);
  }

  Future<void> _save(EditorState state) async {
    final multiplier = await showModalBottomSheet<int>(
      context: context,
      builder: (context) {
        final w = state.project.canvas.width.round();
        final h = state.project.canvas.height.round();
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(context.t('Screen size', '화면 크기')),
                subtitle: Text('$w × $h PNG'),
                onTap: () => Navigator.pop(context, 1),
              ),
              ListTile(
                title: Text(context.t('Double resolution', '2배 해상도')),
                subtitle: Text('${w * 2} × ${h * 2} PNG'),
                onTap: () => Navigator.pop(context, 2),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || multiplier == null) return;
    setState(() => _saving = true);
    try {
      await _editor.flush();
      final result = await exportPattern(
        state.project,
        state.images,
        multiplier: multiplier,
      );
      var saved = true;
      try {
        await ref.read(exporterProvider).saveToPhotos(result.png);
      } catch (e) {
        debugPrint('Gallery save failed: $e');
        saved = false;
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DonePage(
            png: result.png,
            width: result.width,
            height: result.height,
            savedToPhotos: saved,
            reduced:
                result.width < state.project.canvas.width.round() * multiplier,
          ),
        ),
      );
    } catch (e) {
      debugPrint('$e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t('Could not make the image.', '이미지를 만들지 못했습니다.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(editorProvider(widget.id));
    final state = async.value;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        // Leaving mid-export would free the images being drawn.
        if (didPop || _leaving || _saving) return;
        _leaving = true;
        final navigator = Navigator.of(context);
        await _editor.flush();
        navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(context.t('Pattern', '패턴'))),
        body: SafeArea(
          child: state == null
              ? Center(
                  child: async.hasError
                      ? Text(
                          context.t(
                            'This project cannot be opened.',
                            '이 작업은 열 수 없습니다.',
                          ),
                        )
                      : const CircularProgressIndicator(),
                )
              : Stack(
                  children: [
                    _body(state),
                    if (_saving)
                      Positioned.fill(
                        child: ColoredBox(
                          color: Theme.of(context).colorScheme.scrim
                              .withValues(alpha: 0.5),
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        bottomNavigationBar: _dock(state),
      ),
    );
  }

  Widget _dock(EditorState? state) {
    final save = state == null || _saving || state.images.isEmpty
        ? null
        : () => _save(state);
    final canvas = state?.project.canvas;
    return ActionDock(
      action: ActionDot(
        icon: Icons.save_alt,
        tooltip: context.t('Save', '저장'),
        onPressed: save,
      ),
      title: context.t('Save', '저장'),
      caption: canvas == null
          ? null
          : '${canvas.width.round()} × ${canvas.height.round()}',
      onTap: save,
      trailing: IconButton(
        tooltip: context.t('Add photos', '사진 추가'),
        icon: const Icon(Icons.add_photo_alternate_outlined),
        onPressed: state == null || _saving ? null : _add,
      ),
    );
  }

  Widget _body(EditorState state) {
    final project = state.project;
    final edit = _editor.change;
    final preview = Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: AspectRatio(
          aspectRatio: project.canvas.width / project.canvas.height,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              // Dragging slides the pattern.
              onPanUpdate: (d) => edit((p) {
                final k = p.canvas.width / box.maxWidth;
                return p.copyWith(
                  offset: Point2(
                    p.offset.x + d.delta.dx * k,
                    p.offset.y + d.delta.dy * k,
                  ),
                );
              }),
              child: CustomPaint(
                key: const Key('preview'),
                size: Size.infinite,
                painter: PatternPainter(project, state.images),
              ),
            ),
          ),
        ),
      ),
    );
    final controls = DefaultTabController(
      length: 3,
      child: Column(
        children: [
          SizedBox(
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (var i = 0; i < project.pieces.length; i++)
                  Semantics(
                    label: '${context.t('Piece', '조각')} ${i + 1}',
                    button: true,
                    child: InkWell(
                      onTap: () => _pieceMenu(i, state),
                      child: Container(
                        width: 56,
                        margin: const EdgeInsets.all(4),
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainer,
                          borderRadius: slCorners,
                        ),
                        child:
                            state.images.containsKey(project.pieces[i].source)
                            ? RawImage(
                                image: state.images[project.pieces[i].source],
                              )
                            : const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          TabBar(
            tabs: [
              Tab(text: context.t('Layout', '배치')),
              Tab(text: context.t('Size', '크기')),
              Tab(text: context.t('Background', '배경')),
            ],
          ),
          Expanded(
            child: TabBarView(
              // Sliders need horizontal drags.
              physics: const NeverScrollableScrollPhysics(),
              children: [
                LayoutPanel(project: project, edit: edit),
                SizePanel(project: project, edit: edit),
                BackgroundPanel(project: project, edit: edit),
              ],
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth > box.maxHeight
          ? Row(
              children: [
                Expanded(child: preview),
                SizedBox(width: min(400, box.maxWidth * 0.55), child: controls),
              ],
            )
          : Column(
              children: [
                Expanded(child: preview),
                SizedBox(
                  height: min(340, box.maxHeight * 0.56),
                  child: controls,
                ),
              ],
            ),
    );
  }
}
