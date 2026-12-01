import '../../core/error/failures.dart';
import '../../core/l10n/l10n.dart';

extension DispatchFailureText on Failure {
  String text(AppLocalizations l10n) => switch (this) {
    NetworkFailure() => l10n.dispatchNetworkError,
    StaleWriteFailure() => l10n.staleWrite,
    AccessDeniedFailure() => l10n.noPermission,
    InvalidCredentialsFailure() ||
    ValidationFailure() ||
    UnknownFailure() => l10n.genericError,
  };
}
