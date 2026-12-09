import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expiration_provider.dart';
import '../../providers/sector_provider.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/confirmation_dialog.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/urgency_badge.dart';

class ExpiredProductsScreen extends ConsumerWidget {
  const ExpiredProductsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expiredAsync = ref.watch(expiredRecordsProvider);
    final sectorsAsync = ref.watch(sectorsProvider);
    final selectedSectorId = ref.watch(expirationSectorFilterProvider);
    final currentUser = ref.watch(authStateProvider).value;

    return AppScaffold(
      title: 'Produtos Vencidos',
      child: Column(
        children: [
          // Banner de Alerta Informativo
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: AppColors.statusExpiredBg,
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: AppColors.statusExpiredIcon,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Retire os produtos vencidos da gôndola e toque em "Zerar Estoque" para registrar a baixa no monitoramento.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.statusExpired,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Filtro por Setor
          sectorsAsync.when(
            data: (sectors) {
              return SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: const Text('Todos'),
                        selected: selectedSectorId == null,
                        onSelected: (_) {
                          ref
                                  .read(expirationSectorFilterProvider.notifier)
                                  .state =
                              null;
                        },
                      ),
                    ),
                    ...sectors.map((s) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(s.name),
                          selected: selectedSectorId == s.id,
                          onSelected: (selected) {
                            ref
                                .read(expirationSectorFilterProvider.notifier)
                                .state = selected
                                ? s.id
                                : null;
                          },
                        ),
                      );
                    }),
                  ],
                ),
              );
            },
            loading: () => const SizedBox(height: 48),
            error: (error, stack) => const SizedBox.shrink(),
          ),

          // Lista de Vencidos
          Expanded(
            child: expiredAsync.when(
              data: (records) {
                if (records.isEmpty) {
                  if (selectedSectorId != null) {
                    return EmptyStateWidget(
                      icon: Icons.search_off_rounded,
                      title: 'Nenhum lote vencido neste setor',
                      message: 'Veja todos os setores para ampliar a consulta.',
                      actionLabel: 'Ver todos os setores',
                      actionIcon: Icons.filter_alt_off_outlined,
                      onAction: () =>
                          ref
                                  .read(expirationSectorFilterProvider.notifier)
                                  .state =
                              null,
                    );
                  }
                  return const EmptyStateWidget(
                    icon: Icons.verified_user_rounded,
                    title: 'Nenhum produto vencido',
                    message:
                        'Os lotes vencidos com estoque ativo aparecem aqui.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: records.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final record = records[index];
                    final product = record.product;

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    product?.name ?? 'Produto',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                if (record.urgency != null)
                                  UrgencyBadge(
                                    urgency: record.urgency!,
                                    daysRemaining: record.daysRemaining,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Text(
                                  'Venceu em: ${DateFormatter.format(record.expirationDate)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.statusExpired,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'Qtd: ${record.quantity.toStringAsFixed(record.quantity.truncateToDouble() == record.quantity ? 0 : 2)} ${product?.unit.code ?? 'UN'}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Setor: ${record.sector?.name ?? 'Não definido'} ${record.hasBatch ? '• Lote: ${record.batchNumber}' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const Divider(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    if (product != null) {
                                      context.push('/products/${product.id}');
                                    }
                                  },
                                  child: const Text('Ver Produto'),
                                ),
                                if (currentUser?.isAdmin == true ||
                                    record.userId == currentUser?.id)
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      final confirmed =
                                          await ConfirmationDialog.show(
                                            context,
                                            title: 'Confirmar Baixa do Lote',
                                            content:
                                                'Confirma que as ${record.quantity} unidades do lote ${record.batchNumber ?? ''} foram recolhidas e a quantidade agora é ZERO?',
                                            confirmLabel: 'Zerar Estoque',
                                            confirmColor:
                                                AppColors.statusExpired,
                                          );

                                      if (!context.mounted) return;
                                      if (confirmed) {
                                        try {
                                          await ref
                                              .read(expirationActionsProvider)
                                              .updateQuantity(record.id, 0);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Lote recolhido e quantidade zerada com sucesso.',
                                                    ),
                                                  ),
                                                );
                                          }
                                        } catch (e) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                                  SnackBar(
                                                    content: Text('Erro: $e'),
                                                    backgroundColor:
                                                        AppColors.statusExpired,
                                                  ),
                                                );
                                          }
                                        }
                                      }
                                    },
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                      size: 16,
                                    ),
                                    label: const Text('Zerar Estoque'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.statusExpired,
                                      minimumSize: const Size(120, 38),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => EmptyStateWidget.retry(
                title: 'Falha ao carregar',
                message: 'Não foi possível carregar lotes vencidos.',
                onAction: () => ref.invalidate(expiredRecordsProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
