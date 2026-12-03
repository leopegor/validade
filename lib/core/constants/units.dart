/// Unidades de comercialização brasileiras suportadas
enum ProductUnit {
  un('UN', 'Unidade'),
  kg('KG', 'Quilograma'),
  g('G', 'Grama'),
  l('L', 'Litro'),
  ml('ML', 'Mililitro'),
  pct('PCT', 'Pacote'),
  cx('CX', 'Caixa'),
  fd('FD', 'Fardo');

  final String code;
  final String label;

  const ProductUnit(this.code, this.label);

  static ProductUnit fromCode(String? code) {
    if (code == null) return ProductUnit.un;
    final upper = code.trim().toUpperCase();
    return ProductUnit.values.firstWhere(
      (u) => u.code == upper,
      orElse: () => ProductUnit.un,
    );
  }

  String get displayName => '$code — $label';
}
