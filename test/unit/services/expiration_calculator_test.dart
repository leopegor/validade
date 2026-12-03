import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/utils/date_formatter.dart';
import 'package:projeto_validade/domain/entities/alert_configuration.dart';
import 'package:projeto_validade/domain/entities/expiration_record.dart';
import 'package:projeto_validade/domain/entities/expiration_urgency.dart';
import 'package:projeto_validade/domain/services/expiration_calculator_service.dart';

void main() {
  group('ExpirationCalculatorService', () {
    final referenceDate = DateTime(2026, 11, 19);

    final alertConfigs = [
      AlertConfiguration(
        id: '1',
        name: 'Atenção 30d',
        daysThreshold: 30,
        urgencyLevel: ExpirationUrgency.near,
        colorHex: '#3B82F6',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
      AlertConfiguration(
        id: '2',
        name: 'Alerta 15d',
        daysThreshold: 15,
        urgencyLevel: ExpirationUrgency.warning,
        colorHex: '#F59E0B',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
      AlertConfiguration(
        id: '3',
        name: 'Urgente 3d',
        daysThreshold: 3,
        urgencyLevel: ExpirationUrgency.critical,
        colorHex: '#EF4444',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
    ];

    test(
      'deve identificar produto vencido quando a data for anterior a hoje',
      () {
        final pastDate = DateTime(2026, 11, 10);
        final days = DateFormatter.daysUntil(pastDate, referenceDate);
        expect(days, equals(-9));

        final urgency = ExpirationCalculatorService.resolveUrgency(
          days,
          alertConfigs,
        );
        expect(urgency, equals(ExpirationUrgency.expired));
      },
    );

    test('deve identificar vencimento hoje como crítico', () {
      final todayDate = DateTime(2026, 11, 19);
      final days = DateFormatter.daysUntil(todayDate, referenceDate);
      expect(days, equals(0));

      final urgency = ExpirationCalculatorService.resolveUrgency(
        days,
        alertConfigs,
      );
      expect(urgency, equals(ExpirationUrgency.critical));
    });

    test('deve categorizar como crítico quando faltarem 3 dias ou menos', () {
      final criticalDate = DateTime(2026, 11, 22);
      final days = DateFormatter.daysUntil(criticalDate, referenceDate);
      expect(days, equals(3));

      final urgency = ExpirationCalculatorService.resolveUrgency(
        days,
        alertConfigs,
      );
      expect(urgency, equals(ExpirationUrgency.critical));
    });

    test('deve categorizar como warning quando faltarem entre 4 e 15 dias', () {
      final warningDate = DateTime(2026, 11, 29); // 10 dias
      final days = DateFormatter.daysUntil(warningDate, referenceDate);
      expect(days, equals(10));

      final urgency = ExpirationCalculatorService.resolveUrgency(
        days,
        alertConfigs,
      );
      expect(urgency, equals(ExpirationUrgency.warning));
    });

    test('deve categorizar como near quando faltarem entre 16 e 30 dias', () {
      final nearDate = DateTime(2026, 12, 10); // 21 dias
      final days = DateFormatter.daysUntil(nearDate, referenceDate);
      expect(days, equals(21));

      final urgency = ExpirationCalculatorService.resolveUrgency(
        days,
        alertConfigs,
      );
      expect(urgency, equals(ExpirationUrgency.near));
    });

    test('deve categorizar como normal quando faltarem mais de 30 dias', () {
      final farDate = DateTime(2027, 2, 1);
      final days = DateFormatter.daysUntil(farDate, referenceDate);
      expect(days > 30, isTrue);

      final urgency = ExpirationCalculatorService.resolveUrgency(
        days,
        alertConfigs,
      );
      expect(urgency, equals(ExpirationUrgency.normal));
    });

    test(
      'deve enriquecer o registro com dias restantes e urgência corretamente',
      () {
        final record = ExpirationRecord(
          id: 'rec-1',
          productId: 'prod-1',
          sectorId: 'sec-1',
          userId: 'usr-1',
          quantity: 10,
          expirationDate: DateTime(2026, 11, 21), // 2 dias
          createdAt: DateTime(2026, 11, 1),
          updatedAt: DateTime(2026, 11, 1),
        );

        final enriched = ExpirationCalculatorService.enrich(
          record,
          alertConfigs,
          referenceDate,
        );
        expect(enriched.daysRemaining, equals(2));
        expect(enriched.urgency, equals(ExpirationUrgency.critical));
      },
    );

    test('deve ordenar registros priorizando os vencidos primeiro e depois os mais urgentes', () {
      final recExpired = ExpirationRecord(
        id: '1',
        productId: 'p',
        sectorId: 's',
        userId: 'u',
        quantity: 5,
        expirationDate: DateTime(2026, 11, 15), // vencido
        createdAt: referenceDate,
        updatedAt: referenceDate,
      );
      final recCritical = ExpirationRecord(
        id: '2',
        productId: 'p',
        sectorId: 's',
        userId: 'u',
        quantity: 5,
        expirationDate: DateTime(2026, 11, 20), // 1 dia
        createdAt: referenceDate,
        updatedAt: referenceDate,
      );
      final recNormal = ExpirationRecord(
        id: '3',
        productId: 'p',
        sectorId: 's',
        userId: 'u',
        quantity: 5,
        expirationDate: DateTime(2027, 5, 1), // longe
        createdAt: referenceDate,
        updatedAt: referenceDate,
      );

      final enrichedExpired = ExpirationCalculatorService.enrich(
        recExpired,
        alertConfigs,
        referenceDate,
      );
      final enrichedCritical = ExpirationCalculatorService.enrich(
        recCritical,
        alertConfigs,
        referenceDate,
      );
      final enrichedNormal = ExpirationCalculatorService.enrich(
        recNormal,
        alertConfigs,
        referenceDate,
      );

      final sorted = ExpirationCalculatorService.sortForUrgency([
        enrichedNormal,
        enrichedExpired,
        enrichedCritical,
      ]);

      expect(sorted[0].id, equals('1')); // Vencido primeiro
      expect(sorted[1].id, equals('2')); // Crítico segundo
      expect(sorted[2].id, equals('3')); // Normal por último
    });
  });
}
