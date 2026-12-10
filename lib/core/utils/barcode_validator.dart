class BarcodeValidator {
  BarcodeValidator._();

  /// Normaliza código de barras (remove espaços, preservando códigos internos)
  static String normalize(String barcode) {
    return barcode.trim().replaceAll(RegExp(r'\s+'), '');
  }

  /// Verifica se o formato é suportado (EAN-8, UPC-A 12 dígitos, EAN-13, GTIN-14)
  static bool isValidGtin(String barcode) {
    final cleaned = normalize(barcode);
    if (!cleaned.contains(RegExp(r'[1-9]')) ||
        !RegExp(r'^(?:\d{8}|\d{12,14})$').hasMatch(cleaned)) {
      return false;
    }

    // Validação matemática do dígito verificador (mod 10 com pesos alternados 3 e 1)
    return _verifyChecksum(cleaned);
  }

  /// Representações GS1 do mesmo identificador, sem alterar dígitos da embalagem.
  static List<String> equivalentCodes(String barcode) {
    final code = normalize(barcode);
    if (!isValidGtin(code)) return [code];

    final identity = code.padLeft(14, '0');
    return [
      code,
      for (final length in const [13, 12, 8, 14])
        if (length != code.length &&
            identity
                .substring(0, 14 - length)
                .split('')
                .every((digit) => digit == '0'))
          identity.substring(14 - length),
    ];
  }

  static bool isRestrictedCirculation(String barcode) {
    if (!isValidGtin(barcode)) return false;
    final codes = equivalentCodes(barcode);
    final smallest = codes.reduce((a, b) => a.length <= b.length ? a : b);
    return switch (smallest.length) {
      8 => smallest.startsWith('0') || smallest.startsWith('2'),
      12 => smallest.startsWith('2') || smallest.startsWith('4'),
      13 => smallest.startsWith('2'),
      _ => false,
    };
  }

  static bool _verifyChecksum(String code) {
    final length = code.length;
    final checkDigit = int.tryParse(code[length - 1]);
    if (checkDigit == null) return false;

    int sum = 0;
    bool multiplyByThree = true;

    for (int i = length - 2; i >= 0; i--) {
      final digit = int.tryParse(code[i]);
      if (digit == null) return false;

      sum += digit * (multiplyByThree ? 3 : 1);
      multiplyByThree = !multiplyByThree;
    }

    final calculatedCheck = (10 - (sum % 10)) % 10;
    return calculatedCheck == checkDigit;
  }
}
