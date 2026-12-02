import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/l10n.dart';
import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/auth/presentation/pages/login_page.dart';
import 'presentation/board/board_page.dart';
import 'presentation/customers/customers_page.dart';
import 'presentation/technicians/technicians_page.dart';

abstract final class DispatchRoutes {
  static const login = '/login';
  static const board = '/';
  static const customers = '/customers';
  static const technicians = '/technicians';
  static String workOrder(String id) => '/work-orders/$id';
}

GoRouter createDispatchRouter(AuthCubit auth) => GoRouter(
  initialLocation: DispatchRoutes.board,
  refreshListenable: _StreamListenable(auth.stream),
  redirect: (context, state) {
    final signedIn = auth.state.isAuthenticated;
    final atLogin = state.matchedLocation == DispatchRoutes.login;
    if (!signedIn) return atLogin ? null : DispatchRoutes.login;
    if (atLogin) return DispatchRoutes.board;
    return null;
  },
  routes: [
    GoRoute(
      path: DispatchRoutes.login,
      builder: (context, _) =>
          LoginPage(subtitle: context.l10n.dispatchLoginSubtitle),
    ),
    // One page for the board, with the selected work order in the URL so
    // a detail view can be linked and survives a reload.
    GoRoute(
      path: DispatchRoutes.board,
      pageBuilder: (_, _) => const NoTransitionPage(child: BoardPage()),
      routes: [
        GoRoute(
          path: 'work-orders/:id',
          pageBuilder: (_, state) => NoTransitionPage(
            child: BoardPage(selectedId: state.pathParameters['id']),
          ),
        ),
      ],
    ),
    GoRoute(
      path: DispatchRoutes.customers,
      pageBuilder: (_, _) => const NoTransitionPage(child: CustomersPage()),
    ),
    GoRoute(
      path: DispatchRoutes.technicians,
      pageBuilder: (_, _) => const NoTransitionPage(child: TechniciansPage()),
    ),
  ],
);

/// Re-runs router redirects whenever the auth state changes.
class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
