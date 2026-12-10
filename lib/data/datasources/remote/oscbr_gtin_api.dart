import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/units.dart';
import '../../../core/utils/barcode_validator.dart';
import '../../../core/utils/net_content_parser.dart';
import '../../models/product_model.dart';

class OscbrGtinApi {
  final http.Client _client;
  final String _token;
  final String _username;
  final String _password;

  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  DateTime? _refreshExpiresAt;

  OscbrGtinApi([
    http.Client? client,
    String? token,
    String? username,
    String? password,
  ]) : _client = client ?? http.Client(),
       _token = token ?? AppConstants.oscbrToken,
       _username = username ?? AppConstants.oscbrUsername,
       _password = password ?? AppConstants.oscbrPassword;

  bool get isConfigured =>
      _token.isNotEmpty || (_username.isNotEmpty && _password.isNotEmpty);

  Future<ProductModel?> fetchProductByGtin(String rawGtin) async {
    final gtin = BarcodeValidator.normalize(rawGtin);
    if (!BarcodeValidator.isValidGtin(gtin) || !isConfigured) return null;

    final initialToken = await _getAccessToken();
    if (initialToken == null) return null;
    var token = initialToken;

    for (final version in const ['v4', 'v3']) {
      var response = await _getProduct(gtin, token, version);
      if (response?.statusCode == 401) {
        final renewed = await _getAccessToken(forceRefresh: true);
        if (renewed == null || renewed == token) return null;
        token = renewed;
        response = await _getProduct(gtin, token, version);
      }

      final product = _parseProduct(response, gtin, version);
      if (product != null) return product;
      if (response?.statusCode != 403) return null;
    }
    return null;
  }

  ProductModel? _parseProduct(
    http.Response? response,
    String gtin,
    String version,
  ) {
    if (response == null || response.statusCode != 200) return null;

    final data = _responseMap(response);
    if (data == null) return null;
    if (version == 'v4' && data['status'] != 'encontrado') return null;

    final productData = version == 'v4' ? _asMap(data['produto']) : data;
    if (productData == null) return null;

    final returnedCode = _readString(productData['gtin'] ?? productData['ean']);
    if (returnedCode.isNotEmpty &&
        !BarcodeValidator.equivalentCodes(gtin).contains(returnedCode)) {
      return null;
    }

    final name =
        [
          productData['nome_acento'],
          productData['nome'],
        ].map(_readString).where((v) => v.isNotEmpty).firstOrNull ??
        '';
    if (name.isEmpty) return null;

    final manufacturer = _asMap(productData['fabricante']);
    final brand = _readString(productData['marca'] ?? manufacturer?['nome']);
    final category = _readString(productData['categoria']);
    final description = _readString(productData['descricao_completa']);
    final content = version == 'v4' ? _asMap(productData['conteudo']) : null;
    final unit = ProductUnit.fromCode(
      _readString(content?['unidade'] ?? productData['unid_abr']),
    );
    final now = DateTime.now().toUtc();

    return ProductModel(
      id: 'oscbr-$gtin',
      gtin: gtin,
      name: name,
      brand: brand.isEmpty ? null : brand,
      category: category.isEmpty ? null : category,
      description: description.isEmpty ? null : description,
      unit: unit,
      netContent: _buildNetContent(content, unit),
      source: 'oscbr',
      createdAt: now,
      updatedAt: now,
    );
  }

  Future<http.Response?> _getProduct(
    String gtin,
    String token,
    String version,
  ) async {
    try {
      return await _client
          .get(
            Uri.parse('${AppConstants.oscbrEndpoint}/api/$version/gtin/$gtin'),
            headers: {
              'Authorization': 'Bearer $token',
              'Accept': 'application/json',
              'User-Agent': 'ValidadeSupermercado/1.0',
            },
          )
          .timeout(AppConstants.apiTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _getAccessToken({bool forceRefresh = false}) async {
    final now = DateTime.now().toUtc();
    if (!forceRefresh &&
        _accessToken != null &&
        _expiresAt != null &&
        now.isBefore(_expiresAt!.subtract(const Duration(minutes: 1)))) {
      return _accessToken;
    }

    if (_refreshToken != null &&
        _refreshExpiresAt != null &&
        now.isBefore(_refreshExpiresAt!.subtract(const Duration(minutes: 1)))) {
      final renewed = await _refreshAccessToken();
      if (renewed != null) return renewed;
    }

    return _requestToken();
  }

  Future<String?> _requestToken() async {
    final token = _token;
    if (token.isNotEmpty) {
      _accessToken = token;
      _expiresAt = DateTime.now().toUtc().add(const Duration(days: 365));
      return token;
    }

    final username = _username;
    final password = _password;
    if (username.isEmpty || password.isEmpty) return null;

    final credentials = base64Encode(utf8.encode('$username:$password'));
    for (final version in const ['v4', 'v3']) {
      final response = await _postJson(
        Uri.parse('${AppConstants.oscbrEndpoint}/api/$version/oauth/token'),
        headers: {'Authorization': 'Basic $credentials'},
      );
      if (response == null || response.statusCode != 200) continue;
      final token = _storeTokenData(_responseMap(response));
      if (token != null) return token;
    }
    return null;
  }

  Future<String?> _refreshAccessToken() async {
    final refreshToken = _refreshToken;
    if (refreshToken == null) return null;

    final response = await _postJson(
      Uri.parse('${AppConstants.oscbrEndpoint}/api/auth/refresh'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'refresh_token': refreshToken}),
    );
    if (response == null || response.statusCode != 200) return null;
    return _storeTokenData(_responseMap(response));
  }

  Future<http.Response?> _postJson(
    Uri uri, {
    required Map<String, String> headers,
    String body = '',
  }) async {
    try {
      return await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              'Content-Length': utf8.encode(body).length.toString(),
              'User-Agent': 'ValidadeSupermercado/1.0',
              ...headers,
            },
            body: body,
          )
          .timeout(AppConstants.apiTimeout);
    } catch (_) {
      return null;
    }
  }

  String? _storeTokenData(Map<String, dynamic>? data) {
    if (data == null) return null;

    final token = _readString(data['access_token'] ?? data['token']);
    if (token.isEmpty) return null;

    final now = DateTime.now().toUtc();
    _accessToken = token;
    _expiresAt = now.add(
      Duration(seconds: _readInt(data['expires_in']) ?? 3600),
    );

    final refreshToken = _readString(data['refresh_token']);
    _refreshToken = refreshToken.isEmpty ? null : refreshToken;
    final refreshSeconds = _readInt(data['refresh_expires_in']);
    _refreshExpiresAt = refreshSeconds == null
        ? null
        : now.add(Duration(seconds: refreshSeconds));

    return token;
  }

  Map<String, dynamic>? _responseMap(http.Response response) {
    try {
      return _asMap(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      return null;
    }
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  String _readString(dynamic value) => value?.toString().trim() ?? '';

  int? _readInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  double? _readDouble(dynamic value) {
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is num) return value.toDouble();
    return NetContentParser.parseNumber(value?.toString());
  }

  String? _buildNetContent(Map<String, dynamic>? content, ProductUnit unit) {
    if (content == null) return null;

    final quantity = _readDouble(content['quantidade']);
    final unitCount = _readDouble(content['quantidade_unidades']);

    if (unit == ProductUnit.un && unitCount != null && unitCount > 0) {
      return '${NetContentParser.formatNumber(unitCount)} UN';
    }
    if (quantity == null || quantity <= 0) return null;
    return '${NetContentParser.formatNumber(quantity)}${unit.code}';
  }
}
