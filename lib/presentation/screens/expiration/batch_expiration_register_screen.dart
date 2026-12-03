import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../domain/entities/expiration_record.dart';
import '../../../domain/entities/product.dart';
import '../../../domain/services/duplicate_detection_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expiration_provider.dart';
import '../../providers/sector_provider.dart';
import '../../routing/route_names.dart';

class BatchItemEntry {
  final String id;
  DateTime? expirationDate;
  final TextEditingController quantityController;
  final TextEditingController batchController;
  final TextEditingController notesController;
  bool isApproximate;
  String? sectorId;

  BatchItemEntry({
    required this.id,
    this.expirationDate,
    required this.quantityController,
    required this.batchController,
    required this.notesController,
    this.isApproximate = false,
    this.sectorId,
  });
}

class BatchExpirationRegisterScreen extends ConsumerStatefulWidget {
  final Product product;

  const BatchExpirationRegisterScreen({super.key, required this.product});

  @override
  ConsumerState<BatchExpirationRegisterScreen> createState() =>
      _BatchExpirationRegisterScreenState();
}

class _BatchExpirationRegisterScreenState
    extends ConsumerState<BatchExpirationRegisterScreen> {
  final List<BatchItemEntry> _batchEntries = [];
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _addNewBatchItem();
  }

  void _addNewBatchItem() {
    setState(() {
      _batchEntries.add(
        BatchItemEntry(
          id: const Uuid().v4(),
          quantityController: TextEditingController(),
          batchController: TextEditingController(),
          notesController: TextEditingController(),
          isApproximate: false,
          sectorId: widget.product.primarySectorId,
        ),
      );
    });
  }

  void _removeBatchItem(int index) {
    if (_batchEntries.length <= 1) return;
    setState(() {
      final item = _batchEntries.removeAt(index);
      item.quantityController.dispose();
      item.batchController.dispose();
      item.notesController.dispose();
    });
  }

  @override
  void dispose() {
    for (final item in _batchEntries) {
      item.quantityController.dispose();
      item.batchController.dispose();
      item.notesController.dispose();
    }
    super.dispose();
  }

  Future<void> _selectExpirationDate(BatchItemEntry entry) async {
    final now = DateTime.now();
    final initial = entry.expirationDate ?? now.add(const Duration(days: 30));
    final first = now.subtract(const Duration(days: 365));
    final last = now.add(const Duration(days: 365 * 10));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(first) ? initial : first,
      lastDate: initial.isAfter(last) ? initial : last,
      locale: const Locale('pt', 'BR'),
      helpText: 'SELECIONE A DATA DE VALIDADE',
      confirmText: 'CONFIRMAR',
      cancelText: 'CANCELAR',
    );

    if (mounted && picked != null) {
      setState(() => entry.expirationDate = picked);
    }
  }

  Future<void> _handleSaveAll() async {
    if (_isSaving) return;
    final user = ref.read(authStateProvider).value;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Operador não autenticado.')),
      );
      return;
    }

    // Validações
    for (int i = 0; i < _batchEntries.length; i++) {
      final entry = _batchEntries[i];
      if (entry.expirationDate == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Informe a data de validade do item #${i + 1}.'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
        return;
      }
      final qty = double.tryParse(
        entry.quantityController.text.replaceAll(',', '.'),
      );
      if (qty == null || !qty.isFinite || qty <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Informe uma quantidade válida para o item #${i + 1}.',
            ),
            backgroundColor: AppColors.statusExpired,
          ),
        );
        return;
      }
      if (entry.sectorId == null || entry.sectorId!.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Selecione o setor para o item #${i + 1}.'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final now = DateTime.now().toUtc();
      final recordsToSave = <ExpirationRecord>[];

      final existingRecords = await ref.read(
        productExpirationRecordsProvider(widget.product.id).future,
      );
      final workingRecords = existingRecords
          .where((r) => r.status == 'active' && r.quantity > 0)
          .toList();
      final keptSeparateIds = <String>{};

      for (int i = 0; i < _batchEntries.length; i++) {
        final entry = _batchEntries[i];
        final qty = double.parse(
          entry.quantityController.text.replaceAll(',', '.'),
        );
        final batch = entry.batchController.text.trim();
        final expDate = entry.expirationDate!;
        final sectorId = entry.sectorId!;
        final batchValue = batch.isEmpty ? null : batch;

        final duplicate = DuplicateDetectionService.findDuplicate(
          productId: widget.product.id,
          sectorId: sectorId,
          expirationDate: expDate,
          batchNumber: batchValue,
          existingRecords: workingRecords
              .where((r) => !keptSeparateIds.contains(r.id))
              .toList(),
        );

        if (duplicate != null) {
          final shouldMerge = await _askDuplicateAction(
            itemIndex: i + 1,
            duplicate: duplicate,
            newQuantity: qty,
          );

          if (shouldMerge == null) return;

          if (shouldMerge) {
            final merged = DuplicateDetectionService.mergeQuantity(
              existing: duplicate,
              additionalQuantity: qty,
              isApproximate: duplicate.isApproximateQty || entry.isApproximate,
            );
            final index = workingRecords.indexWhere(
              (r) => r.id == duplicate.id,
            );
            if (index >= 0) {
              workingRecords[index] = merged;
            } else {
              workingRecords.add(merged);
            }
            recordsToSave.removeWhere((r) => r.id == merged.id);
            recordsToSave.add(merged);
            continue;
          }

          keptSeparateIds.add(duplicate.id);
        }

        final record = ExpirationRecord(
          id: const Uuid().v4(),
          productId: widget.product.id,
          sectorId: sectorId,
          userId: user.id,
          batchNumber: batchValue,
          quantity: qty,
          isApproximateQty: entry.isApproximate,
          expirationDate: expDate,
          status: 'active',
          notes: entry.notesController.text.trim().isNotEmpty
              ? entry.notesController.text.trim()
              : null,
          createdAt: now,
          updatedAt: now,
        );
        workingRecords.add(record);
        recordsToSave.add(record);
      }

      if (recordsToSave.isNotEmpty) {
        await ref.read(expirationActionsProvider).saveMultiple(recordsToSave);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Validades registradas com sucesso!'),
            backgroundColor: AppColors.statusNormal,
          ),
        );
        context.go(RouteNames.dashboard);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao salvar validades: ${e.toString()}'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<bool?> _askDuplicateAction({
    required int itemIndex,
    required ExpirationRecord duplicate,
    required double newQuantity,
  }) async {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.statusWarning,
              ),
              const SizedBox(width: 8),
              Text('Registro Duplicado (Item #$itemIndex)'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Já existe um registro com os mesmos dados para este produto:',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '• Validade: ${DateFormatter.format(duplicate.expirationDate)}',
                    ),
                    Text('• Lote: ${duplicate.batchNumber ?? '(Sem lote)'}'),
                    Text('• Quantidade atual: ${duplicate.quantity}'),
                    Text('• Nova quantidade a adicionar: $newQuantity'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Como deseja proceder?',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Cancelar Tudo'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Criar Separado'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Somar Quantidades'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sectorsAsync = ref.watch(sectorsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Registrar Validade')),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _addNewBatchItem,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Outro Lote'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _handleSaveAll,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.check_rounded),
                      label: Text(
                        'Salvar (${_batchEntries.length} lote${_batchEntries.length > 1 ? 's' : ''})',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const AppBottomNavigationBar(),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Resumo do Produto Selecionado
            Card(
              color: AppColors.primaryContainer.withValues(alpha: 0.5),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.inventory_2_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.product.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '${widget.product.brand ?? 'Sem marca'} • GTIN: ${widget.product.gtin} • Unidade: ${widget.product.unit.code}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            const Text(
              'Lotes e Datas de Vencimento',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Cadastre quantos lotes forem necessários para este produto sem precisar reescanear.',
              style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),

            // Lista de formulários de lotes
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _batchEntries.length,
              separatorBuilder: (context, index) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final entry = _batchEntries[index];

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceVariant,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'LOTE #${index + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            if (_batchEntries.length > 1)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                  size: 20,
                                ),
                                onPressed: () => _removeBatchItem(index),
                                tooltip: 'Remover este lote',
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Seleção de Data de Validade
                        InkWell(
                          onTap: () => _selectExpirationDate(entry),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: entry.expirationDate == null
                                    ? AppColors.outline
                                    : AppColors.primary,
                                width: entry.expirationDate == null ? 1 : 1.5,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              color: entry.expirationDate == null
                                  ? Colors.white
                                  : AppColors.primaryContainer.withValues(
                                      alpha: 0.2,
                                    ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_rounded,
                                  color: entry.expirationDate == null
                                      ? AppColors.textMuted
                                      : AppColors.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Data de Validade *',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      Text(
                                        entry.expirationDate != null
                                            ? DateFormatter.format(
                                                entry.expirationDate,
                                              )
                                            : 'Toque para selecionar a data',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: entry.expirationDate != null
                                              ? AppColors.textPrimary
                                              : AppColors.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.arrow_drop_down_rounded),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Quantidade e Checkbox Aproximada
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: entry.quantityController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText:
                                      'Quantidade * (${widget.product.unit.code})',
                                  prefixIcon: const Icon(Icons.numbers_rounded),
                                  hintText: 'Ex: 12',
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: entry.batchController,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  labelText: 'Lote (Opcional)',
                                  hintText: 'Ex: L001',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Checkbox de Quantidade Aproximada
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Quantidade aproximada',
                            style: TextStyle(fontSize: 13),
                          ),
                          value: entry.isApproximate,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (val) {
                            setState(() => entry.isApproximate = val ?? false);
                          },
                        ),

                        // Setor Físico do Lote
                        sectorsAsync.when(
                          data: (sectors) {
                            return DropdownButtonFormField<String>(
                              initialValue: entry.sectorId,
                              decoration: const InputDecoration(
                                labelText: 'Setor Físico deste Lote *',
                                prefixIcon: Icon(Icons.pin_drop_outlined),
                              ),
                              items: sectors.map((s) {
                                return DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.name),
                                );
                              }).toList(),
                              onChanged: (val) =>
                                  setState(() => entry.sectorId = val),
                            );
                          },
                          loading: () => const LinearProgressIndicator(),
                          error: (error, stack) => const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 12),

                        // Observações adicionais do lote
                        TextField(
                          controller: entry.notesController,
                          decoration: const InputDecoration(
                            labelText: 'Observações (Opcional)',
                            prefixIcon: Icon(Icons.edit_note_rounded),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}
