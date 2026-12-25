import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:patternwallpaper_core/patternwallpaper_core.dart';

class ProjectSummary {
  const ProjectSummary(this.id, this.modified, this.thumbnail);

  final String id;
  final DateTime modified;
  final Uint8List? thumbnail;
}

/// One folder per wallpaper: `project.json`, the cut-out PNGs and a thumbnail.
class ProjectStore {
  ProjectStore(this.root);

  final Directory root;

  Directory _dir(String id) => Directory('${root.path}/$id');

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<List<ProjectSummary>> list() async {
    if (!await root.exists()) return const [];
    final result = <ProjectSummary>[];
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      try {
        final json = File('${entry.path}/project.json');
        if (!await json.exists()) continue;
        final modified = await json.lastModified();
        Uint8List? picture;
        try {
          final thumb = File('${entry.path}/thumb.png');
          if (await thumb.exists()) picture = await thumb.readAsBytes();
        } on FileSystemException {
          // The work stays listed without its picture.
        }
        result.add(
          ProjectSummary(
            entry.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
            modified,
            picture,
          ),
        );
      } on FileSystemException {
        // One unreadable folder must not hide the others.
      }
    }
    result.sort((a, b) => b.modified.compareTo(a.modified));
    return result;
  }

  Future<Project> load(String id) async => Project.decode(
    await File('${_dir(id).path}/project.json').readAsString(),
  );

  Future<Uint8List> readPiece(String id, String source) =>
      File('${_dir(id).path}/$source').readAsBytes();

  /// Stores a cut-out and returns its file name.
  Future<String> writePiece(String id, Uint8List png) async {
    final name = 'piece_${DateTime.now().microsecondsSinceEpoch}.png';
    await _write(id, name, png);
    return name;
  }

  Future<void> save(String id, Project project, {Uint8List? thumbnail}) async {
    if (thumbnail != null) await _write(id, 'thumb.png', thumbnail);
    await _write(id, 'project.json', utf8.encode(project.encode()));
  }

  /// Removes cut-outs the saved project no longer refers to.
  Future<void> prune(String id, Project project) async {
    final used = {for (final p in project.pieces) p.source};
    await for (final entry in _dir(id).list()) {
      final name = entry.uri.pathSegments.last;
      if (entry is File && name.startsWith('piece_') && !used.contains(name)) {
        await entry.delete();
      }
    }
  }

  Future<void> delete(String id) async {
    final dir = _dir(id);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  // Write then rename, so a crash never leaves a half-written file.
  Future<void> _write(String id, String name, Uint8List bytes) async {
    final dir = await _dir(id).create(recursive: true);
    final temp = File('${dir.path}/$name.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename('${dir.path}/$name');
  }
}
