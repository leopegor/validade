import 'dart:convert';

import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/data/datasources/remote/open_food_facts_api.dart';
import 'package:projeto_validade/core/constants/units.dart';

void main() {
  test('extrai nome e marca da resposta do Open Food Facts', () async {
    final client = MockClient((request) async {
      expect(request.url.path, contains('3017620422003'));
      return Response(
        jsonEncode({
          'status': 1,
          'product': {
            'product_name': 'Nutella',
            'brands': 'Ferrero',
            'quantity': '400g',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final product = await OpenFoodFactsApi(client)
        .fetchProductByGtin('3017620422003');

    expect(product, isNotNull);
    expect(product!.name, 'Nutella');
    expect(product.brand, 'Ferrero');
    expect(product.unit, ProductUnit.g);
    expect(product.netContent, '400g');
  });

  test('retorna nulo quando produto nao existe na base externa', () async {
    final client = MockClient((request) async {
      return Response(
        jsonEncode({'status': 0}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final product = await OpenFoodFactsApi(client)
        .fetchProductByGtin('0000000000000');

    expect(product, isNull);
  });
}
