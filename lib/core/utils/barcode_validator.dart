class BarcodeValidator {
  BarcodeValidator._();

  /// Normaliza código de barras (remove espaços e caracteres não numéricos)
  static String normalize(String barcode) {
    return barcode.trim().replaceAll(RegExp(r'\s+'), '');
  }

  /// Verifica se o formato é suportado (EAN-8, UPC-A 12 dígitos, EAN-13, GTIN-14)
  static bool isValidGtin(String barcode) {
    final cleaned = normalize(barcode);
    if (!RegExp(r'^(?:\d{8}|\d{12,14})$').hasMatch(cleaned)) {
      return false;
    }

    // Validação matemática do dígito verificador (mod 10 com pesos alternados 3 e 1)
    return _verifyChecksum(cleaned);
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
