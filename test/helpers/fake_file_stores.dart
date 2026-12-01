import 'dart:io';
import 'dart:typed_data';

import 'package:fieldsync/core/error/failures.dart';
import 'package:fieldsync/core/files/local_file_store.dart';
import 'package:fieldsync/core/files/remote_file_store.dart';

class MemoryFileStore implements LocalFileStore {
  final Map<String, Uint8List> files = {};

  @override
  Future<void> write(String relativePath, Uint8List bytes) async =>
      files[relativePath] = bytes;

  @override
  Future<Uint8List> read(String relativePath) async {
    final bytes = files[relativePath];
    if (bytes == null) throw FileSystemException('missing', relativePath);
    return bytes;
  }

  @override
  Future<bool> exists(String relativePath) async =>
      files.containsKey(relativePath);

  @override
  Future<File> file(String relativePath) async => File('/memory/$relativePath');

  @override
  Future<void> clear() async => files.clear();
}

/// Storage bucket stand-in, mirroring Supabase's "already exists" answer.
class FakeRemoteFileStore implements RemoteFileStore {
  final Map<String, Uint8List> objects = {};
  final List<String> uploads = [];
  bool offline = false;

  @override
  Future<void> upload(String path, Uint8List bytes, String contentType) async {
    if (offline) throw const NetworkFailure('offline');
    uploads.add(path);
    objects.putIfAbsent(path, () => bytes);
  }

  @override
  Future<String> signedUrl(String path) async {
    if (offline) throw const NetworkFailure('offline');
    return 'https://storage.test/$path';
  }
}
