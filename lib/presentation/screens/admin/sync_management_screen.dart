import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../domain/entities/sync_status.dart';
import '../../providers/app_providers.dart';
import '../../providers/sync_provider.dart';

final syncQueueListProvider = FutureProvider.autoDispose<List<SyncQueueItem>>((
  ref,
) async {
  final syncRepo = ref.watch(syncRepositoryProvider);
  return await syncRepo.getPendingQueueItems();
});

class SyncManagementScreen extends ConsumerWidget {
  const SyncManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(syncQueueListProvider);
    final syncStatusAsync = ref.watch(syncStatusStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fila de Sincronização'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'refresh') {
                ref.invalidate(syncQueueListProvider);
              } else if (value == 'reset') {
                await ref.read(syncActionsProvider).resetCursor();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cursor de sincronização reiniciado.'),
                    ),
                  );
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'refresh', child: Text('Atualizar Lista')),
              PopupMenuItem(value: 'reset', child: Text('Reiniciar Cursor')),
            ],
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        await ref
                            .read(syncRepositoryProvider)
                            .clearCompletedQueue();
                        ref.invalidate(syncQueueListProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Fila limpa com sucesso.'),
                            ),
                          );
                        }
                      },
                      child: const Text('Limpar Concluídos'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        await ref.read(syncActionsProvider).syncNow();
                        ref.invalidate(syncQueueListProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sincronização forçada iniciada.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('Sincronizar Já'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const AppBottomNavigationBar(),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: AppColors.surfaceVariant,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Status da Conexão:',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      syncStatusAsync.value?.label ?? 'Sincronizado',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'Padrão Outbox Ativo',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: queueAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.cloud_done_outlined,
                          size: 48,
                          color: AppColors.statusNormal,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Fila de saída limpa!',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Todas as alterações locais foram processadas.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = items[index];

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: item.operation == 'DELETE'
                                        ? AppColors.statusExpiredBg
                                        : AppColors.primaryContainer,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.operation,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color: item.operation == 'DELETE'
                                          ? AppColors.statusExpired
                                          : AppColors.primary,
                                    ),
                                  ),
                                ),
                                Text(
                                  'Status: ${item.status.toUpperCase()}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Entidade: ${item.entityName} • ID: ${item.entityId}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Criado em: ${DateFormatter.formatWithTime(item.createdAt)} • Tentativas: ${item.retryCount}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (item.errorMessage != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Erro: ${item.errorMessage}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.statusExpired,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erro: $err')),
            ),
          ),
        ],
      ),
    );
  }
}
