import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/data/models/notification_settings_model.dart';
import 'package:projeto_validade/data/models/sync_queue_item_model.dart';

void main() {
  test('fila de sincronização preserva tentativas e erros no round-trip', () {
    final now = DateTime.utc(2026, 11, 19, 12);
    final item = SyncQueueItemModel(
      id: 'q-1',
      entityName: 'expiration_records',
      entityId: 'rec-1',
      operation: 'UPDATE',
      payloadJson: '{"id":"rec-1"}',
      retryCount: 3,
      status: 'failed',
      errorMessage: 'timeout',
      createdAt: now,
      updatedAt: now,
    );

    final restored = SyncQueueItemModel.fromMap(item.toMap());

    expect(restored.id, 'q-1');
    expect(restored.retryCount, 3);
    expect(restored.status, 'failed');
    expect(restored.errorMessage, 'timeout');
    expect(restored.payloadJson, '{"id":"rec-1"}');
  });

  test('configurações de notificação convertem booleanos do SQLite', () {
    final settings = NotificationSettingsModel.fromMap({
      'id': 'n-1',
      'user_id': 'usr-1',
      'push_enabled': 1,
      'daily_digest': 0,
      'preferred_hour': '07:00',
      'notify_on_critical': true,
      'notify_on_warning': false,
      'updated_at': '2026-11-19T12:00:00.000Z',
    });

    expect(settings.pushEnabled, isTrue);
    expect(settings.dailyDigest, isFalse);
    expect(settings.notifyOnCritical, isTrue);
    expect(settings.notifyOnWarning, isFalse);
    expect(settings.preferredHour, '07:00');
  });
}
