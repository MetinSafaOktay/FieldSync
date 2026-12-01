import 'dart:io';
import 'dart:typed_data';

import 'package:injectable/injectable.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Files the app keeps on the device (photos, signatures). Callers work with
/// paths relative to the store; only the store knows where it lives.
abstract interface class LocalFileStore {
  Future<void> write(String relativePath, Uint8List bytes);
  Future<Uint8List> read(String relativePath);
  Future<File> file(String relativePath);
  Future<bool> exists(String relativePath);

  /// Removes every stored file (sign out).
  Future<void> clear();
}

@LazySingleton(as: LocalFileStore)
class DirectoryFileStore implements LocalFileStore {
  DirectoryFileStore([@ignoreParam this._rootOverride]);

  final Directory? _rootOverride;
  Directory? _root;

  Future<Directory> _dir() async {
    if (_root != null) return _root!;
    final base = _rootOverride ?? await getApplicationSupportDirectory();
    return _root = await Directory(
      p.join(base.path, 'files'),
    ).create(recursive: true);
  }

  Future<String> _resolve(String relativePath) async {
    final root = (await _dir()).path;
    final full = p.normalize(p.join(root, relativePath));
    // Never let a stored path escape the store.
    if (!p.isWithin(root, full)) {
      throw ArgumentError.value(relativePath, 'relativePath', 'outside store');
    }
    return full;
  }

  @override
  Future<void> write(String relativePath, Uint8List bytes) async {
    final f = File(await _resolve(relativePath));
    await f.parent.create(recursive: true);
    await f.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List> read(String relativePath) async =>
      File(await _resolve(relativePath)).readAsBytes();

  @override
  Future<File> file(String relativePath) async =>
      File(await _resolve(relativePath));

  @override
  Future<bool> exists(String relativePath) async =>
      File(await _resolve(relativePath)).exists();

  @override
  Future<void> clear() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
    _root = null;
  }
}
