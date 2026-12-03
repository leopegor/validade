import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:projeto_validade/data/datasources/remote/brazilian_retail_catalog.dart';

void main() {
  const ean = '7894900010039';
  final catalog = BrazilianRetailCatalog(
    MockClient((request) async {
      expect(
        request.url.queryParameters['fq'],
        startsWith('alternateIds_Ean:'),
      );
      return Response.bytes(
        utf8.encode(
          jsonEncode([
            {
              'productName': 'Refrigerante',
              'items': [
                {'ean': '7894900700015', 'nameComplete': 'Outra embalagem'},
                {'ean': ean, 'nameComplete': 'Refrigerante Original 350ml'},
              ],
            },
          ]),
        ),
        200,
      );
    }),
  );
  test(
    'seleciona a embalagem pelo EAN inclusive com preenchimento GTIN-14',
    () async {
      for (final code in [ean, '0$ean']) {
        final product = await catalog.fetchProductByGtin(code);
        expect(product?.name, 'Refrigerante Original 350ml');
        expect(product?.gtin, code);
        expect(product?.isCatalogSuggestion, true);
      }
    },
  );
  test('ignora resultados de outros códigos', () async {
    expect(await catalog.fetchProductByGtin('7896371019030'), isNull);
  });
}
