import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';
import 'package:projeto_validade/core/constants/units.dart';
import 'package:projeto_validade/data/datasources/remote/oscbr_gtin_api.dart';

void main() {
  test('busca produto nacional na API OSCBR usando token Bearer', () async {
    final requests = <String>[];
    final client = MockClient((request) async {
      requests.add(request.url.path);
      if (request.url.path == '/api/v4/oauth/token') {
        return Response(
          jsonEncode({
            'access_token': 'TOKEN_TESTE',
            'expires_in': 3600,
            'refresh_token': 'REFRESH_TESTE',
            'refresh_expires_in': 604800,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.headers['Authorization'], 'Bearer TOKEN_TESTE');
      return Response(
        jsonEncode({
          'status': 'encontrado',
          'produto': {
            'nome_acento': 'FEIJÃO CARIOCA KICALDO 1KG',
            'marca': 'KICALDO',
            'categoria': 'Alimentos',
            'conteudo': {
              'quantidade': 1,
              'unidade': 'KG',
              'quantidade_unidades': 1,
            },
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = OscbrGtinApi(client, null, 'usuario_teste', 'senha_teste');
    final product = await api.fetchProductByGtin('7896116900029');

    expect(requests, ['/api/v4/oauth/token', '/api/v4/gtin/7896116900029']);
    expect(product, isNotNull);
    expect(product!.name, 'FEIJÃO CARIOCA KICALDO 1KG');
    expect(product.brand, 'KICALDO');
    expect(product.category, 'Alimentos');
    expect(product.unit, ProductUnit.kg);
    expect(product.netContent, '1KG');
    expect(product.source, 'oscbr');
  });

  test('faz fallback para V3 quando plano nao libera V4', () async {
    final client = MockClient((request) async {
      if (request.url.path == '/api/v4/oauth/token') {
        return Response(
          jsonEncode({'erro': 'V4 nao liberada'}),
          403,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/v3/oauth/token') {
        return Response(
          jsonEncode({'access_token': 'TOKEN_V3', 'expires_in': 3600}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/v4/gtin/7896116900029') {
        return Response(
          jsonEncode({'erro': 'V4 nao liberada'}),
          403,
          headers: {'content-type': 'application/json'},
        );
      }
      return Response(
        jsonEncode({
          'ean': '7896116900029',
          'nome_acento': 'FEIJÃO CARIOCA KICALDO T1 1KG',
          'marca': 'KICALDO',
          'categoria': 'Alimentos',
          'unid_abr': 'UN',
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final api = OscbrGtinApi(client, null, 'usuario_teste', 'senha_teste');
    final product = await api.fetchProductByGtin('7896116900029');

    expect(product, isNotNull);
    expect(product!.name, 'FEIJÃO CARIOCA KICALDO T1 1KG');
    expect(product.unit, ProductUnit.un);
    expect(product.source, 'oscbr');
  });

  test('nao consulta API com digito verificador invalido', () async {
    final client = MockClient((request) async {
      fail('API nao deveria ser chamada');
    });

    final api = OscbrGtinApi(client, 'TOKEN_TESTE');
    final product = await api.fetchProductByGtin('7896116900028');

    expect(product, isNull);
  });

  test('não repete na V3 um GTIN já ausente na V4', () async {
    final requests = <String>[];
    final api = OscbrGtinApi(
      MockClient((request) async {
        requests.add(request.url.path);
        return Response('{"mensagem":"Produto nao encontrado"}', 404);
      }),
      'TOKEN_TESTE',
    );

    expect(await api.fetchProductByGtin('7896116900029'), isNull);
    expect(requests, ['/api/v4/gtin/7896116900029']);
  });
}
