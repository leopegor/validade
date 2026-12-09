import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/sync_status.dart';
import '../../../core/utils/barcode_validator.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sync_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/manual_barcode_dialog.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/urgency_badge.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  static bool _needsReview(String source) {
    return !const {'manual', 'local_reviewed'}.contains(source);
  }

  Future<void> _handleManualBarcode(BuildContext context, WidgetRef ref) async {
    final code = await ManualBarcodeDialog.show(context);
    if (code == null || code.isEmpty) return;
    final barcode = BarcodeValidator.normalize(code);
    if (barcode.isEmpty) return;

    final product = await ref
        .read(productActionsProvider)
        .findByGtinOrExternal(barcode);
    if (!context.mounted) return;

    if (product == null) {
      context.push(
        RouteNames.productForm,
        extra: {'initialGtin': barcode, 'continueToExpiration': true},
      );
    } else if (_needsReview(product.source)) {
      context.push(
        RouteNames.productForm,
        extra: {'initialProduct': product, 'continueToExpiration': true},
      );
    } else {
      context.push(RouteNames.batchExpirationRegister, extra: product);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metricsAsync = ref.watch(dashboardMetricsProvider);
    final currentUser = ref.watch(authStateProvider).value;
    final syncStatus = ref.watch(syncStatusStreamProvider).value;
    final pendingCount = ref.watch(pendingSyncCountProvider).value ?? 0;

    return AppScaffold(
      title: 'Validade Supermercado',
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardMetricsProvider);
          try {
            await ref.read(dashboardMetricsProvider.future);
          } on Exception {
            // The metrics section displays the error and retry action.
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (syncStatus != null && syncStatus != SyncStatus.synced)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: syncStatus == SyncStatus.error
                        ? AppColors.statusExpiredBg
                        : AppColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        syncStatus == SyncStatus.error
                            ? Icons.cloud_off_rounded
                            : Icons.cloud_sync_rounded,
                        color: syncStatus == SyncStatus.error
                            ? AppColors.statusExpired
                            : AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${syncStatus.label} • $pendingCount item(ns) na fila. O app continua funcionando offline.',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              // Saudação ao Operador
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Olá, ${currentUser?.fullName.split(' ').first ?? 'Operador'}!',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Acompanhamento de validades',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  CircleAvatar(
                    backgroundColor: AppColors.primaryContainer,
                    child: Text(
                      currentUser?.fullName.isNotEmpty == true
                          ? currentUser!.fullName[0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Grade de Indicadores (KPI Cards)
              metricsAsync.when(
                data: (metrics) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              title: 'Produtos Vencidos',
                              value: metrics.expiredCount.toString(),
                              icon: Icons.dangerous_rounded,
                              color: AppColors.statusExpired,
                              iconColor: AppColors.statusExpiredIcon,
                              onTap: () =>
                                  context.go(RouteNames.expiredProducts),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: StatCard(
                              title: 'Em Alerta (<30d)',
                              value: metrics.nearExpiryCount.toString(),
                              icon: Icons.warning_amber_rounded,
                              color: AppColors.statusWarning,
                              iconColor: AppColors.statusWarningIcon,
                              onTap: () => context.go(RouteNames.alertRecords),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              title: 'Produtos Ativos',
                              value: metrics.totalMonitoredProducts.toString(),
                              icon: Icons.inventory_2_rounded,
                              color: AppColors.primary,
                              onTap: () => context.go(RouteNames.productList),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: StatCard(
                              title: 'Lotes Monitorados',
                              value: metrics.totalActiveRecords.toString(),
                              icon: Icons.format_list_bulleted_rounded,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, _) => EmptyStateWidget.retry(
                  title: 'Falha ao carregar',
                  message: 'Não foi possível carregar indicadores.',
                  onAction: () => ref.invalidate(dashboardMetricsProvider),
                ),
              ),
              const SizedBox(height: 24),

              // Acesso Rápido Destacado
              const Text(
                'Ações Rápidas',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => context.push(RouteNames.scanner),
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Escanear'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _handleManualBarcode(context, ref),
                      icon: const Icon(Icons.keyboard_alt_outlined),
                      label: const Text('Digitar'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Lista de Urgência (Produtos que demandam atenção imediata)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Prioridade de Atenção',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  TextButton(
                    onPressed: () => context.go(RouteNames.alertRecords),
                    child: const Text('Ver Todos'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              metricsAsync.when(
                data: (metrics) {
                  if (metrics.urgentRecords.isEmpty) {
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.outlineVariant),
                      ),
                      child: const Column(
                        children: [
                          Icon(
                            Icons.check_circle_outline_rounded,
                            size: 40,
                            color: AppColors.statusNormal,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Tudo sob controle!',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Nenhum produto vencendo nos próximos dias.',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: metrics.urgentRecords.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final record = metrics.urgentRecords[index];
                      final product = record.product;

                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          leading: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color:
                                  record.urgency?.backgroundColor ??
                                  AppColors.surfaceVariant,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              record.urgency?.icon ?? Icons.alarm,
                              color:
                                  record.urgency?.iconColor ??
                                  AppColors.primary,
                            ),
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  product?.name ?? 'Produto',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (record.urgency != null) ...[
                                const SizedBox(width: 6),
                                UrgencyBadge(
                                  urgency: record.urgency!,
                                  daysRemaining: record.daysRemaining,
                                ),
                              ],
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text(
                                    'Validade: ${DateFormatter.format(record.expirationDate)}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Qtd: ${record.quantity.toStringAsFixed(record.quantity.truncateToDouble() == record.quantity ? 0 : 2)} ${product?.unit.code ?? 'UN'}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Setor: ${record.sector?.name ?? 'Não definido'} ${record.hasBatch ? '• Lote: ${record.batchNumber}' : ''}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          trailing: const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 14,
                          ),
                          onTap: () {
                            if (product != null) {
                              context.push('/products/${product.id}');
                            }
                          },
                        ),
                      );
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
