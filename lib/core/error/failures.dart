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

/// A business rule was violated; [code] identifies which one.
final class ValidationFailure extends Failure {
  const ValidationFailure(this.code);

  final ValidationCode code;

  @override
  String toString() => 'ValidationFailure(${code.name})';
}

enum ValidationCode {
  invalidTransition,
  checklistIncomplete,
  workOrderClosed,
  emptyNote,
  signatureRequired,
}
