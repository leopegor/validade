import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/units.dart';
import '../../../core/utils/barcode_validator.dart';
import '../../../core/utils/net_content_parser.dart';
import '../../../domain/entities/product.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sector_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/confirmation_dialog.dart';

class ProductFormScreen extends ConsumerStatefulWidget {
  final Product? initialProduct;
  final String? initialGtin;
  final bool skipInitialGtinLookup;
  final bool continueToExpiration;

  const ProductFormScreen({
    super.key,
    this.initialProduct,
    this.initialGtin,
    this.skipInitialGtinLookup = false,
    this.continueToExpiration = false,
  });

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends ConsumerState<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _gtinController;
  late final TextEditingController _nameController;
  late final TextEditingController _brandController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _unitsController;

  String? _preservedNetContent;
  Timer? _gtinLookupDebounce;
  String? _lastLookupGtin;
  int _lookupVersion = 0;
  String? _autoName;
  String? _autoBrand;
  String? _autoDescription;
  String? _autoCategory;
  ({String units, ProductUnit unit})? _autoQuantity;
  String? _observedGtin;
  ProductUnit _selectedUnit = ProductUnit.un;
  String? _selectedCategory;
  String? _selectedSectorId;
  bool _isLoading = false;
  bool _isFetchingGtin = false;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProduct;
    _gtinController = TextEditingController(
      text: p?.gtin ?? widget.initialGtin ?? '',
    );
    _nameController = TextEditingController(text: p?.name ?? '');
    _brandController = TextEditingController(text: p?.brand ?? '');
    _descriptionController = TextEditingController(text: p?.description ?? '');
    _unitsController = TextEditingController();
    _selectedCategory = p?.category;
    _selectedUnit = p?.unit ?? ProductUnit.un;
    _selectedSectorId = p?.primarySectorId;
    _applyStoredNetContent(p?.netContent);
    _observedGtin = BarcodeValidator.normalize(_gtinController.text);
    if (p?.isCatalogSuggestion == true) {
      _autoName = _nameController.text;
      _autoBrand = _brandController.text;
      _autoDescription = _descriptionController.text;
      _autoCategory = _selectedCategory;
      _autoQuantity = (units: _unitsController.text, unit: _selectedUnit);
    }
    _gtinController.addListener(_onGtinChanged);

