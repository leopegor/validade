import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/domain/entities/expiration_record.dart';
import 'package:projeto_validade/domain/services/duplicate_detection_service.dart';

void main() {
  group('DuplicateDetectionService', () {
    final expDate = DateTime(2026, 12, 25);
    final now = DateTime(2026, 11, 19);

    test('deve normalizar lote vazio e espaços para null', () {
      expect(DuplicateDetectionService.normalizeBatch(''), isNull);
      expect(DuplicateDetectionService.normalizeBatch('   '), isNull);
      expect(DuplicateDetectionService.normalizeBatch(null), isNull);
      expect(
        DuplicateDetectionService.normalizeBatch('  l001  '),
        equals('L001'),
      );
    });

    test(
      'deve identificar duplicidade com mesmo produto, setor, validade e lote',
      () {
        final isDup = DuplicateDetectionService.areDuplicates(
          productIdA: 'prod-1',
          sectorIdA: 'sec-1',
          expirationDateA: expDate,
          batchNumberA: 'L01',
          productIdB: 'prod-1',
          sectorIdB: 'sec-1',
          expirationDateB: expDate,
          batchNumberB: 'l01',
        );
        expect(isDup, isTrue);
      },
    );

    test(
      'deve identificar duplicidade quando ambos os registros não possuem lote',
      () {
        final isDup = DuplicateDetectionService.areDuplicates(
          productIdA: 'prod-1',
          sectorIdA: 'sec-1',
          expirationDateA: expDate,
          batchNumberA: null,
          productIdB: 'prod-1',
          sectorIdB: 'sec-1',
          expirationDateB: expDate,
          batchNumberB: '  ',
        );
        expect(isDup, isTrue);
      },
    );

    test('não deve considerar duplicado se o lote for diferente', () {
      final isDup = DuplicateDetectionService.areDuplicates(
        productIdA: 'prod-1',
        sectorIdA: 'sec-1',
        expirationDateA: expDate,
        batchNumberA: 'L01',
        productIdB: 'prod-1',
        sectorIdB: 'sec-1',
        expirationDateB: expDate,
        batchNumberB: 'L02',
      );
      expect(isDup, isFalse);
    });

    test('não deve considerar duplicado se o setor for diferente', () {
      final isDup = DuplicateDetectionService.areDuplicates(
        productIdA: 'prod-1',
        sectorIdA: 'sec-1',
        expirationDateA: expDate,
        batchNumberA: 'L01',
        productIdB: 'prod-1',
        sectorIdB: 'sec-2',
        expirationDateB: expDate,
        batchNumberB: 'L01',
      );
      expect(isDup, isFalse);
    });

    test(
      'não deve considerar duplicado se a data de validade for diferente',
      () {
        final isDup = DuplicateDetectionService.areDuplicates(
          productIdA: 'prod-1',
          sectorIdA: 'sec-1',
          expirationDateA: DateTime(2026, 12, 25),
          batchNumberA: 'L01',
          productIdB: 'prod-1',
          sectorIdB: 'sec-1',
          expirationDateB: DateTime(2026, 12, 26),
          batchNumberB: 'L01',
        );
        expect(isDup, isFalse);
      },
    );

    test('preserva flag de quantidade aproximada quando não informada', () {
      final existing = ExpirationRecord(
        id: 'rec-approx',
        productId: 'prod-1',
        sectorId: 'sec-1',
        userId: 'usr-1',
        quantity: 3,
        isApproximateQty: true,
        batchNumber: 'L01',
        expirationDate: expDate,
        createdAt: now,
        updatedAt: now,
      );

      final merged = DuplicateDetectionService.mergeQuantity(
        existing: existing,
        additionalQuantity: 2,
      );

      expect(merged.quantity, equals(5));
      expect(merged.isApproximateQty, isTrue);
      expect(merged.updatedAt, isNotNull);
    });

    test('fecha registro quando a quantidade resultante é zero', () {
      final existing = ExpirationRecord(
        id: 'rec-zero',
        productId: 'prod-1',
        sectorId: 'sec-1',
        userId: 'usr-1',
        quantity: 5,
        batchNumber: 'L01',
        expirationDate: expDate,
        createdAt: now,
        updatedAt: now,
      );

      final merged = DuplicateDetectionService.mergeQuantity(
        existing: existing,
        additionalQuantity: -5,
      );

      expect(merged.quantity, equals(0));
      expect(merged.status, equals('closed'));
    });

    test('ignora registro excluído ao buscar duplicidade', () {
      final existing = ExpirationRecord(
        id: 'rec-old',
        productId: 'prod-1',
        sectorId: 'sec-1',
        userId: 'usr-1',
        quantity: 5,
        batchNumber: 'L01',
        expirationDate: expDate,
        createdAt: now,
        updatedAt: now,
      );

      final duplicate = DuplicateDetectionService.findDuplicate(
        productId: 'prod-1',
        sectorId: 'sec-1',
        batchNumber: 'L01',
        expirationDate: expDate,
        existingRecords: [existing],
        excludeRecordId: 'rec-old',
      );

      expect(duplicate, isNull);
    });

    test(
      'deve somar quantidade ao registro existente preservando integridade',
      () {
        final existing = ExpirationRecord(
          id: 'rec-1',
          productId: 'prod-1',
          sectorId: 'sec-1',
          userId: 'usr-1',
          quantity: 10,
          batchNumber: 'L01',
          expirationDate: expDate,
          createdAt: now,
          updatedAt: now,
        );

        final merged = DuplicateDetectionService.mergeQuantity(
          existing: existing,
          additionalQuantity: 5,
          isApproximate: true,
        );

        expect(merged.id, equals('rec-1'));
        expect(merged.quantity, equals(15));
        expect(merged.isApproximateQty, isTrue);
        expect(merged.status, equals('active'));
      },
    );
  });
}
