import 'dart:convert';

import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../domain/entities/expiration_record.dart';
import '../../../domain/entities/expiration_urgency.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expiration_provider.dart';
import '../../providers/product_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/confirmation_dialog.dart';
import '../../widgets/urgency_badge.dart';

class ProductDetailScreen extends ConsumerWidget {
  final String productId;

  const ProductDetailScreen({super.key, required this.productId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final productAsync = ref.watch(productDetailProvider(productId));
    final recordsAsync = ref.watch(productExpirationRecordsProvider(productId));
    final currentUser = ref.watch(authStateProvider).value;

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(
        title: const Text('Detalhes do Produto'),
        actions: [
          if (currentUser?.isAdmin == true && productAsync.value != null) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Editar Produto',
              onPressed: () {
                final product = productAsync.value;
                if (product != null) {
                  context.push(RouteNames.productForm, extra: product);
                }
              },
            ),
            IconButton(
              icon: Icon(
                productAsync.value?.isActive == true
                    ? Icons.archive_outlined
                    : Icons.unarchive_outlined,
              ),
              tooltip: productAsync.value?.isActive == true
                  ? 'Desativar Produto'
                  : 'Reativar Produto',
              onPressed: () async {
                final product = productAsync.value;
                if (product == null) return;
                final confirmed = await ConfirmationDialog.show(
                  context,
                  title: product.isActive
                      ? 'Desativar Produto'
                      : 'Reativar Produto',
                  content: 'Confirma a alteração de status de ${product.name}?',
                );
                if (!context.mounted) return;
                if (confirmed) {
                  await _runAction(
                    context,
                    () => ref
                        .read(productActionsProvider)
                        .toggleStatus(product.id, !product.isActive),
                  );
                }
              },
            ),
          ],
        ],
      ),
      floatingActionButton: productAsync.value == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () {
                final product = productAsync.value;
                if (product != null) {
                  context.push(
                    RouteNames.batchExpirationRegister,
                    extra: product,
                  );
                }
              },
              icon: const Icon(Icons.add_alarm_rounded),
              label: const Text('Registrar Validade'),
            ),
      body: productAsync.when(
        data: (product) {
          if (product == null) {
            return const Center(child: Text('Produto não encontrado.'));
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Card de Informações do Produto
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.shopping_bag_rounded,
                                color: AppColors.primary,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    product.name,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (product.brand != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      product.brand!,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildInfoChip(
                              Icons.qr_code_rounded,
                              'GTIN: ${product.gtin}',
                            ),
                            _buildInfoChip(
                              Icons.straighten_rounded,
                              'Unidade: ${product.unit.code}',
                            ),
                          ],
                        ),
                        if (product.netContent != null ||
                            product.category != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (product.category != null)
                                _buildInfoChip(
                                  Icons.category_outlined,
                                  product.category!,
                                ),
                              if (product.netContent != null)
                                _buildInfoChip(
                                  Icons.scale_outlined,
                                  product.netContent!,
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Seção de Lotes e Validades Registradas
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Lotes e Validades Cadastradas',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                recordsAsync.when(
                  data: (records) {
                    if (records.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.outlineVariant),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(
                                Icons.event_busy_rounded,
                                size: 40,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Nenhuma validade registrada para este produto.',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                onPressed: () {
                                  context.push(
                                    RouteNames.batchExpirationRegister,
                                    extra: product,
                                  );
                                },
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Adicionar Validade'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: records.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final record = records[index];
                        final canManage =
                            currentUser?.isAdmin == true ||
                            record.userId == currentUser?.id;
                        final isExpired =
                            record.urgency == ExpirationUrgency.expired ||
                            DateFormatter.daysUntil(record.expirationDate) < 0;

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    if (record.urgency != null)
                                      UrgencyBadge(
                                        urgency: record.urgency!,
                                        daysRemaining: record.daysRemaining,
                                      ),
                                    Text(
                                      'Vencimento: ${DateFormatter.format(record.expirationDate)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.pin_drop_outlined,
                                      size: 16,
                                      color: AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Setor: ${record.sector?.name ?? 'Não definido'}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      'Qtd: ${record.quantity.toStringAsFixed(record.quantity.truncateToDouble() == record.quantity ? 0 : 2)} ${product.unit.code}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (record.isApproximateQty)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 4),
                                        child: Text(
                                          '(aprox.)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (record.hasBatch) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Lote: ${record.batchNumber}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                                if (record.notes case final notes?
                                    when notes.trim().isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text('Observações: $notes'),
                                ],
                                if (record.photoWebpBase64 case final photo?)
                                  TextButton.icon(
                                    onPressed: () =>
                                        _showBatchPhoto(context, photo),
                                    icon: const Icon(Icons.image_outlined),
                                    label: const Text('Ver foto do lote'),
                                  ),
                                const Divider(height: 16),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    if (canManage)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                        ),
                                        tooltip: 'Editar registro',
                                        onPressed: () =>
                                            _editRecord(context, ref, record),
                                      ),
                                    if (canManage &&
                                        isExpired &&
                                        record.quantity > 0)
                                      TextButton.icon(
                                        onPressed: () async {
                                          final confirmed =
                                              await ConfirmationDialog.show(
                                                context,
                                                title: 'Zerar Quantidade',
                                                content: 'Deseja confirmar que não há mais unidades deste lote vencido?',
                                                confirmLabel: 'Zerar Estoque',
                                              );
                                          if (!context.mounted) return;
                                          if (confirmed) {
                                            await _runAction(
                                              context,
                                              () => ref
                                                  .read(
                                                    expirationActionsProvider,
                                                  )
                                                  .updateQuantity(record.id, 0),
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                          size: 16,
                                        ),
                                        label: const Text('Zerar Lote'),
                                      ),
                                    if (canManage) ...[
                                      const SizedBox(width: 8),
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: AppColors.statusExpired,
                                          size: 20,
                                        ),
                                        tooltip: 'Excluir registro',
                                        onPressed: () async {
                                          final confirmed =
                                              await ConfirmationDialog.show(
                                                context,
                                                title: 'Excluir Registro',
                                                content: 'Tem certeza que deseja excluir este registro de validade?',
                                                confirmLabel: 'Excluir',
                                                confirmColor:
                                                    AppColors.statusExpired,
                                              );
                                          if (!context.mounted) return;
                                          if (confirmed) {
                                            await _runAction(
                                              context,
                                              () => ref
                                                  .read(
                                                    expirationActionsProvider,
                                                  )
                                                  .deleteRecord(record.id),
                                            );
                                          }
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => EmptyStateWidget.retry(
                    title: 'Falha ao carregar validades',
                    message:
                        'Não foi possível consultar os lotes deste produto.',
                    onAction: () => ref.invalidate(
                      productExpirationRecordsProvider(productId),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => EmptyStateWidget.retry(
          title: 'Falha ao carregar',
          message: 'Não foi possível carregar produto.',
          onAction: () => ref.invalidate(productDetailProvider(productId)),
        ),
      ),
    );
  }

  Future<void> _showBatchPhoto(BuildContext context, String encoded) async {
    try {
      final bytes = base64Decode(encoded);
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Foto do lote'),
          content: SizedBox(
            width: 420,
            child: InteractiveViewer(
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) =>
                    const Text('Não foi possível abrir a foto salva.'),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fechar'),
            ),
          ],
        ),
      );
    } on FormatException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir a foto salva.')),
      );
    }
  }

  Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro: $e'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    }
  }

  Future<void> _editRecord(
    BuildContext context,
    WidgetRef ref,
    ExpirationRecord record,
  ) async {
    final batchController = TextEditingController(
      text: record.batchNumber ?? '',
    );
    final quantityController = TextEditingController(
      text: record.quantity.toString(),
    );
    final notesController = TextEditingController(text: record.notes ?? '');
    var expirationDate = record.expirationDate;
    var approximate = record.isApproximateQty;
    String? quantityError;

    final updated = await showDialog<ExpirationRecord>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: const Text('Editar Registro de Validade'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: batchController,
                    decoration: const InputDecoration(
                      labelText: 'Lote (opcional)',
                    ),
                  ),
                  TextField(
                    controller: quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Quantidade',
                      errorText: quantityError,
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Quantidade aproximada'),
                    value: approximate,
                    onChanged: (value) =>
                        setState(() => approximate = value ?? false),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today_outlined),
                    title: Text(
                      'Validade: ${DateFormatter.format(expirationDate)}',
                    ),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: expirationDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(
                          const Duration(days: 3650),
                        ),
                      );
                      if (picked != null && context.mounted) {
                        setState(() => expirationDate = picked);
                      }
                    },
                  ),
                  TextField(
                    controller: notesController,
                    decoration: const InputDecoration(labelText: 'Observações'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: () {
                  final qty = double.tryParse(
                    quantityController.text.replaceAll(',', '.'),
                  );
                  if (qty == null || !qty.isFinite || qty < 0) {
                    setState(
                      () => quantityError =
                          'Informe uma quantidade maior ou igual a zero.',
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(
                    record.copyWith(
                      batchNumber: batchController.text.trim(),
                      quantity: qty,
                      isApproximateQty: approximate,
                      expirationDate: expirationDate,
                      notes: notesController.text.trim(),
                      updatedAt: DateTime.now().toUtc(),
                    ),
                  );
                },
                child: const Text('Salvar'),
              ),
            ],
          ),
        );
      },
    );

    batchController.dispose();
    quantityController.dispose();
    notesController.dispose();
    if (updated == null || !context.mounted) return;
    await _runAction(context, () async {
      await ref.read(expirationActionsProvider).updateRecord(updated);
    });
  }

  Widget _buildInfoChip(IconData icon, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
