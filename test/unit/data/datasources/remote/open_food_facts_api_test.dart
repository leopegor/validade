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
      expect(request.url.queryParameters['product_type'], 'all');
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

  test(
    'recusa descrição de outra embalagem e prioriza o nome em português',
    () async {
      var returnedGtin = '7894900011517';
      final api = OpenFoodFactsApi(
        MockClient(
          (request) async => Response(
            jsonEncode({
              'status': 1,
              'product': {
                'code': returnedGtin,
                'product_name': 'Soft drink',
                'product_name_pt': 'Refrigerante 350 ml',
                'quantity': '350 ml',
                'brands': [],
              },
            }),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      expect(await api.fetchProductByGtin('7894900010039'), isNull);
      returnedGtin = '7894900010039';
      final product = await api.fetchProductByGtin('07894900010039');
      expect(product?.name, 'Refrigerante 350 ml');
      expect(product?.unit, ProductUnit.ml);
    },
  );
}
