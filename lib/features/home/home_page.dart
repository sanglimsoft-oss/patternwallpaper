import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:patternwallpaper_core/patternwallpaper_core.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/app_info.dart';
import '../../core/l10n.dart';
import '../../core/services.dart';
import '../../data/project_store.dart';
import '../cutout/cut_flow.dart';
import '../editor/editor_controller.dart';
import '../editor/editor_page.dart';
import '../settings/settings_page.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _recover();
  }

  Future<void> _recover() async {
    try {
      final photos = await ref.read(photoPickerProvider).recoverLost();
      if (mounted && photos.isNotEmpty) await _create(photos);
    } catch (e) {
      debugPrint('$e');
    }
  }

  Future<void> _new() async {
    if (_busy) return;
    _busy = true;
    try {
      final photos = await pickPhotos(context, ref);
      if (mounted && photos.isNotEmpty) await _create(photos);
    } finally {
      _busy = false;
    }
  }

  Future<void> _create(List<Uint8List> photos) async {
    final store = await ref.read(projectStoreProvider.future);
    if (!mounted) return;
    final canvas = _screenPixels(context);
    final id = store.newId();
    var project = Project(canvas: canvas, type: PatternType.halfDrop);
    await cutPhotos(context, photos, (cut) async {
      try {
        final piece = await storePiece(store, id, cut);
        project = project
            .copyWith(pieces: [...project.pieces, piece])
            .withSizing(0.3, 0.1);
        // Saved after every photo, so a finished cut-out is never lost.
        await store.save(id, project);
      } catch (e) {
        debugPrint('$e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.t(
                  'Could not store the cut-out. Check free space.',
                  '조각을 저장하지 못했습니다. 저장 공간을 확인하세요.',
                ),
              ),
            ),
          );
        }
      }
    });
    if (mounted && project.pieces.isNotEmpty) await _open(id);
  }

  Future<void> _open(String id) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => EditorPage(id: id)));
    if (mounted) ref.invalidate(recentProjectsProvider);
  }

  Future<void> _delete(ProjectSummary item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Delete this pattern?', '이 작업을 지울까요?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancel', '취소')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Delete', '지우기')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await (await ref.read(projectStoreProvider.future)).delete(item.id);
    } catch (e) {
      debugPrint('$e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.t('Could not delete.', '지우지 못했습니다.'))),
        );
      }
    }
    if (mounted) ref.invalidate(recentProjectsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentProjectsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t(AppInfo.nameEn, AppInfo.nameKo)),
        actions: [
          IconButton(
            tooltip: context.t('Settings', '설정'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: recent.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Text(
              context.t('Saved work could not be read.', '저장한 작업을 읽지 못했습니다.'),
            ),
          ),
          data: (items) => items.isEmpty ? _empty() : _grid(items),
        ),
      ),
      bottomNavigationBar: ActionDock(
        action: ActionDot(
          icon: Icons.add_photo_alternate_outlined,
          tooltip: context.t('Pick photos', '사진 고르기'),
          onPressed: _new,
        ),
        title: context.t('New pattern', '새 패턴'),
        onTap: _new,
        trailing: (recent.value?.isEmpty ?? true)
            ? null
            : IconButton(
                tooltip: context.t('Continue last work', '마지막 작업 이어 하기'),
                icon: const Icon(Icons.history),
                onPressed: () => _open(recent.value!.first.id),
              ),
      ),
    );
  }

  Widget _empty() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Text(
        context.t(
          'Pick photos, cut out what you like and repeat it into a wallpaper.',
          '사진을 고르고 원하는 부분을 오려 반복 배경화면을 만드세요.',
        ),
        textAlign: TextAlign.center,
      ),
    ),
  );

  Widget _grid(List<ProjectSummary> items) => CustomScrollView(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        sliver: SliverToBoxAdapter(
          child: Text(
            context.t('Recent', '최근 작업'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180,
            childAspectRatio: 0.6,
            crossAxisSpacing: SlGap.s,
            mainAxisSpacing: SlGap.s,
          ),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final item = items[i];
            final thumbnail = item.thumbnail;
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (thumbnail != null)
                    Image.memory(
                      thumbnail,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(Icons.wallpaper),
                    )
                  else
                    const Icon(Icons.wallpaper),
                  Semantics(
                    label: '${context.t('Open pattern', '작업 열기')} ${i + 1}',
                    button: true,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: Key('project-${item.id}'),
                        onTap: () => _open(item.id),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: IconButton.filledTonal(
                      tooltip: context.t('Delete', '지우기'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(item),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ],
  );
}

/// The device screen in portrait pixels.
Size2 _screenPixels(BuildContext context) {
  final size = View.of(context).physicalSize;
  final short = min(size.width, size.height);
  final long = max(size.width, size.height);
  return short < 360 ? const Size2(1080, 2340) : Size2(short, long);
}
