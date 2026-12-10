import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/utils/barcode_validator.dart';

void main() {
  test('reconhece UPC e EAN com zeros de preenchimento', () {
    expect(
      BarcodeValidator.equivalentCodes('036000291452'),
      containsAll(['0036000291452', '00036000291452']),
    );
    expect(BarcodeValidator.equivalentCodes('07894900010039'), [
      '07894900010039',
      '7894900010039',
    ]);
  });

  test('não confunde caixa com unidade nem corrige dígito inválido', () {
    expect(BarcodeValidator.equivalentCodes('17894900010036'), [
      '17894900010036',
    ]);
    expect(BarcodeValidator.isValidGtin('17894900010036'), isTrue);
    expect(BarcodeValidator.isValidGtin('7894900010038'), isFalse);
    expect(BarcodeValidator.isValidGtin('0000000000000'), isFalse);
  });

  test('distingue código local de peso de GTIN brasileiro global', () {
    expect(BarcodeValidator.isValidGtin('2001234005005'), isTrue);
    expect(BarcodeValidator.isRestrictedCirculation('2001234005005'), isTrue);
    expect(BarcodeValidator.isRestrictedCirculation('7891910000197'), isFalse);
  });
}
