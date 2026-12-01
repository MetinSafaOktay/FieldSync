import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/cubit/auth_cubit.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/settings/presentation/pages/settings_page.dart';
import '../features/sync/presentation/pages/sync_issues_page.dart';
import '../features/work_orders/presentation/pages/work_order_detail_page.dart';
import '../features/work_orders/presentation/pages/work_orders_page.dart';

abstract final class Routes {
  static const login = '/login';
  static const workOrders = '/';
  static const settings = '/settings';
  static const syncIssues = '/sync-issues';
  static String workOrder(String id) => '/work-orders/$id';
}

GoRouter createRouter(AuthCubit auth) => GoRouter(
  initialLocation: Routes.workOrders,
  refreshListenable: _StreamListenable(auth.stream),
  redirect: (context, state) {
    final signedIn = auth.state.isAuthenticated;
    final atLogin = state.matchedLocation == Routes.login;
    if (!signedIn) return atLogin ? null : Routes.login;
    if (atLogin) return Routes.workOrders;
    return null;
  },
  routes: [
    GoRoute(path: Routes.login, builder: (_, _) => const LoginPage()),
    GoRoute(
      path: Routes.workOrders,
      builder: (_, _) => const WorkOrdersPage(),
      routes: [
        GoRoute(
          path: 'work-orders/:id',
          builder: (_, state) =>
              WorkOrderDetailPage(id: state.pathParameters['id']!),
        ),
      ],
    ),
    GoRoute(path: Routes.settings, builder: (_, _) => const SettingsPage()),
    GoRoute(path: Routes.syncIssues, builder: (_, _) => const SyncIssuesPage()),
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
