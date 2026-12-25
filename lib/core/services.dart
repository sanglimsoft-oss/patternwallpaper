import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/project_store.dart';

/// Runs heavy pixel work away from the UI thread. Tests run it inline.
typedef Worker = Future<R> Function<R>(R Function() job);

Future<R> _isolate<R>(R Function() job) => Isolate.run(job);

final workerProvider = Provider<Worker>((ref) => _isolate);

final projectStoreProvider = FutureProvider<ProjectStore>((ref) async {
  final root = await getApplicationSupportDirectory();
  return ProjectStore(Directory('${root.path}/projects'));
});

final recentProjectsProvider = FutureProvider<List<ProjectSummary>>(
  (ref) async => (await ref.watch(projectStoreProvider.future)).list(),
);

/// Photos come from the system picker only.
class PhotoPicker {
  Future<List<Uint8List>> pick() async {
    final files = await ImagePicker().pickMultiImage(
      requestFullMetadata: false,
    );
    return [for (final f in files) await f.readAsBytes()];
  }

  /// Photos picked just before Android recreated the app, if any.
  Future<List<Uint8List>> recoverLost() async {
    if (defaultTargetPlatform != TargetPlatform.android) return const [];
    final lost = await ImagePicker().retrieveLostData();
    return [for (final f in lost.files ?? <XFile>[]) await f.readAsBytes()];
  }
}

final photoPickerProvider = Provider((ref) => PhotoPicker());

class Exporter {
  Future<void> saveToPhotos(Uint8List png) async {
    // Android 9 and older need the permission asked before writing.
    if (!await Gal.hasPermission()) await Gal.requestPermission();
    await Gal.putImageBytes(
      png,
      name: 'pattern_${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  Future<void> share(Uint8List png, Rect? origin) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/pattern_wallpaper.png');
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        sharePositionOrigin: origin,
      ),
    );
  }
}

final exporterProvider = Provider((ref) => Exporter());

/// The system subject lifting of iOS 17 and later.
class SubjectLifter {
  static const _channel = MethodChannel('patternwallpaper/subject');

  /// An 8-bit mask of the given size, or null where the system has none.
  Future<Uint8List?> mask(Uint8List png, int width, int height) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'subjectMask',
        png,
      );
      if (result?['width'] != width || result?['height'] != height) return null;
      return result?['mask'] as Uint8List?;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final subjectLifterProvider = Provider((ref) => SubjectLifter());
