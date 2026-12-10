import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/units.dart';
import '../../../core/utils/barcode_validator.dart';
import '../../../core/utils/net_content_parser.dart';
import '../../models/product_model.dart';

class OpenFoodFactsApi {
  final http.Client _client;

  OpenFoodFactsApi([http.Client? client]) : _client = client ?? http.Client();

  /// Busca produto pelo código de barras no Open Food Facts
  Future<ProductModel?> fetchProductByGtin(String gtin) async {
    final cleanGtin = BarcodeValidator.normalize(gtin);
    if (!BarcodeValidator.isValidGtin(cleanGtin)) return null;

    final url =
        Uri.parse('${AppConstants.openFoodFactsEndpoint}$cleanGtin.json')
            .replace(
              queryParameters: {
                'product_type': 'all',
                'fields': 'code,product_name_pt,product_name,generic_name_pt,generic_name,brands,categories,quantity',
              },
            );

    try {
      final response = await _client
          .get(url, headers: {'User-Agent': 'ValidadeSupermercado/1.0'})
          .timeout(AppConstants.apiTimeout);

      if (response.statusCode != 200) {
        return null;
      }

      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final status = data['status'];
      if (status != 1 || data['product'] == null) {
        return null;
      }

      final productData = data['product'] as Map<String, dynamic>;

      final responseCode = (productData['code'] ?? data['code'])?.toString();
      if (responseCode != null &&
          !BarcodeValidator.equivalentCodes(cleanGtin).contains(responseCode)) {
        return null;
      }

      // Extrai campos principais
      final productName =
          ['product_name_pt', 'product_name', 'generic_name_pt', 'generic_name']
              .map((key) => productData[key])
              .whereType<String>()
              .map((name) => name.trim())
              .where((name) => name.isNotEmpty)
              .firstOrNull;
      if (productName == null) return null;

      final brands = productData['brands'] is String
          ? productData['brands'] as String
          : null;
      final categories = productData['categories'] is String
          ? productData['categories'] as String
          : null;
      final quantity = productData['quantity'] is String
          ? productData['quantity'] as String
          : null;

      final unit =
          NetContentParser.parseStored(quantity, ProductUnit.un)?.unit ??
          ProductUnit.un;

      final now = DateTime.now().toUtc();
      return ProductModel(
        id: 'ext-$cleanGtin',
        gtin: cleanGtin,
        name: productName.trim(),
        brand: brands?.trim(),
        category: categories?.split(',').firstOrNull?.trim(),
        unit: unit,
        netContent: quantity?.trim(),
        source: 'open_food_facts',
        createdAt: now,
        updatedAt: now,
      );
    } catch (_) {
      // Falha de rede, timeout ou json inválido não devem quebrar o fluxo do app
      return null;
    }
  }
}
