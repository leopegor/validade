import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../routing/route_names.dart';

class AppBottomNavigationBar extends StatelessWidget {
  const AppBottomNavigationBar({super.key});

  int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location == RouteNames.dashboard) return 0;
    if (location.startsWith(RouteNames.alertRecords)) return 1;
    if (location.startsWith(RouteNames.scanner)) return 2;
    if (location.startsWith(RouteNames.productList)) return 3;
    if (location.startsWith(RouteNames.expiredProducts)) return 4;
    return 0;
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        context.go(RouteNames.dashboard);
        break;
      case 1:
        context.go(RouteNames.alertRecords);
        break;
      case 2:
        context.go(RouteNames.scanner);
        break;
      case 3:
        context.go(RouteNames.productList);
        break;
      case 4:
        context.go(RouteNames.expiredProducts);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: _calculateSelectedIndex(context),
      onDestinationSelected: (index) => _onItemTapped(index, context),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.dashboard_outlined),
          selectedIcon: Icon(Icons.dashboard_rounded),
          label: 'Início',
        ),
        NavigationDestination(
          icon: Icon(Icons.warning_amber_outlined),
          selectedIcon: Icon(Icons.warning_rounded),
          label: 'Alertas',
        ),
        NavigationDestination(
          icon: Icon(Icons.qr_code_scanner_rounded, size: 28),
          label: 'Escanear',
        ),
        NavigationDestination(
          icon: Icon(Icons.inventory_2_outlined),
          selectedIcon: Icon(Icons.inventory_2_rounded),
          label: 'Produtos',
        ),
        NavigationDestination(
          icon: Icon(Icons.dangerous_outlined),
          selectedIcon: Icon(Icons.dangerous_rounded),
          label: 'Vencidos',
        ),
      ],
    );
  }
}
