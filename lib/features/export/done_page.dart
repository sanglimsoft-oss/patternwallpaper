import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/services.dart';

class DonePage extends ConsumerWidget {
  const DonePage({
    super.key,
    required this.png,
    required this.width,
    required this.height,
    required this.savedToPhotos,
    required this.reduced,
  });

  final Uint8List png;
  final int width;
  final int height;
  final bool savedToPhotos;

  /// The device could only manage a smaller image.
  final bool reduced;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          savedToPhotos
              ? context.t('Saved', '저장 완료')
              : context.t('Not saved', '저장 안 됨'),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Image.memory(png, cacheWidth: 720),
              ),
            ),
            // Scrolls when large text leaves too little room.
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.6,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      [
                        savedToPhotos
                            ? context.t(
                                'Saved to your photos. Set it as wallpaper from there.',
                                '사진 앱에 저장했습니다. 거기서 배경화면으로 설정하세요.',
                              )
                            : context.t(
                                'Could not save to photos. Check the permission, or share the image instead.',
                                '사진에 저장하지 못했습니다. 권한을 확인하거나 공유로 내보내세요.',
                              ),
                        if (reduced)
                          context.t(
                            'Saved smaller because of limited memory.',
                            '메모리가 부족해 해상도를 낮췄습니다.',
                          ),
                        '$width × $height',
                      ].join('\n'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Builder(
                      builder: (context) => FilledButton.icon(
                        icon: const Icon(Icons.share),
                        label: Text(context.t('Share', '공유')),
                        onPressed: () => _share(context, ref),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(context.t('Keep editing', '계속 편집')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final error = context.t('Could not share.', '공유하지 못했습니다.');
    // iPad anchors the share sheet to the button.
    final box = context.findRenderObject() as RenderBox?;
    try {
      await ref
          .read(exporterProvider)
          .share(
            png,
            box == null ? null : box.localToGlobal(Offset.zero) & box.size,
          );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
    }
  }
}
