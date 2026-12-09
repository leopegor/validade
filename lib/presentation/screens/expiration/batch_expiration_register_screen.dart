import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../core/utils/batch_photo_compression.dart';
import '../../widgets/manual_camera_capture_view.dart';
import '../../../domain/entities/expiration_record.dart';
import '../../../domain/entities/product.dart';
import '../../../domain/services/duplicate_detection_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/expiration_provider.dart';
import '../../providers/sector_provider.dart';
import '../../routing/route_names.dart';

class BatchItemEntry {
  final String id;
  final expirationController = TextEditingController();
  Uint8List? photo;
  final TextEditingController quantityController;
  final TextEditingController batchController;
  final TextEditingController notesController;
  bool isApproximate;
  String? sectorId;

  BatchItemEntry({
    required this.id,
    required this.quantityController,
    required this.batchController,
    required this.notesController,
    this.isApproximate = false,
    this.sectorId,
  });

  DateTime? get expirationDate {
    final text = expirationController.text;
    if (text.length != 10) return null;
    final date = DateFormatter.parse(text);
    return date != null && date.year > 0 ? date : null;
  }

  void dispose() {
    expirationController.dispose();
    quantityController.dispose();
    batchController.dispose();
    notesController.dispose();
  }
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
  BatchItemEntry? _photoInProgress;

  bool get _isBusy => _isSaving || _photoInProgress != null;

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
      item.dispose();
    });
  }

  @override
  void dispose() {
    for (final item in _batchEntries) {
      item.dispose();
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

    if (mounted && picked != null && _batchEntries.contains(entry)) {
      final text = DateFormatter.format(picked);
      entry.expirationController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  Future<void> _captureBatchPhoto(BatchItemEntry entry) async {
    if (_isBusy) return;
    setState(() => _photoInProgress = entry);

    try {
      final photo = await Navigator.of(context).push<Uint8List>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (cameraContext) => Scaffold(
            backgroundColor: AppColors.textPrimary,
            appBar: AppBar(title: const Text('Foto do produto')),
            body: SafeArea(
              child: ManualCameraCaptureView(
                instruction: 'Enquadre o produto do lote.',
                buttonLabel: 'Tirar foto',
                onCaptured: (photo) {
                  if (cameraContext.mounted) {
                    Navigator.of(cameraContext).pop(photo);
                  }
                },
              ),
            ),
          ),
        ),
      );
      if (photo == null || !mounted) return;

      final compressed = await compute(compressBatchPhoto, photo);
      if (mounted) setState(() => entry.photo = compressed);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível preparar a foto. Tente novamente.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _photoInProgress = null);
    }
  }

  Future<void> _handleSaveAll() async {
    if (_isBusy) return;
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
            content: Text(
              'Informe uma data de validade válida (dd/mm/aaaa) no item #${i + 1}.',
            ),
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
        final photo = entry.photo;
        final photoWebpBase64 = photo == null ? null : base64Encode(photo);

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
            attachingPhoto: photo != null,
          );

          if (shouldMerge == null) return;

          if (shouldMerge) {
            final merged = DuplicateDetectionService.mergeQuantity(
              existing: duplicate,
              additionalQuantity: qty,
              isApproximate: duplicate.isApproximateQty || entry.isApproximate,
            ).copyWith(photoWebpBase64: photoWebpBase64);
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
          photoWebpBase64: photoWebpBase64,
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
    required bool attachingPhoto,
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
          scrollable: true,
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
              if (attachingPhoto) ...[
                Text(
                  duplicate.photoWebpBase64 == null
                      ? 'Ao somar a quantidade, a foto será anexada ao lote existente.'
                      : 'Ao somar a quantidade, a nova foto substituirá a foto do lote existente.',
                ),
                const SizedBox(height: 12),
              ],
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
                      onPressed: _isBusy ? null : _addNewBatchItem,
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Outro Lote'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isBusy ? null : _handleSaveAll,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                color: AppColors.onAccent,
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
            _BatchProductSummary(product: widget.product),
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
                  key: ValueKey(entry.id),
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
                                  color: AppColors.statusExpired,
                                  size: 20,
                                ),
                                onPressed: _isBusy
                                    ? null
                                    : () => _removeBatchItem(index),
                                tooltip: 'Remover este lote',
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        TextField(
                          controller: entry.expirationController,
                          enabled: !_isSaving,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [
                            _ExpirationDateInputFormatter(),
                          ],
                          decoration: InputDecoration(
                            labelText: 'Data de Validade *',
                            hintText: 'dd/mm/aaaa',
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.calendar_today_rounded),
                              tooltip: 'Selecionar data no calendário',
                              onPressed: _isBusy
                                  ? null
                                  : () => _selectExpirationDate(entry),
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
                          error: (_, _) => TextButton.icon(
                            onPressed: () => ref.invalidate(sectorsProvider),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Recarregar setores'),
                          ),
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
                        const SizedBox(height: 8),
                        if (entry.photo case final photo?)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(
                                photo,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                              ),
                            ),
                            title: const Text('Foto anexada'),
                            trailing: IconButton(
                              icon: const Icon(Icons.close_rounded),
                              tooltip: 'Remover foto do lote',
                              onPressed: _isBusy
                                  ? null
                                  : () => setState(() => entry.photo = null),
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: _isBusy
                              ? null
                              : () => _captureBatchPhoto(entry),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(
                            entry.photo == null
                                ? 'Tirar foto do produto'
                                : 'Substituir foto',
                          ),
                        ),
                        if (_photoInProgress == entry)
                          const LinearProgressIndicator(
                            semanticsLabel: 'Preparando foto',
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

class _BatchProductSummary extends StatelessWidget {
  const _BatchProductSummary({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final brand = product.brand?.trim() ?? '';
    final netContent = product.netContent?.trim() ?? '';

    return Card(
      margin: EdgeInsets.zero,
      color: AppColors.primaryDark,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  color: AppColors.primaryContainer,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Produto deste cadastro',
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: AppColors.primaryContainer),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              product.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.onAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (brand.isNotEmpty || netContent.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (brand.isNotEmpty) brand,
                  if (netContent.isNotEmpty) netContent,
                ].join(' • '),
                style: const TextStyle(color: AppColors.primaryContainer),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(
                  'GTIN ${product.gtin}',
                  style: const TextStyle(color: AppColors.onAccent),
                ),
                Text(
                  'Unidade ${product.unit.code}',
                  style: const TextStyle(color: AppColors.onAccent),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpirationDateInputFormatter extends TextInputFormatter {
  const _ExpirationDateInputFormatter();

  static final _nonDigits = RegExp(r'[^0-9]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;

    final digits = newValue.text.replaceAll(_nonDigits, '');
    if (digits.length > 8) return oldValue;

    final formatted = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) formatted.write('/');
      formatted.write(digits[i]);
    }
    final text = formatted.toString();

    int mapOffset(int offset) {
      if (offset < 0) return text.length;
      final digitCount = newValue.text
          .substring(0, offset)
          .replaceAll(_nonDigits, '')
          .length;
      return digitCount + (digitCount > 2 ? 1 : 0) + (digitCount > 4 ? 1 : 0);
    }

    return TextEditingValue(
      text: text,
      selection: newValue.selection.copyWith(
        baseOffset: mapOffset(newValue.selection.baseOffset),
        extentOffset: mapOffset(newValue.selection.extentOffset),
      ),
    );
  }
}
