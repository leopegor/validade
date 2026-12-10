import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../core/utils/barcode_validator.dart';
import '../../domain/entities/product.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/services/access_guard.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/outbox_writer.dart';
import '../datasources/local/product_local_datasource.dart';
import '../datasources/remote/open_food_facts_api.dart';
import '../datasources/remote/brazilian_retail_catalog.dart';
import '../datasources/remote/oscbr_gtin_api.dart';
import '../models/product_model.dart';

class ProductRepositoryImpl implements ProductRepository {
  final ProductLocalDataSource _localDataSource;
  final BrazilianRetailCatalog _retailCatalog;
  final OscbrGtinApi _oscbrGtinApi;
  final OpenFoodFactsApi _openFoodFactsApi;
  final OutboxWriter _outboxWriter;
  final Future<User?> Function() _currentUser;

  ProductRepositoryImpl({
    ProductLocalDataSource? localDataSource,
    OscbrGtinApi? oscbrGtinApi,
    BrazilianRetailCatalog? retailCatalog,
    OpenFoodFactsApi? openFoodFactsApi,
    OutboxWriter? outboxWriter,
    Future<User?> Function()? currentUser,
  }) : _localDataSource = localDataSource ?? ProductLocalDataSource(),
       _retailCatalog = retailCatalog ?? BrazilianRetailCatalog(),
       _oscbrGtinApi = oscbrGtinApi ?? OscbrGtinApi(),
       _openFoodFactsApi = openFoodFactsApi ?? OpenFoodFactsApi(),
       _outboxWriter = outboxWriter ?? OutboxWriter(),
       _currentUser =
           currentUser ?? (() async => AuthLocalDataSource().getCurrentUser());

  @override
  Future<List<Product>> getProducts({
    String? query,
    String? sectorId,
    bool includeInactive = false,
  }) {
    return _localDataSource.getProducts(
      query: query,
      sectorId: sectorId,
      includeInactive: includeInactive,
    );
  }

  @override
  Future<Product?> getProductById(String id) =>
      _localDataSource.getProductById(id);

  @override
  Future<Product?> getProductByGtin(String gtin) =>
      _localDataSource.getProductByGtin(BarcodeValidator.normalize(gtin));

  @override
  Future<Product?> searchExternalProduct(String gtin) async {
    final clean = BarcodeValidator.normalize(gtin);
    if (clean.isEmpty) return null;

    final local = await _localDataSource.getProductByGtin(clean);
    if (local != null) return local;

    if (!BarcodeValidator.isValidGtin(clean) ||
        BarcodeValidator.isRestrictedCirculation(clean)) {
      return null;
    }
    // Start fallback requests together so a provider timeout does not add to
    // every subsequent request. Prefer exact Brazilian catalog descriptions.
    const lookupBudget = Duration(seconds: 5);
    final national = _oscbrGtinApi
        .fetchProductByGtin(clean)
        .timeout(const Duration(seconds: 3), onTimeout: () => null);
    final retail = _retailCatalog
        .fetchProductByGtin(clean)
        .timeout(lookupBudget, onTimeout: () => null);
    final openFoodFacts = _openFoodFactsApi
        .fetchProductByGtin(clean)
        .timeout(lookupBudget, onTimeout: () => null);
    final externalProduct =
        await national ?? await retail ?? await openFoodFacts;
    if (externalProduct == null) return null;
    return externalProduct.copyWith(id: const Uuid().v4());
  }

  @override
  Future<Product> saveProduct(Product product) async {
    AccessGuard(await _currentUser()).requireAuthenticated();
    if (product.name.trim().isEmpty) {
      throw const ValidationFailure('O nome do produto é obrigatório.');
    }
    final cleanGtin = BarcodeValidator.normalize(product.gtin);
    if (cleanGtin.isEmpty) {
      throw const ValidationFailure('O código de barras (GTIN) é obrigatório.');
    }
    if (!_isValidBarcode(cleanGtin)) {
      throw const ValidationFailure(
        'Código de barras inválido. Confira os dígitos informados.',
      );
    }

    final existingWithGtin = await _localDataSource.getProductByGtin(cleanGtin);
    if (existingWithGtin != null && existingWithGtin.id != product.id) {
      throw const ValidationFailure(
        'Já existe um produto cadastrado com este código de barras.',
      );
    }

    final id = product.id.isEmpty ? const Uuid().v4() : product.id;
    final now = DateTime.now().toUtc();
    final existing =
        existingWithGtin ??
        (product.id.isEmpty ? null : await _localDataSource.getProductById(id));
    final isNew = existing == null;
    final createdAt = existing?.createdAt ?? now;
    final model = ProductModel(
      id: id,
      gtin: cleanGtin,
      name: product.name.trim(),
      brand: product.brand?.trim(),
      category: product.category?.trim(),
      description: product.description?.trim(),
      unit: product.unit,
      netContent: product.netContent?.trim(),
      primarySectorId: product.primarySectorId,
      isActive: product.isActive,
      source: product.isCatalogSuggestion ? 'local_reviewed' : product.source,
      createdAt: createdAt,
      updatedAt: now,
    );

    return _outboxWriter.write(
      entityName: 'products',
      entityId: model.id,
      operation: isNew ? 'INSERT' : 'UPDATE',
      payload: model.toMap(),
      action: (tx) => _localDataSource.saveProduct(model, executor: tx),
    );
  }

  @override
  Future<void> setProductActiveStatus(String productId, bool isActive) async {
    AccessGuard(await _currentUser()).requireAuthenticated();
    final now = DateTime.now().toUtc();
    await _outboxWriter.write(
      entityName: 'products',
      entityId: productId,
      operation: 'UPDATE',
      payload: {
        'id': productId,
        'is_active': isActive ? 1 : 0,
        'updated_at': now.toIso8601String(),
      },
      action: (tx) => _localDataSource.setProductActiveStatus(
        productId,
        isActive,
        executor: tx,
      ),
    );
  }

  @override
  Future<void> deleteProduct(String productId) async {
    AccessGuard(await _currentUser()).requireAdmin();
    await _outboxWriter.write(
      entityName: 'products',
      entityId: productId,
      operation: 'DELETE',
      payload: {'id': productId},
      action: (tx) => _localDataSource.deleteProduct(productId, executor: tx),
    );
  }

  bool _isValidBarcode(String code) {
    if (code.contains(RegExp(r'[^0-9]'))) {
      return code.length >= 6 && code.length <= 32;
    }
    return BarcodeValidator.isValidGtin(code);
  }
}
