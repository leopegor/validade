import '../constants/units.dart';

class ParsedNetContent {
  final double? grams;
  final double? liters;
  final double? units;
  final ProductUnit? unit;

  const ParsedNetContent({this.grams, this.liters, this.units, this.unit});
}

class NetContentParser {
  static double? parseNumber(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = double.tryParse(value.trim().replaceAll(',', '.'));
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  static String formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  static ProductUnit? _unitFromCode(String? code) {
    if (code == null) return null;
    for (final unit in ProductUnit.values) {
      if (unit.code.toLowerCase() == code.toLowerCase()) return unit;
    }
    return null;
  }

  static ParsedNetContent? parseStored(String? raw, ProductUnit fallbackUnit) {
    if (raw == null || raw.trim().isEmpty) return null;
    final match = RegExp(r'([0-9]+(?:[.,][0-9]+)?)\s*([a-zA-Z]{1,3})?')
        .firstMatch(raw);
    if (match == null) return null;

    final value = parseNumber(match.group(1));
    if (value == null) return null;

    final unit = _unitFromCode(match.group(2)) ?? fallbackUnit;

    if (unit == ProductUnit.kg) {
      return ParsedNetContent(grams: value * 1000, unit: unit);
    }
    if (unit == ProductUnit.g) {
      return ParsedNetContent(grams: value, unit: unit);
    }
    if (unit == ProductUnit.ml) {
      return ParsedNetContent(liters: value / 1000, unit: unit);
    }
    if (unit == ProductUnit.l) {
      return ParsedNetContent(liters: value, unit: unit);
    }
    return ParsedNetContent(units: value, unit: unit);
  }

  static String? build({
    double? grams,
    double? liters,
    double? units,
    required ProductUnit unit,
  }) {
    final filled = <Object>[
      if (grams != null && grams > 0) grams,
      if (liters != null && liters > 0) liters,
      if (units != null && units > 0) units,
    ];
    if (filled.length != 1) return null;

    if (filled.single == grams) return '${formatNumber(grams!)}g';
    if (filled.single == liters) return '${formatNumber(liters!)}L';
    return '${formatNumber(units!)} ${unit.code}';
  }
}