    final initialGtin = BarcodeValidator.normalize(_gtinController.text);
    if (!widget.skipInitialGtinLookup &&
        initialGtin.isNotEmpty &&
        p?.name.trim().isEmpty != false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _lookupGtin(initialGtin);
      });
    }
  }

  @override
  void dispose() {
    _gtinLookupDebounce?.cancel();
    _gtinController.removeListener(_onGtinChanged);
    _gtinController.dispose();
    _nameController.dispose();
    _brandController.dispose();
    _descriptionController.dispose();
    _unitsController.dispose();
    super.dispose();
  }

  void _onGtinChanged() {
    final gtin = BarcodeValidator.normalize(_gtinController.text);
    if (_observedGtin == gtin) return;
    _observedGtin = gtin;
    _lookupVersion++;
    _lastLookupGtin = null;
    if (_autoName == _nameController.text) _nameController.clear();
    if (_autoBrand == _brandController.text) _brandController.clear();
    if (_autoDescription == _descriptionController.text) {
      _descriptionController.clear();
    }
    final clearCategory =
        _autoCategory != null && _autoCategory == _selectedCategory;
    final clearQuantity =
        _autoQuantity == (units: _unitsController.text, unit: _selectedUnit);
    if (clearQuantity) _unitsController.clear();
    if (clearCategory || clearQuantity || _isFetchingGtin) {
      setState(() {
        if (clearCategory) _selectedCategory = null;
        if (clearQuantity) {
          _selectedUnit = ProductUnit.un;
          _preservedNetContent = null;
        }
        _isFetchingGtin = false;
      });
    }
    _autoName = null;
    _autoBrand = null;
    _autoDescription = null;
    _autoCategory = null;
    _autoQuantity = null;
    _gtinLookupDebounce?.cancel();
    if (!BarcodeValidator.isValidGtin(gtin) || gtin == _lastLookupGtin) {
      return;
    }

    _gtinLookupDebounce = Timer(const Duration(milliseconds: 700), () {
      _lookupGtin(gtin);
    });
  }

  Future<void> _lookupGtin(String gtin, {bool force = false}) async {
    if (!BarcodeValidator.isValidGtin(gtin)) return;
    if (!force && (gtin == _lastLookupGtin || _isFetchingGtin)) return;

    if (!mounted || _observedGtin != gtin) return;
    final version = ++_lookupVersion;
    setState(() => _isFetchingGtin = true);
    try {
      final product = await ref
          .read(productActionsProvider)
          .findByGtinOrExternal(gtin);
      if (!mounted || version != _lookupVersion) return;

      if (product == null) {
        _lastLookupGtin = null;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('GTIN não encontrado na base de produtos.'),
          ),
        );
        return;
      }

      _lastLookupGtin = gtin;
      var filled = false;

      if (_nameController.text.trim().isEmpty &&
          product.name.trim().isNotEmpty) {
        _nameController.text = product.name.trim();
        _autoName = _nameController.text;
        filled = true;
      }
      if (_brandController.text.trim().isEmpty &&
          product.brand?.trim().isNotEmpty == true) {
        _brandController.text = product.brand!.trim();
        _autoBrand = _brandController.text;
        filled = true;
      }
      if (_selectedCategory == null &&
          product.category?.trim().isNotEmpty == true) {
        _selectedCategory = product.category!.trim();
        _autoCategory = _selectedCategory;
        filled = true;
      }
      if (_unitsController.text.trim().isEmpty &&
          product.netContent?.trim().isNotEmpty == true) {
        _applyStoredNetContent(product.netContent);
        _autoQuantity = (units: _unitsController.text, unit: _selectedUnit);
        filled = true;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              filled
                  ? 'Dados do produto preenchidos pelo GTIN.'
                  : 'Produto encontrado; campos já preenchidos.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted || version != _lookupVersion) return;
      _lastLookupGtin = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Falha ao consultar GTIN. Verifique a conexão e tente novamente.',
            ),
          ),
        );
      }
    } finally {
      if (mounted && version == _lookupVersion) {
        setState(() => _isFetchingGtin = false);
      }
    }
  }

  void _applyStoredNetContent(String? raw) {
    final parsed = NetContentParser.parseStored(raw, _selectedUnit);
    if (parsed?.unit case final unit?) _selectedUnit = unit;
    if (parsed?.units case final units?) {
      _unitsController.text = NetContentParser.formatNumber(units);
      _preservedNetContent = null;
    } else {
      _preservedNetContent = raw?.trim().isNotEmpty == true ? raw : null;
    }
  }

  String? _buildNetContent() {
    final units = NetContentParser.parseNumber(_unitsController.text);
    if (units != null && units > 0) {
      return NetContentParser.build(units: units, unit: _selectedUnit);
    }
    return _preservedNetContent;
  }

  String? _validateAmount(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = NetContentParser.parseNumber(text);
    if (parsed == null || parsed <= 0) {
      return 'Informe uma quantidade válida';
    }
    return null;
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final now = DateTime.now().toUtc();
      final product = Product(
        id: widget.initialProduct?.id ?? '',
        gtin: BarcodeValidator.normalize(_gtinController.text),
        name: _nameController.text.trim(),
        brand: _brandController.text.trim().isNotEmpty
            ? _brandController.text.trim()
            : null,
        category: _selectedCategory,
        description: _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
        unit: _selectedUnit,
        netContent: _buildNetContent(),
        primarySectorId: _selectedSectorId,
        isActive: widget.initialProduct?.isActive ?? true,
        source: widget.initialProduct?.source ?? 'manual',
        createdAt: widget.initialProduct?.createdAt ?? now,
        updatedAt: now,
      );

      final saved = await ref.read(productActionsProvider).saveProduct(product);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Produto "${saved.name}" salvo com sucesso!')),
        );

        if (widget.continueToExpiration) {
          // Continua diretamente para o registro de validade sem reescanear
          context.pushReplacement(
            RouteNames.batchExpirationRegister,
            extra: saved,
          );
        } else {
          context.pop(saved);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao salvar produto: ${e.toString()}'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDelete() async {
    final product = widget.initialProduct;
    if (product == null || product.id.isEmpty) return;

    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Excluir Produto',
      content:
          'Excluir "${product.name}"? Todas as validades deste produto serão removidas.',
      confirmLabel: 'EXCLUIR',
      confirmColor: AppColors.statusExpired,
      icon: Icons.delete_outline,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isLoading = true);
    try {
      await ref.read(productActionsProvider).deleteProduct(product.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Produto excluído com sucesso!')),
        );
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro ao excluir produto: ${e.toString()}'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sectorsAsync = ref.watch(sectorsProvider);
    final isEditing =
        widget.initialProduct != null &&
        widget.initialProduct!.id.isNotEmpty &&
        !widget.initialProduct!.isCatalogSuggestion;
    final canDelete =
        isEditing && ref.watch(authStateProvider).value?.isAdmin == true;

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(
        title: Text(isEditing ? 'Editar Produto' : 'Cadastrar Produto'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.initialProduct?.isCatalogSuggestion == true) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.cloud_download_outlined,
                          color: AppColors.secondary,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Produto identificado pelo código de barras. Confira o nome e a embalagem antes de salvar.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Código de Barras (GTIN)
                TextFormField(
                  controller: _gtinController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Código de Barras (GTIN/EAN) *',
                    prefixIcon: const Icon(Icons.qr_code_rounded),
                    hintText: 'Ex: 7891000100103',
                    suffixIcon: _isFetchingGtin
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : IconButton(
                            tooltip: 'Buscar dados do GTIN',
                            icon: const Icon(Icons.search),
                            onPressed: () => _lookupGtin(
                              BarcodeValidator.normalize(_gtinController.text),
                              force: true,
                            ),
                          ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Código de barras obrigatório';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Nome do Produto
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Nome do Produto *',
                    prefixIcon: Icon(Icons.label_outline),
                    hintText: 'Ex: Leite Integral 1L',
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Informe o nome do produto';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Marca e Categoria
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _brandController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Marca / Fabricante',
                          prefixIcon: Icon(Icons.business_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: sectorsAsync.when(
                        data: (sectors) {
                          final names = sectors
                              .map((sector) => sector.name)
                              .toList();
                          if (_selectedCategory != null &&
                              !names.contains(_selectedCategory)) {
                            names.add(_selectedCategory!);
                          }
                          return DropdownButtonFormField<String>(
                            initialValue: _selectedCategory,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Categoria *',
                              prefixIcon: Icon(Icons.category_outlined),
                            ),
                            hint: const Text('Selecione'),
                            items: names
                                .map(
                                  (name) => DropdownMenuItem(
                                    value: name,
                                    child: Text(
                                      name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                                .toList(),
                            validator: (value) =>
                                value == null ? 'Selecione a categoria' : null,
                            onChanged: (value) {
                              setState(() {
                                _selectedCategory = value;
                                final sector = sectors
                                    .where((item) => item.name == value)
                                    .firstOrNull;
                                if (sector != null) {
                                  _selectedSectorId = sector.id;
                                }
                              });
                            },
                          );
                        },
                        loading: () => const LinearProgressIndicator(),
                        error: (error, stack) => TextButton(
                          onPressed: () => ref.invalidate(sectorsProvider),
                          child: const Text('Recarregar categorias'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (!widget.continueToExpiration) ...[
                  // Unidade e quantidade de unidades
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<ProductUnit>(
                          initialValue: _selectedUnit,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Unidade *',
                            prefixIcon: Icon(Icons.straighten_rounded),
                          ),
                          items: ProductUnit.values.map((unit) {
                            return DropdownMenuItem(
                              value: unit,
                              child: Text(
                                '${unit.code} — ${unit.label}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _selectedUnit = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _unitsController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Qtd. Unidades',
                            hintText: 'Ex: 12',
                          ),
                          validator: _validateAmount,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],

                // Descrição adicional
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observações / Descrição',
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 28),

                ElevatedButton(
                  onPressed: _isLoading ? null : _handleSave,
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: AppColors.onAccent,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          widget.continueToExpiration
                              ? 'Salvar e Registrar Validade ➔'
                              : 'Salvar Produto',
                        ),
                ),
                if (canDelete) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _isLoading ? null : _handleDelete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Excluir Produto'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.statusExpired,
                      side: const BorderSide(color: AppColors.statusExpired),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
