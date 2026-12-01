/// Errors that cross layer boundaries. Data sources translate SDK exceptions
/// into these so the presentation layer never depends on Supabase types.
sealed class Failure implements Exception {
  const Failure([this.message]);

  final String? message;

  @override
  String toString() => '$runtimeType(${message ?? ''})';
}

/// The server could not be reached (offline, timeout, DNS...).
final class NetworkFailure extends Failure {
  const NetworkFailure([super.message]);
}

final class InvalidCredentialsFailure extends Failure {
  const InvalidCredentialsFailure([super.message]);
}

final class UnknownFailure extends Failure {
  const UnknownFailure([super.message]);
}
