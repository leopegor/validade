import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/constants/units.dart';
import 'package:projeto_validade/core/utils/net_content_parser.dart';

void main() {
  test('aceita vírgula decimal e formata sem zeros à direita', () {
    expect(NetContentParser.parseNumber('1,5'), 1.5);
    expect(NetContentParser.formatNumber(1.5), '1.5');
    expect(NetContentParser.formatNumber(500), '500');
  });

  test('converte conteúdo armazenado para gramas ou litros', () {
    final grams = NetContentParser.parseStored('500g', ProductUnit.un)!;
    expect(grams.grams, 500);
    expect(grams.unit, ProductUnit.g);

    final liters = NetContentParser.parseStored('1L', ProductUnit.un)!;
    expect(liters.liters, 1);
    expect(liters.unit, ProductUnit.l);

    final milliliters = NetContentParser.parseStored('500 ml', ProductUnit.un)!;
    expect(milliliters.liters, 0.5);
    expect(milliliters.unit, ProductUnit.ml);

    final kilograms = NetContentParser.parseStored('1,5 kg', ProductUnit.un)!;
    expect(kilograms.grams, 1500);
    expect(kilograms.unit, ProductUnit.kg);

    final units = NetContentParser.parseStored('12 UN', ProductUnit.un)!;
    expect(units.units, 12);
    expect(units.unit, ProductUnit.un);

    final packages = NetContentParser.parseStored('6 PCT', ProductUnit.un)!;
    expect(packages.units, 6);
    expect(packages.unit, ProductUnit.pct);
  });

  test('gera conteúdo normalizado apenas com um dos campos', () {
    expect(NetContentParser.build(grams: 500, unit: ProductUnit.g), '500g');
    expect(NetContentParser.build(liters: 1.5, unit: ProductUnit.l), '1.5L');
    expect(NetContentParser.build(units: 12, unit: ProductUnit.un), '12 UN');
    expect(
      NetContentParser.build(grams: 500, liters: 1, unit: ProductUnit.g),
      isNull,
    );
    expect(NetContentParser.build(unit: ProductUnit.un), isNull);
  });
}
