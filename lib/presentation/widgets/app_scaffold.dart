import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../providers/auth_provider.dart';
import '../routing/route_names.dart';
import 'app_bottom_navigation_bar.dart';
import 'sync_status_indicator.dart';

class AppScaffold extends ConsumerWidget {
  final Widget child;
  final String? title;
  final List<Widget>? actions;
  final bool showBottomNav;

  const AppScaffold({
    super.key,
    required this.child,
    this.title,
    this.actions,
    this.showBottomNav = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(authStateProvider).value;
    final isAdmin = authUser?.isAdmin ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(title ?? 'Validade Supermercado'),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: SyncStatusIndicator(),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Meu Perfil',
            onPressed: () => context.push(RouteNames.profile),
          ),
          ...?actions,
          const SizedBox(width: 8),
        ],
      ),
      drawerEdgeDragWidth: MediaQuery.sizeOf(context).width,
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(color: AppColors.primary),
              accountName: Text(
                authUser?.fullName ?? 'Operador',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              accountEmail: Text(
                '${authUser?.email ?? ''} • ${authUser?.role.label ?? ''}',
                style: const TextStyle(fontSize: 12),
              ),
              currentAccountPicture: CircleAvatar(
                backgroundColor: AppColors.surface,
                child: Text(
                  authUser?.fullName.isNotEmpty == true
                      ? authUser!.fullName[0].toUpperCase()
                      : 'U',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_rounded),
              title: const Text('Dashboard'),
              onTap: () {
                Navigator.pop(context);
                context.go(RouteNames.dashboard);
              },
            ),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner_rounded),
              title: const Text('Escanear Produto'),
              onTap: () {
                Navigator.pop(context);
                context.push(RouteNames.scanner);
              },
            ),
            ListTile(
              leading: const Icon(Icons.inventory_2_rounded),
              title: const Text('Catálogo de Produtos'),
              onTap: () {
                Navigator.pop(context);
                context.go(RouteNames.productList);
              },
            ),
            ListTile(
              leading: const Icon(Icons.warning_amber_rounded),
              title: const Text('Alertas de Validade'),
              onTap: () {
                Navigator.pop(context);
                context.go(RouteNames.alertRecords);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.dangerous_rounded,
                color: AppColors.statusExpired,
              ),
              title: const Text(
                'Produtos Vencidos',
                style: TextStyle(color: AppColors.statusExpired),
              ),
              onTap: () {
                Navigator.pop(context);
                context.go(RouteNames.expiredProducts);
              },
            ),
            if (isAdmin) ...[
              const Divider(),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'PAINEL ADMINISTRATIVO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMuted,
                    letterSpacing: 1,
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: AppColors.primary,
                ),
                title: const Text('Painel Geral Admin'),
                onTap: () {
                  Navigator.pop(context);
                  context.push(RouteNames.adminDashboard);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_rounded),
                title: const Text('Gerenciar Funcionários'),
                onTap: () {
                  Navigator.pop(context);
                  context.push(RouteNames.adminUsers);
                },
              ),
              ListTile(
                leading: const Icon(Icons.category_rounded),
                title: const Text('Gerenciar Setores'),
                onTap: () {
                  Navigator.pop(context);
                  context.push(RouteNames.adminSectors);
                },
              ),
              ListTile(
                leading: const Icon(Icons.tune_rounded),
                title: const Text('Regras de Alerta'),
                onTap: () {
                  Navigator.pop(context);
                  context.push(RouteNames.adminAlertRules);
                },
              ),
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Sincronização & Fila'),
                onTap: () {
                  Navigator.pop(context);
                  context.push(RouteNames.adminSync);
                },
              ),
            ],
            const Divider(),
            ListTile(
              leading: const Icon(
                Icons.logout_rounded,
                color: AppColors.statusExpired,
              ),
              title: const Text(
                'Sair',
                style: TextStyle(color: AppColors.statusExpired),
              ),
              onTap: () async {
                Navigator.pop(context);
                await ref.read(authStateProvider.notifier).logout();
                if (context.mounted) {
                  context.go(RouteNames.login);
                }
              },
            ),
          ],
        ),
      ),
      body: child,
      bottomNavigationBar: showBottomNav
          ? const AppBottomNavigationBar()
          : null,
    );
  }
}
