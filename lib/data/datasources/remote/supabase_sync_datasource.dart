import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/alert_config_model.dart';
import '../../models/expiration_record_model.dart';
import '../../models/notification_settings_model.dart';
import '../../models/product_model.dart';
import '../../models/sector_model.dart';
import '../../models/sync_queue_item_model.dart';
import '../../models/user_model.dart';

class SupabaseSyncDataSource {
  static const int _pageSize = 500;

  final SupabaseClient? _client;

  SupabaseSyncDataSource([SupabaseClient? client]) : _client = client;

  bool get isConfigured => _client != null;

  bool get hasAuthenticatedSession => _client?.auth.currentSession != null;

  Future<String?> getActiveCompanyId() async {
    final userId = _client?.auth.currentUser?.id;
    if (userId == null) return null;

    try {
      final profile = await _client!
          .from('users')
          .select('company_id')
          .eq('id', userId)
          .eq('is_active', true)
          .maybeSingle();
      final companyId = profile?['company_id'] as String?;
      if (companyId == null || companyId.isEmpty) {
        throw StateError('A conta autenticada precisa de uma empresa ativa.');
      }
      return companyId;
    } on PostgrestException catch (error) {
      // Bases anteriores à separação por empresa não possuem essa coluna.
      if (error.code == '42703' && error.message.contains('company_id')) {
        return null;
      }
      rethrow;
    }
  }

  Future<void> pushQueueItem(
    SyncQueueItemModel item, {
    String? companyId,
  }) async {
    if (!isConfigured) return;

    final table = item.entityName;
    final raw = jsonDecode(item.payloadJson) as Map<String, dynamic>;
    final payload = sanitizePayloadForPostgres(
      table,
      raw,
      companyId: companyId,
    );

    if (table == 'app_configurations') {
      await _client!.from(table).upsert(payload, onConflict: 'key');
      return;
    }

    if (item.operation == 'DELETE') {
      await _client!.from(table).delete().eq('id', item.entityId);
      return;
    }

    final localUpdatedAt = DateTime.tryParse(
      payload['updated_at'] as String? ?? '',
    );
    final remoteUpdatedAt = await _fetchRemoteUpdatedAt(table, item.entityId);
    if (localUpdatedAt != null &&
        remoteUpdatedAt != null &&
        !localUpdatedAt.isAfter(remoteUpdatedAt)) {
      return;
    }

    await _client!.from(table).upsert(payload, onConflict: 'id');
  }

  Future<DateTime?> _fetchRemoteUpdatedAt(String table, String id) async {
    final rows = await _client!
        .from(table)
        .select('updated_at')
        .eq('id', id)
        .limit(1);
    if (rows.isEmpty) return null;
    return DateTime.tryParse(rows.first['updated_at'] as String? ?? '');
  }

  Future<List<Map<String, dynamic>>> _fetchPage(
    String table,
    DateTime? since, {
    String column = 'updated_at',
    int offset = 0,
  }) async {
    var query = _client!.from(table).select();
    if (since != null) {
      query = query.gt(column, since.toUtc().toIso8601String());
    }
    final response = await query
        .order(column)
        .range(offset, offset + _pageSize - 1);
    return (response as List)
        .map((m) => Map<String, dynamic>.from(m as Map))
        .toList();
  }

  Future<List<Map<String, dynamic>>> _fetchAll(
    String table,
    DateTime? since,
  ) async {
    final rows = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final page = await _fetchPage(table, since, offset: offset);
      rows.addAll(page);
      if (page.length < _pageSize) break;
      offset += _pageSize;
    }
    return rows;
  }

  Future<List<UserModel>> fetchUsersSince(DateTime? since) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('users', since);
    return rows.map((m) => UserModel.fromMap(m)).toList();
  }

  Future<List<SectorModel>> fetchSectorsSince(DateTime? since) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('sectors', since);
    return rows.map((m) => SectorModel.fromMap(m)).toList();
  }

  Future<List<ProductModel>> fetchProductsSince(DateTime? since) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('products', since);
    return rows.map((m) => ProductModel.fromMap(m)).toList();
  }

  Future<List<ExpirationRecordModel>> fetchExpirationRecordsSince(
    DateTime? since,
  ) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('expiration_records', since);
    return rows.map((m) => ExpirationRecordModel.fromMap(m)).toList();
  }

  Future<List<AlertConfigModel>> fetchAlertConfigsSince(DateTime? since) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('alert_configurations', since);
    return rows.map((m) => AlertConfigModel.fromMap(m)).toList();
  }

  Future<List<Map<String, dynamic>>> fetchAppConfigsSince(
    DateTime? since,
  ) async {
    if (!isConfigured) return [];
    return _fetchAll('app_configurations', since);
  }

  Future<List<NotificationSettingsModel>> fetchNotificationSettingsSince(
    DateTime? since,
  ) async {
    if (!isConfigured) return [];
    final rows = await _fetchAll('notification_settings', since);
    return rows.map((m) => NotificationSettingsModel.fromMap(m)).toList();
  }
}

Map<String, dynamic> sanitizePayloadForPostgres(
  String table,
  Map<String, dynamic> raw, {
  String? companyId,
}) {
  final clean = Map<String, dynamic>.from(raw);
  clean.removeWhere((key, _) {
    if (key == 'synced_at') return true;
    if (table == 'users') {
      return const {
        'password_hash',
        'session_token_hash',
        'session_expires_at',
        'password_changed_locally',
      }.contains(key);
    }
    return false;
  });

  for (final key in [
    'is_active',
    'is_approximate_qty',
    'push_enabled',
    'daily_digest',
    'notify_on_critical',
    'notify_on_warning',
  ]) {
    if (clean.containsKey(key)) {
      clean[key] = clean[key] == 1 || clean[key] == true;
    }
  }
  if (companyId != null &&
      (table == 'products' || table == 'expiration_records')) {
    final existingCompanyId = clean['company_id'];
    if (existingCompanyId != null && existingCompanyId != companyId) {
      throw StateError('O item está vinculado a outra empresa.');
    }
    clean['company_id'] = companyId;
  }
  return clean;
}
