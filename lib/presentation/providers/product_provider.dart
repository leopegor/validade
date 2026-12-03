import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../domain/entities/product.dart';
import 'app_providers.dart';
import 'expiration_provider.dart';
import 'notification_provider.dart';

final productSearchQueryProvider = StateProvider<String>((ref) => '');
final productSectorFilterProvider = StateProvider<String?>((ref) => null);

final productListProvider = FutureProvider.autoDispose<List<Product>>((
  ref,
) async {
  final repo = ref.watch(productRepositoryProvider);
  final query = ref.watch(productSearchQueryProvider);
  final sectorId = ref.watch(productSectorFilterProvider);

  return await repo.getProducts(
    query: query,
    sectorId: sectorId,
    includeInactive: false,
  );
});

final productDetailProvider = FutureProvider.autoDispose
    .family<Product?, String>((ref, id) async {
      final repo = ref.watch(productRepositoryProvider);
      return await repo.getProductById(id);
    });

final productActionsProvider = Provider<ProductActions>((ref) {
  return ProductActions(ref);
});

class ProductActions {
  final Ref _ref;
  ProductActions(this._ref);

  Future<Product?> findByGtinOrExternal(String gtin) async {
    final repo = _ref.read(productRepositoryProvider);
    // 1. Tenta local
    final local = await repo.getProductByGtin(gtin);
    if (local != null) return local;

    // 2. Tenta externo
    return await repo.searchExternalProduct(gtin);
  }

  Future<Product> saveProduct(Product product) async {
    final repo = _ref.read(productRepositoryProvider);
    final saved = await repo.saveProduct(product);
    _ref.invalidate(productListProvider);
    _ref.invalidate(productDetailProvider(saved.id));
    return saved;
  }

  Future<void> toggleStatus(String productId, bool isActive) async {
    final repo = _ref.read(productRepositoryProvider);
    await repo.setProductActiveStatus(productId, isActive);
    _ref.invalidate(productListProvider);
    _ref.invalidate(productDetailProvider(productId));
  }

  Future<void> deleteProduct(String productId) async {
    final repo = _ref.read(productRepositoryProvider);
    await repo.deleteProduct(productId);

    _ref.invalidate(productListProvider);
    _ref.invalidate(productDetailProvider(productId));
    _ref.invalidate(activeExpirationRecordsProvider);
    _ref.invalidate(expiredRecordsProvider);
    _ref.invalidate(productExpirationRecordsProvider(productId));

    try {
      await _ref.read(notificationRescheduleProvider).rescheduleAll();
    } catch (_) {}
  }
}
