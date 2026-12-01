import '../entities/app_user.dart';

abstract interface class AuthRepository {
  /// The signed-in user, restored from local storage on startup.
  /// Available offline: an expired access token is refreshed once the
  /// device is back online, the user stays signed in meanwhile.
  AppUser? get currentUser;

  /// Emits whenever the user signs in or out.
  Stream<AppUser?> watchUser();

  /// Throws a `Failure` (see core/error/failures.dart).
  Future<AppUser> signIn({required String email, required String password});

  /// Signs out and wipes all locally stored data.
  Future<void> signOut();
}
