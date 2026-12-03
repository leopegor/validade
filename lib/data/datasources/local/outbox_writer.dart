import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'app_database.dart';
import 'sync_queue_local_datasource.dart';
import '../../../core/network/network_info.dart';
import '../../models/sync_queue_item_model.dart';
import '../../repositories/sync_repository_impl.dart';

class OutboxWriter {
  final AppDatabase _dbManager;
  final SyncQueueLocalDataSource _queueDataSource;
  final SyncRepositoryImpl? _syncRepository;
  final NetworkInfo _networkInfo;

  OutboxWriter({
    AppDatabase? dbManager,
    SyncQueueLocalDataSource? queueDataSource,
    this._syncRepository,
    NetworkInfo? networkInfo,
  }) : _dbManager = dbManager ?? AppDatabase.instance,
       _queueDataSource =
           queueDataSource ?? SyncQueueLocalDataSource(dbManager),
       _networkInfo = networkInfo ?? NetworkInfoImpl();

  Future<T> write<T>({
    required String entityName,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
    required Future<T> Function(DatabaseExecutor executor) action,
  }) async {
    final db = await _dbManager.database;
    final result = await db.transaction((tx) async {
      final value = await action(tx);
      await enqueue(
        tx,
        entityName: entityName,
        entityId: entityId,
        operation: operation,
        payload: payload,
      );
      return value;
    });
    _triggerSync();
    return result;
  }

  Future<List<T>> writeMany<T>({
    required Future<List<T>> Function(DatabaseExecutor executor) action,
    required List<
      ({
        String entityName,
        String entityId,
        String operation,
        Map<String, dynamic> payload,
      })
    >
    events,
  }) async {
    final db = await _dbManager.database;
    final result = await db.transaction((tx) async {
      final values = await action(tx);
      for (final event in events) {
        await enqueue(
          tx,
          entityName: event.entityName,
          entityId: event.entityId,
          operation: event.operation,
          payload: event.payload,
        );
      }
      return values;
    });
    _triggerSync();
    return result;
  }

  Future<void> enqueue(
    DatabaseExecutor executor, {
    required String entityName,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final now = DateTime.now().toUtc();
    await _queueDataSource.enqueueItem(
      SyncQueueItemModel(
        id: const Uuid().v4(),
        entityName: entityName,
        entityId: entityId,
        operation: operation,
        payloadJson: jsonEncode(payload),
        status: 'pending',
        createdAt: now,
        updatedAt: now,
      ),
      executor: executor,
    );
  }

  void _triggerSync() {
    unawaited(() async {
      if (!await _networkInfo.isConnected) return;
      await _syncRepository?.syncNow();
    }());
  }
}
