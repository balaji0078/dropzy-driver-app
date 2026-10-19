import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Evidence photos are copied into the app documents directory at capture
/// time (never left at the image picker's temp path), so a queued upload
/// survives the app being killed (CLIENT_CONTRACTS.md §3.6).
class PhotoStore {
  PhotoStore({Future<Directory> Function()? baseDir})
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;
  static const _uuid = Uuid();

  Future<Directory> _dir() async {
    final d = Directory(p.join((await _baseDir()).path, 'evidence'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Copies [tempPath] and returns the persisted path.
  Future<String> persist(String tempPath) async {
    final ext = p.extension(tempPath).isEmpty ? '.jpg' : p.extension(tempPath);
    final target = p.join((await _dir()).path, '${_uuid.v4()}$ext');
    await File(tempPath).copy(target);
    return target;
  }

  Future<void> delete(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {/* best effort */}
  }
}
