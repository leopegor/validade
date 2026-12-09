import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/failures.dart';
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

  Future<void> _reconnect(BuildContext context, WidgetRef ref) async {
    final actions = ref.read(syncActionsProvider);
    final connected = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReconnectDialog(onConnect: actions.reconnect),
    );
    if (connected != true || !context.mounted) return;

    await actions.syncNow();
    if (context.mounted) ref.invalidate(syncQueueListProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queueAsync = ref.watch(syncQueueListProvider);
    final syncStatusAsync = ref.watch(syncStatusStreamProvider);
    final client = ref.watch(supabaseClientProvider);
    final needsSession = client != null && client.auth.currentSession == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Fila de Sincronização'),
        actions: [
          IconButton(
            tooltip: 'Reconectar ao Supabase',
            icon: const Icon(Icons.cloud_outlined),
            onPressed: client == null ? null : () => _reconnect(context, ref),
          ),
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
                            SnackBar(
                              content: Text(
                                ref.read(syncRepositoryProvider).lastError ?? 'Confira os envios que ainda estão na fila.',
                              ),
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
                      syncStatusAsync.value?.label ??
                          (syncStatusAsync.hasError
                              ? 'Status indisponível'
                              : 'Verificando…'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const Icon(Icons.cloud_sync_outlined, color: AppColors.primary),
              ],
            ),
          ),
          if (needsSession)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: OutlinedButton.icon(
                onPressed: () => _reconnect(context, ref),
                icon: const Icon(Icons.cloud_off_outlined),
                label: const Text('Reconectar para enviar os itens'),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: queueAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.cloud_done_outlined,
                    title: 'Nenhum envio na fila',
                    message: 'Alterações que aguardam envio aparecem aqui.',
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
                            if (item.status == 'failed')
                              TextButton.icon(
                                onPressed: () async {
                                  await ref
                                      .read(syncActionsProvider)
                                      .retryItem(item.id);
                                  if (context.mounted) {
                                    ref.invalidate(syncQueueListProvider);
                                  }
                                },
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('Reenviar item'),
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
                message: 'Não foi possível carregar fila de sincronização.',
                onAction: () => ref.invalidate(syncQueueListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReconnectDialog extends StatefulWidget {
  const _ReconnectDialog({required this.onConnect});

  final Future<void> Function(String password) onConnect;

  @override
  State<_ReconnectDialog> createState() => _ReconnectDialogState();
}

class _ReconnectDialogState extends State<_ReconnectDialog> {
  final _password = TextEditingController();
  bool _isConnecting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isConnecting) return;
    if (_password.text.isEmpty) {
      setState(() => _error = 'Informe a senha da conta.');
      return;
    }

    setState(() {
      _isConnecting = true;
      _error = null;
    });
    try {
      await widget.onConnect(_password.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _error = error is Failure ? error.message : 'Não foi possível conectar. Confira a internet e tente novamente.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isConnecting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Reconectar ao Supabase'),
        content: TextField(
          controller: _password,
          autofocus: true,
          readOnly: _isConnecting,
          obscureText: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Senha da conta atual',
            errorText: _error,
            errorMaxLines: 4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isConnecting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _isConnecting ? null : _submit,
            child: Text(_isConnecting ? 'Conectando…' : 'Reconectar'),
          ),
        ],
      ),
    );
  }
}
