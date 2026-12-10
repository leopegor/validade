import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_colors.dart';
import '../../core/security/branch_login.dart';
import '../providers/auth_provider.dart';
import '../providers/central_consultation_provider.dart';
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
    final canConsultCentrally =
        ref.watch(centralConsultationAccessProvider).asData?.value == true;
    final isAdmin = authUser?.isAdmin ?? false;
    final roleLabel = canConsultCentrally
        ? 'Administração central'
        : authUser?.isAdmin == true
        ? (branchLoginEnabled ? 'Administrador da filial' : 'Administrador')
        : authUser?.role.label;
    final accountFields = [?authUser?.email, ?roleLabel];

    Widget shortcut(
      IconData icon,
      String label,
      String route, {
      bool replace = false,
    }) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      onTap: () {
        Navigator.pop(context);
        if (replace) {
          context.go(route);
        } else {
          context.push(route);
        }
      },
    );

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
                accountFields.join(' • '),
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
            if (!showBottomNav) ...[
              const _DrawerSectionTitle('Operação'),
              shortcut(
                Icons.dashboard_outlined,
                'Início',
                RouteNames.dashboard,
                replace: true,
              ),
              shortcut(
                Icons.warning_amber_outlined,
                'Alertas',
                RouteNames.alertRecords,
                replace: true,
              ),
              shortcut(
                Icons.qr_code_scanner_rounded,
                'Escanear',
                RouteNames.scanner,
              ),
              shortcut(
                Icons.inventory_2_outlined,
                'Produtos',
                RouteNames.productList,
                replace: true,
              ),
              shortcut(
                Icons.dangerous_outlined,
                'Vencidos',
                RouteNames.expiredProducts,
                replace: true,
              ),
              const Divider(),
            ],
            if (canConsultCentrally) ...[
              const _DrawerSectionTitle('Administração central'),
              shortcut(
                Icons.query_stats_outlined,
                'Consulta central',
                RouteNames.centralConsultation,
              ),
              shortcut(
                Icons.business_outlined,
                'Empresas e filiais',
                RouteNames.centralCompanies,
              ),
              shortcut(
                Icons.people_outline,
                'Usuários e vínculos',
                '${RouteNames.centralProvisioning}?tab=users',
              ),
            ],
            if (isAdmin) ...[
              if (canConsultCentrally) const Divider(),
              shortcut(
                Icons.admin_panel_settings_outlined,
                'Administração da filial',
                RouteNames.adminDashboard,
              ),
            ],
            if (canConsultCentrally || isAdmin) const Divider(),
            const _DrawerSectionTitle('Sessão'),
            if (branchLoginEnabled && authUser != null)
              shortcut(
                Icons.storefront_outlined,
                'Trocar filial',
                RouteNames.branchSwitch,
              ),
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

class _DrawerSectionTitle extends StatelessWidget {
  const _DrawerSectionTitle(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelMedium
          ?.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.bold),
    ),
  );
}
