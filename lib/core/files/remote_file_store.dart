import 'dart:typed_data';

import 'package:injectable/injectable.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../error/failures.dart';
import '../error/network_errors.dart';

/// Files in the private `attachments` storage bucket.
abstract interface class RemoteFileStore {
  /// Uploads [bytes] to [path]. Idempotent: a file that is already there
  /// (e.g. the previous attempt's response was lost) counts as uploaded.
  Future<void> upload(String path, Uint8List bytes, String contentType);

  /// Short-lived URL to show a file this device does not have locally.
  Future<String> signedUrl(String path);
}

@LazySingleton(as: RemoteFileStore)
class SupabaseRemoteFileStore implements RemoteFileStore {
  SupabaseRemoteFileStore(this._client);

  static const bucket = 'attachments';
  static const timeout = Duration(seconds: 60);

  final SupabaseClient _client;

  @override
  Future<void> upload(String path, Uint8List bytes, String contentType) async {
    try {
      await _client.storage
          .from(bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          )
          .timeout(timeout);
    } on StorageException catch (e) {
      // Paths contain the attachment id, so an existing object is ours.
      if (e.statusCode == '409' || e.message.contains('already exists')) {
        return;
      }
      throw UnknownFailure('upload failed: ${e.message}');
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      rethrow;
    }
  }

  @override
  Future<String> signedUrl(String path) async {
    try {
      return await _client.storage
          .from(bucket)
          .createSignedUrl(path, 60 * 60)
          .timeout(const Duration(seconds: 15));
    } on StorageException catch (e) {
      throw UnknownFailure(e.message);
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      rethrow;
    }
  }
}
