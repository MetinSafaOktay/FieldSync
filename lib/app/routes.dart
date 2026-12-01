import 'package:go_router/go_router.dart';

import '../features/settings/presentation/pages/settings_page.dart';
import '../features/work_orders/presentation/pages/work_orders_page.dart';

abstract final class Routes {
  static const workOrders = '/';
  static const settings = '/settings';
}

GoRouter createRouter() => GoRouter(
  initialLocation: Routes.workOrders,
  routes: [
    GoRoute(path: Routes.workOrders, builder: (_, _) => const WorkOrdersPage()),
    GoRoute(path: Routes.settings, builder: (_, _) => const SettingsPage()),
  ],
);
