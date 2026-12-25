import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n.dart';
import '../../core/services.dart';
import 'cutout_page.dart';

/// Opens the system picker; an empty list means nothing was chosen.
Future<List<Uint8List>> pickPhotos(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final error = context.t('Could not open the photos.', '사진을 열지 못했습니다.');
  try {
    return await ref.read(photoPickerProvider).pick();
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(error)));
    return const [];
  }
}

/// Cuts the photos one after another, handing over each result at once.
Future<void> cutPhotos(
  BuildContext context,
  List<Uint8List> photos,
  Future<void> Function(CutResult) keep,
) async {
  for (var i = 0; i < photos.length; i++) {
    if (!context.mounted) return;
    final cut = await Navigator.of(context).push<CutResult>(
      MaterialPageRoute(
        builder: (_) => CutoutPage(
          bytes: photos[i],
          position: photos.length > 1 ? '${i + 1} / ${photos.length}' : null,
        ),
      ),
    );
    if (cut != null) await keep(cut);
  }
}
