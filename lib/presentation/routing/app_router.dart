import 'package:flutter/material.dart';

import '../widgets/empty_state_widget.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/security/branch_login.dart';
import '../../domain/entities/product.dart';
import '../providers/auth_provider.dart';
import '../screens/admin/admin_dashboard_screen.dart';
import '../screens/admin/central_consultation_screen.dart';
import '../screens/admin/central_provisioning_screen.dart';
import '../screens/auth/first_access_screen.dart';
import '../screens/auth/branch_switch_screen.dart';
import '../screens/admin/alert_rules_screen.dart';
import '../screens/admin/sector_management_screen.dart';
import '../screens/admin/sync_management_screen.dart';
import '../screens/admin/user_management_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/reset_password_screen.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/expiration/alert_records_screen.dart';
import '../screens/expiration/batch_expiration_register_screen.dart';
import '../screens/expiration/expired_products_screen.dart';
import '../screens/product/product_detail_screen.dart';
import '../screens/product/product_form_screen.dart';
import '../screens/product/product_list_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/scanner/scanner_screen.dart';
import 'route_names.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(authStateProvider, (_, _) => refresh.value++);
  ref.listen(firstAccessRequiredProvider, (_, _) => refresh.value++);

  final router = GoRouter(
    initialLocation: RouteNames.dashboard,
    refreshListenable: refresh,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final firstAccessRequired = ref.read(firstAccessRequiredProvider);
      final user = authState.asData?.value;
      final isLoggedIn = user?.isActive == true;
      final location = state.matchedLocation;

      if (authState.isLoading ||
          authState.hasError ||
          (!isLoggedIn &&
              (firstAccessRequired.isLoading ||
                  firstAccessRequired.hasError))) {
        return location == RouteNames.startup ? null : RouteNames.startup;
      }

      final isCentralScreen =
          location == RouteNames.centralCompanies ||
          location == RouteNames.centralProvisioning ||
          location == RouteNames.centralConsultation;
      if (user?.isMaster == true) {
        return isCentralScreen || location == RouteNames.centralDashboard
            ? null
            : RouteNames.centralDashboard;
      }

      if (!isLoggedIn && firstAccessRequired.value == true) {
        final canAccessFirstAccess =
            location == RouteNames.login || location == RouteNames.firstAccess;
        if (!canAccessFirstAccess) return RouteNames.login;
      }
      if (branchLoginEnabled && location == RouteNames.firstAccess) {
        return isLoggedIn ? RouteNames.dashboard : RouteNames.login;
      }
      if (!passwordRecoveryAvailable && location == RouteNames.resetPassword) {
        return isLoggedIn ? RouteNames.dashboard : RouteNames.login;
      }
      if (location == RouteNames.startup) {
        return isLoggedIn ? RouteNames.dashboard : RouteNames.login;
      }

      final isAuthScreen =
          location == RouteNames.login ||
          location == RouteNames.resetPassword ||
          location == RouteNames.firstAccess;
      if (!isLoggedIn && !isAuthScreen) return RouteNames.login;
      if (isLoggedIn &&
          (location == RouteNames.login ||
              location == RouteNames.resetPassword ||
              location == RouteNames.firstAccess)) {
        return RouteNames.dashboard;
      }

      if (location.startsWith('/admin') &&
          (user == null || !user.isAdmin || !user.isActive)) {
        return RouteNames.dashboard;
      }

      final extra = state.extra;
      if (location == RouteNames.batchExpirationRegister && extra is! Product) {
        return RouteNames.productList;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: RouteNames.startup,
        builder: (context, state) => const _AuthStartupScreen(),
      ),
      GoRoute(
        path: RouteNames.firstAccess,
        builder: (context, state) => const FirstAccessScreen(),
      ),
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: RouteNames.resetPassword,
        builder: (context, state) => const ResetPasswordScreen(),
      ),
      GoRoute(
        path: RouteNames.dashboard,
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: RouteNames.scanner,
        builder: (context, state) => const ScannerScreen(),
      ),
      GoRoute(
        path: RouteNames.productList,
        builder: (context, state) => const ProductListScreen(),
      ),
      GoRoute(
        path: RouteNames.productDetail,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return ProductDetailScreen(productId: id);
        },
      ),
      GoRoute(
        path: RouteNames.productForm,
        builder: (context, state) {
          Product? initialProduct;
          String? initialGtin;
          var skipInitialGtinLookup = false;
          bool continueToExpiration = false;

          final extra = state.extra;
          if (extra is Product) {
            initialProduct = extra;
          } else if (extra is Map<String, dynamic>) {
            initialProduct = extra['initialProduct'] as Product?;
            initialGtin = extra['initialGtin'] as String?;
            skipInitialGtinLookup = extra['skipInitialGtinLookup'] == true;
            continueToExpiration =
                extra['continueToExpiration'] as bool? ?? false;
          }

          return ProductFormScreen(
            initialProduct: initialProduct,
            initialGtin: initialGtin,
            skipInitialGtinLookup: skipInitialGtinLookup,
            continueToExpiration: continueToExpiration,
          );
        },
      ),
      GoRoute(
        path: RouteNames.batchExpirationRegister,
        builder: (context, state) =>
            BatchExpirationRegisterScreen(product: state.extra as Product),
      ),
      GoRoute(
        path: RouteNames.alertRecords,
        builder: (context, state) => const AlertRecordsScreen(),
      ),
      GoRoute(
        path: RouteNames.expiredProducts,
        builder: (context, state) => const ExpiredProductsScreen(),
      ),
      GoRoute(
        path: RouteNames.profile,
        builder: (context, state) => const ProfileScreen(),
      ),

      GoRoute(
        path: RouteNames.centralConsultation,
        builder: (context, state) => const CentralConsultationScreen(),
      ),

      if (branchLoginEnabled)
        GoRoute(
          path: RouteNames.branchSwitch,
          builder: (context, state) => const BranchSwitchScreen(),
        ),

      GoRoute(
        path: RouteNames.centralDashboard,
        redirect: (_, _) =>
            ref.read(authStateProvider).asData?.value?.isMaster == true
            ? null
            : RouteNames.dashboard,
        builder: (context, state) => const CentralDashboardScreen(),
      ),
      GoRoute(
        path: RouteNames.centralCompanies,
        builder: (context, state) => const CentralCompaniesScreen(),
      ),
      GoRoute(
        path: RouteNames.centralProvisioning,
        builder: (context, state) => CentralProvisioningScreen(
          showUsers: state.uri.queryParameters['tab'] == 'users',
        ),
      ),

      // Rotas Administrativas
      GoRoute(
        path: RouteNames.adminDashboard,
        builder: (context, state) => const AdminDashboardScreen(),
      ),
      GoRoute(
        path: RouteNames.adminUsers,
        builder: (context, state) => const UserManagementEntryScreen(),
      ),
      GoRoute(
        path: RouteNames.adminSectors,
        builder: (context, state) => const SectorManagementScreen(),
      ),
      GoRoute(
        path: RouteNames.adminAlertRules,
        builder: (context, state) => const AlertRulesScreen(),
      ),
      GoRoute(
        path: RouteNames.adminSync,
        builder: (context, state) => const SyncManagementScreen(),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

class _AuthStartupScreen extends ConsumerWidget {
  const _AuthStartupScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    final firstAccessRequired = ref.watch(firstAccessRequiredProvider);
    final hasError = auth.hasError || firstAccessRequired.hasError;
    return Scaffold(
      body: Center(
        child: hasError
            ? EmptyStateWidget.retry(
                title: 'Não foi possível verificar o acesso',
                message: 'Tente verificar o acesso novamente.',
                onAction: () {
                  ref.invalidate(authStateProvider);
                  ref.invalidate(firstAccessRequiredProvider);
                },
              )
            : const CircularProgressIndicator(
                semanticsLabel: 'Verificando acesso',
              ),
      ),
    );
  }
}
