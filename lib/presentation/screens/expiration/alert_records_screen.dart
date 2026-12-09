import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../domain/entities/expiration_urgency.dart';
import '../../providers/expiration_provider.dart';
import '../../providers/sector_provider.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/empty_state_widget.dart';
import '../../widgets/urgency_badge.dart';

class AlertRecordsScreen extends ConsumerStatefulWidget {
  const AlertRecordsScreen({super.key});

  @override
  ConsumerState<AlertRecordsScreen> createState() => _AlertRecordsScreenState();
}

class _AlertRecordsScreenState extends ConsumerState<AlertRecordsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final recordsAsync = ref.watch(activeExpirationRecordsProvider);
    final sectorsAsync = ref.watch(sectorsProvider);
    final selectedSectorId = ref.watch(expirationSectorFilterProvider);

    return AppScaffold(
      title: 'Alertas de Validade',
      child: Column(
        children: [
          // Barra de Pesquisa Rápida
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Filtrar por produto ou lote...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        tooltip: 'Limpar pesquisa',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onChanged: (val) =>
                  setState(() => _searchQuery = val.trim().toLowerCase()),
            ),
          ),

          // Chips de Setor
          sectorsAsync.when(
            data: (sectors) {
              return SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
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

          const Divider(height: 16),

          // Lista de Alertas
          Expanded(
            child: recordsAsync.when(
              data: (records) {
                // Filtra apenas registros que estão em alerta (não normais) e atendem à pesquisa
                final filtered = records.where((r) {
                  final isAlert = r.urgency != ExpirationUrgency.normal;
                  if (!isAlert) return false;

                  if (_searchQuery.isNotEmpty) {
                    final name = r.product?.name.toLowerCase() ?? '';
                    final brand = r.product?.brand?.toLowerCase() ?? '';
                    final batch = r.batchNumber?.toLowerCase() ?? '';
                    return name.contains(_searchQuery) ||
                        brand.contains(_searchQuery) ||
                        batch.contains(_searchQuery);
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  if (_searchQuery.isNotEmpty || selectedSectorId != null) {
                    return EmptyStateWidget(
                      icon: Icons.search_off_rounded,
                      title: 'Nenhum alerta com esses filtros',
                      message:
                          'Limpe a busca e o setor para ver todos os alertas.',
                      actionLabel: 'Limpar filtros',
                      actionIcon: Icons.filter_alt_off_outlined,
                      onAction: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                        ref
                                .read(expirationSectorFilterProvider.notifier)
                                .state =
                            null;
                      },
                    );
                  }
                  return const EmptyStateWidget(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'Nenhum alerta pendente',
                    message: 'Os lotes próximos ao vencimento aparecem aqui.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final record = filtered[index];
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
                                record.urgency?.iconColor ?? AppColors.primary,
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
                            if (record.urgency != null)
                              UrgencyBadge(
                                urgency: record.urgency!,
                                daysRemaining: record.daysRemaining,
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              'Vencimento: ${DateFormatter.format(record.expirationDate)} • Qtd: ${record.quantity} ${product?.unit.code ?? 'UN'}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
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
              error: (_, _) => EmptyStateWidget.retry(
                title: 'Falha ao carregar',
                message: 'Não foi possível carregar alertas de validade.',
                onAction: () => ref.invalidate(activeExpirationRecordsProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
