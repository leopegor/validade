import 'package:intl/intl.dart';

class DateFormatter {
  DateFormatter._();

  static final DateFormat _brazilianDate = DateFormat('dd/MM/yyyy');
  static final DateFormat _brazilianDateTime = DateFormat('dd/MM/yyyy HH:mm');
  static final DateFormat _dbDate = DateFormat('yyyy-MM-dd');

  /// Formata DateTime para 'dd/MM/aaaa'
  static String format(DateTime? date) {
    if (date == null) return '';
    return _brazilianDate.format(date);
  }

  /// Formata DateTime para 'dd/MM/aaaa HH:mm'
  static String formatWithTime(DateTime? date) {
    if (date == null) return '';
    return _brazilianDateTime.format(date);
  }

  /// Formata para persistência ISO 'yyyy-MM-dd'
  static String toDbString(DateTime date) {
    return _dbDate.format(date);
  }

  /// Converte string 'dd/MM/aaaa' ou 'yyyy-MM-dd' para DateTime
  static DateTime? parse(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    final trimmed = value.trim();
    try {
      if (trimmed.contains('/')) {
        return _brazilianDate.parseStrict(trimmed);
      } else if (trimmed.contains('-')) {
        return DateTime.parse(trimmed);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Normaliza DateTime para início do dia (00:00:00) para comparação limpa de datas
  static DateTime dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  /// Calcula a quantidade exata de dias entre hoje e a data de validade
  static int daysUntil(DateTime expirationDate, [DateTime? currentDate]) {
    final now = dateOnly(currentDate ?? DateTime.now());
    final exp = dateOnly(expirationDate);
    return DateTime.utc(
      exp.year,
      exp.month,
      exp.day,
    ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }
}
