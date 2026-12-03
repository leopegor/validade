import '../entities/alert_configuration.dart';
import '../entities/expiration_record.dart';
import '../entities/expiration_urgency.dart';
import '../../core/utils/date_formatter.dart';

class ExpirationCalculatorService {
  /// Calcula os dias restantes e o nível de urgência de um registro com base nas configurações
  static ExpirationRecord enrich(
    ExpirationRecord record,
    List<AlertConfiguration> alertConfigs, [
    DateTime? referenceDate,
  ]) {
    final now = referenceDate ?? DateTime.now();
    final days = DateFormatter.daysUntil(record.expirationDate, now);
    final urgency = resolveUrgency(days, alertConfigs);

    return record.copyWith(urgency: urgency, daysRemaining: days);
  }

  /// Resolve o nível de urgência com base nos dias restantes e nas faixas configuradas
  static ExpirationUrgency resolveUrgency(
    int daysRemaining,
    List<AlertConfiguration> alertConfigs,
  ) {
    if (daysRemaining < 0) {
      return ExpirationUrgency.expired;
    }

    if (daysRemaining == 0) {
      return ExpirationUrgency.critical;
    }

    // Filtra apenas faixas ativas e ordena pelo menor daysThreshold
    final activeConfigs = alertConfigs.where((c) => c.isActive).toList()
      ..sort((a, b) => a.daysThreshold.compareTo(b.daysThreshold));

    if (alertConfigs.isEmpty) {
      // Regras de fallback padrão caso não haja configurações customizadas salvas
      if (daysRemaining <= 3) return ExpirationUrgency.critical;
      if (daysRemaining <= 15) return ExpirationUrgency.warning;
      if (daysRemaining <= 30) return ExpirationUrgency.near;
      return ExpirationUrgency.normal;
    }

    for (final config in activeConfigs) {
      if (daysRemaining <= config.daysThreshold) {
        return config.urgencyLevel;
      }
    }

    return ExpirationUrgency.normal;
  }

  /// Ordena registros priorizando os mais urgentes (Vencidos primeiro, depois mais próximos)
  static List<ExpirationRecord> sortForUrgency(List<ExpirationRecord> records) {
    final list = List<ExpirationRecord>.from(records);
    list.sort((a, b) {
      final urgencyA = a.urgency?.sortPriority ?? 99;
      final urgencyB = b.urgency?.sortPriority ?? 99;

      if (urgencyA != urgencyB) {
        return urgencyA.compareTo(urgencyB);
      }

      // Se ambos tiverem mesma urgência, ordena pela data de validade mais próxima
      return a.expirationDate.compareTo(b.expirationDate);
    });
    return list;
  }
}
