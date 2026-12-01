import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/error/failures.dart';
import '../../core/error/network_errors.dart';
import '../../features/auth/domain/entities/app_user.dart';
import '../../features/auth/domain/repositories/auth_repository.dart';

/// Sign-in for the dispatcher panel: only accounts with the dispatcher role
/// get in. There is no local data to wipe on sign-out.
class SupabaseDispatcherAuthRepository implements AuthRepository {
  SupabaseDispatcherAuthRepository(this._client);

  final SupabaseClient _client;

  static AppUser? _map(User? user) =>
      user == null ? null : AppUser(id: user.id, email: user.email ?? '');

  @override
  AppUser? get currentUser => _map(_client.auth.currentUser);

  /// A session only counts once the role is confirmed, so the board never
  /// flashes up for a technician account.
  @override
  Stream<AppUser?> watchUser() => _client.auth.onAuthStateChange
      .where(
        (s) =>
            s.event == AuthChangeEvent.signedIn ||
            s.event == AuthChangeEvent.signedOut ||
            s.event == AuthChangeEvent.initialSession,
      )
      .asyncMap((s) async {
        final user = _map(s.session?.user);
        if (user == null) return null;
        return await _isDispatcher(user.id) ? user : null;
      })
      .distinct();

  Future<bool> _isDispatcher(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      return row?['role'] == 'dispatcher';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<AppUser> signIn({
    required String email,
    required String password,
  }) async {
    final AppUser? user;
    try {
      final response = await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      user = _map(response.user);
    } on AuthApiException catch (e) {
      if (e.code == 'invalid_credentials') {
        throw InvalidCredentialsFailure(e.message);
      }
      throw UnknownFailure(e.message);
    } catch (e) {
      if (isNetworkError(e)) throw NetworkFailure(e.toString());
      throw UnknownFailure(e.toString());
    }
    if (user == null) throw const UnknownFailure('No user in response');
    if (!await _isDispatcher(user.id)) {
      await _client.auth.signOut();
      throw const AccessDeniedFailure('not a dispatcher');
    }
    return user;
  }

  @override
  Future<void> signOut() => _client.auth.signOut();
}
