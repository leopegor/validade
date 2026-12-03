import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/utils/barcode_validator.dart';
import '../../models/product_model.dart';

class BrazilianRetailCatalog {
  final http.Client _client;

  BrazilianRetailCatalog([http.Client? client])
    : _client = client ?? http.Client();

  Future<ProductModel?> fetchProductByGtin(String gtin) async {
    if (!BarcodeValidator.isValidGtin(gtin)) return null;
    // Um zero de preenchimento em GTIN-14 representa o mesmo EAN-13.
    final ean = gtin.length == 14 && gtin.startsWith('0')
        ? gtin.substring(1)
        : gtin;
    final uri = Uri.https(
      'www.supermercadospaguemenos.com.br',
      '/api/catalog_system/pub/products/search',
      {'fq': 'alternateIds_Ean:$ean'},
    );
    try {
      final response = await _client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return null;
      final products = jsonDecode(utf8.decode(response.bodyBytes));
      if (products is! List) return null;
      for (final product in products.whereType<Map>()) {
        final items = product['items'];
        if (items is! List) continue;
        for (final item in items.whereType<Map>()) {
          if (item['ean']?.toString() != ean) continue;
          final name =
              [item['nameComplete'], product['productName'], item['name']]
                  .whereType<String>()
                  .map((v) => v.trim())
                  .where((v) => v.isNotEmpty)
                  .firstOrNull;
          if (name == null) continue;
          final now = DateTime.now().toUtc();
          return ProductModel(
            id: '',
            gtin: gtin,
            name: name,
            brand: product['brand'] is String ? product['brand'] : null,
            source: 'pague_menos',
            createdAt: now,
            updatedAt: now,
          );
        }
      }
    } catch (_) {
      // O próximo catálogo ainda pode identificar o produto.
    }
    return null;
  }
}
