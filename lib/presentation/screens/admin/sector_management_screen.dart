import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/sector.dart';
import '../../providers/sector_provider.dart';
import '../../widgets/confirmation_dialog.dart';

class SectorManagementScreen extends ConsumerWidget {
  const SectorManagementScreen({super.key});

  void _showSectorDialog(
    BuildContext context,
    WidgetRef ref, [
    Sector? sector,
  ]) {
    final nameCtrl = TextEditingController(text: sector?.name ?? '');
    final descCtrl = TextEditingController(text: sector?.description ?? '');
    final orderCtrl = TextEditingController(
      text: sector?.displayOrder.toString() ?? '0',
    );
    final isEditing = sector != null;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(isEditing ? 'Editar Setor' : 'Novo Setor'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nome do Setor *',
                  hintText: 'Ex: Fiambreria',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Descrição ou Localização',
                  hintText: 'Ex: Corredor 4',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: orderCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Ordem de Exibição (Número)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                Navigator.pop(ctx);

                final now = DateTime.now().toUtc();
                final item = Sector(
                  id: sector?.id ?? '',
                  name: nameCtrl.text.trim(),
                  description: descCtrl.text.trim().isNotEmpty
                      ? descCtrl.text.trim()
                      : null,
                  displayOrder: int.tryParse(orderCtrl.text) ?? 0,
                  isActive: sector?.isActive ?? true,
                  createdAt: sector?.createdAt ?? now,
                  updatedAt: now,
                );

                await ref.read(sectorActionsProvider).saveSector(item);
              },
              child: const Text('Salvar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sectorsAsync = ref.watch(allSectorsAdminProvider);

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(title: const Text('Gerenciar Setores')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showSectorDialog(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo Setor'),
      ),
      body: sectorsAsync.when(
        data: (sectors) {
          if (sectors.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.storefront_outlined,
              title: 'Nenhum setor cadastrado',
              message:
                  'Use Novo setor para organizar produtos por área da loja.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            itemCount: sectors.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final sector = sectors[index];

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: sector.isActive
                        ? AppColors.primaryContainer
                        : AppColors.surfaceVariant,
                    child: Icon(
                      Icons.storefront_rounded,
                      color: sector.isActive
                          ? AppColors.primary
                          : AppColors.textMuted,
                    ),
                  ),
                  title: Text(
                    sector.name,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      decoration: sector.isActive
                          ? null
                          : TextDecoration.lineThrough,
                    ),
                  ),
                  subtitle: Text(
                    '${sector.description ?? 'Sem descrição'} • Ordem: ${sector.displayOrder}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Editar',
                        onPressed: () =>
                            _showSectorDialog(context, ref, sector),
                      ),
                      IconButton(
                        icon: Icon(
                          sector.isActive ? Icons.toggle_on : Icons.toggle_off,
                          color: sector.isActive
                              ? AppColors.primary
                              : AppColors.textMuted,
                          size: 32,
                        ),
                        tooltip: sector.isActive
                            ? 'Desativar setor'
                            : 'Ativar setor',
                        onPressed: () async {
                          final confirmed = await ConfirmationDialog.show(
                            context,
                            title: sector.isActive
                                ? 'Desativar Setor'
                                : 'Ativar Setor',
                            content: 'Setores desativados não aparecerão para novos registros, mas seus registros históricos serão mantidos.',
                          );
                          if (confirmed) {
                            await ref
                                .read(sectorActionsProvider)
                                .toggleStatus(sector.id, !sector.isActive);
                          }
                        },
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
          message: 'Não foi possível carregar setores.',
          onAction: () => ref.invalidate(allSectorsAdminProvider),
        ),
      ),
    );
  }
}
