import 'dart:async';

import 'package:injectable/injectable.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/database/app_database.dart';
import '../../../core/error/failures.dart';
import '../../../core/error/network_errors.dart';
import '../../../core/files/local_file_store.dart';
import '../domain/entities/app_user.dart';
import '../domain/repositories/auth_repository.dart';

@LazySingleton(as: AuthRepository)
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, this._db, this._files);

  final SupabaseClient _client;
  final AppDatabase _db;
  final LocalFileStore _files;

  static AppUser? _map(User? user) =>
      user == null ? null : AppUser(id: user.id, email: user.email ?? '');

  @override
  AppUser? get currentUser => _map(_client.auth.currentUser);

  @override
  Stream<AppUser?> watchUser() => _client.auth.onAuthStateChange
      .where(
        (s) =>
            s.event == AuthChangeEvent.signedIn ||
            s.event == AuthChangeEvent.signedOut ||
            s.event == AuthChangeEvent.initialSession,
      )
      .map((s) => _map(s.session?.user))
      .distinct();

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = _map(response.user);
      if (user == null) throw const UnknownFailure('No user in response');
      return user;
    } on AuthApiException catch (e) {
      if (e.code == 'invalid_credentials') {
        throw InvalidCredentialsFailure(e.message);
      }
      throw UnknownFailure(e.message);
    } on Failure {
      rethrow;
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      throw UnknownFailure(e.toString());
    }
  }

  @override
  Future<void> signOut() async {
    try {
      // Local scope (the default): works offline, the server session simply
      // expires.
      await _client.auth.signOut();
    } finally {
      await _db.clearAll();
      await _files.clear();
    }
  }
}
