import '../entities/product.dart';

abstract class ProductRepository {
  Future<List<Product>> getProducts({
    String? query,
    String? sectorId,
    bool includeInactive = false,
  });
  Future<Product?> getProductById(String id);
  Future<Product?> getProductByGtin(String gtin);
  Future<Product?> searchExternalProduct(String gtin);
  Future<Product> saveProduct(Product product);
  Future<void> setProductActiveStatus(String productId, bool isActive);
  Future<void> deleteProduct(String productId);
}
