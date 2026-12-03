import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/utils/date_formatter.dart';
import '../entities/expiration_record.dart';

class NotificationService {
  static final NotificationService instance = NotificationService();

  static const String channelId = 'validity_alerts_channel';
  static const String channelName = 'Alertas de Validade';

  final FlutterLocalNotificationsPlugin _notificationsPlugin;
  bool _isInitialized = false;
  bool get _isSupported => Platform.isAndroid || Platform.isIOS;

  NotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _notificationsPlugin = plugin ?? FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    if (_isInitialized) return;

    if (!_isSupported) {
      _isInitialized = true;
      return;
    }

    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));

    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await _notificationsPlugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (response) {},
    );

    if (Platform.isAndroid) {
      final android = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description:
              'Notificações de produtos próximos do vencimento e vencidos',
          importance: Importance.high,
          enableVibration: true,
          showBadge: true,
        ),
      );
      await android?.requestNotificationsPermission();
    }

    _isInitialized = true;
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription:
            'Notificações de produtos próximos do vencimento e vencidos',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      ),
    );
  }

  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_isInitialized) await initialize();
    if (!_isSupported) return;
    await _notificationsPlugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details(),
      payload: payload,
    );
  }

  Future<void> showExpirationAlert({
    required int id,
    required String title,
    required String body,
  }) => showNow(id: id, title: title, body: body);

  Future<void> schedule({
    required int id,
    required DateTime scheduledDate,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_isInitialized) await initialize();
    if (!_isSupported) return;
    if (!scheduledDate.isAfter(DateTime.now())) return;

    final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
    await _notificationsPlugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      payload: payload,
      scheduledDate: tzDate,
      notificationDetails: _details(),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  Future<void> cancelNotification(int id) async {
    if (!_isInitialized) await initialize();
    if (!_isSupported) return;
    await _notificationsPlugin.cancel(id: id);
  }

  Future<void> cancelAll() async {
    if (!_isInitialized) await initialize();
    if (!_isSupported) return;
    await _notificationsPlugin.cancelAll();
  }

  Future<void> notifyRecordUrgency(ExpirationRecord record) async {
    final days =
        record.daysRemaining ?? DateFormatter.daysUntil(record.expirationDate);
    if (days > 3) return;

    final title = days < 0
        ? 'Produto vencido'
        : days == 0
        ? 'Vence hoje'
        : 'Vencimento iminente';
    final body = '${record.product?.name ?? 'Produto'} vence em $days dia(s).';
    await showNow(
      id: stableId('${record.id}:urgency:$days'),
      title: title,
      body: body,
    );
  }

  static int stableId(String key) =>
      Object.hash(key, key.length).abs() & 0x7FFFFFFF;
}
