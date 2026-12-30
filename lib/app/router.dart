import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../ui/core/widgets/app_scaffold.dart';
import '../ui/features/dashboard/views/dashboard_screen.dart';
import '../ui/features/history/views/history_screen.dart';
import '../ui/features/settings/views/categories_screen.dart';
import '../ui/features/settings/views/settings_screen.dart';
import '../ui/features/wallet/views/wallets_screen.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppScaffold(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/history',
              builder: (context, state) => const HistoryScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
              routes: [
                GoRoute(
                  parentNavigatorKey: _rootNavigatorKey,
                  path: 'wallets',
                  builder: (context, state) => const WalletsScreen(),
                ),
                GoRoute(
                  parentNavigatorKey: _rootNavigatorKey,
                  path: 'categories',
                  builder: (context, state) => const CategoriesScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
);
