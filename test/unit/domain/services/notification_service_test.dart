import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/domain/services/notification_service.dart';

void main() {
  test('gera ID estável e positivo para a mesma chave', () {
    final id = NotificationService.stableId('usr-1|rec-1|band|critical');

    expect(
      id,
      equals(NotificationService.stableId('usr-1|rec-1|band|critical')),
    );
    expect(id, greaterThanOrEqualTo(0));
    expect(id, lessThan(0x80000000));
  });

  test('diferencia chaves de usuário, registro e faixa', () {
    final base = NotificationService.stableId('usr-1|rec-1|band|critical');

    expect(
      NotificationService.stableId('usr-2|rec-1|band|critical'),
      isNot(base),
    );
    expect(
      NotificationService.stableId('usr-1|rec-2|band|critical'),
      isNot(base),
    );
    expect(
      NotificationService.stableId('usr-1|rec-1|band|warning'),
      isNot(base),
    );
  });
}
