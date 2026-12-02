import '../../core/error/failures.dart';
import '../../core/l10n/l10n.dart';

extension DispatchFailureText on Failure {
  String text(AppLocalizations l10n) => switch (this) {
    NetworkFailure() => l10n.dispatchNetworkError,
    StaleWriteFailure() => l10n.staleWrite,
    AccessDeniedFailure() => l10n.noPermission,
    ValidationFailure(code: ValidationCode.emailTaken) => l10n.emailTaken,
    ValidationFailure(code: ValidationCode.weakPassword) => l10n.weakPassword,
    ValidationFailure(code: ValidationCode.hasOpenWorkOrders) =>
      l10n.hasOpenWorkOrders,
    InvalidCredentialsFailure() ||
    ValidationFailure() ||
    UnknownFailure() => l10n.genericError,
  };
}
