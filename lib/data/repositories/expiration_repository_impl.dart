import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/expiration_record.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/expiration_repository.dart';
import '../../domain/services/access_guard.dart';
import '../../domain/services/expiration_calculator_service.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/config_local_datasource.dart';
import '../datasources/local/expiration_local_datasource.dart';
import '../datasources/local/outbox_writer.dart';
import '../models/expiration_record_model.dart';

class ExpirationRepositoryImpl implements ExpirationRepository {
  final ExpirationLocalDataSource _localDataSource;
  final ConfigLocalDataSource _configLocalDataSource;
  final OutboxWriter _outboxWriter;
  final Future<User?> Function() _currentUser;

  ExpirationRepositoryImpl({
    ExpirationLocalDataSource? localDataSource,
    ConfigLocalDataSource? configLocalDataSource,
    OutboxWriter? outboxWriter,
    Future<User?> Function()? currentUser,
  }) : _localDataSource = localDataSource ?? ExpirationLocalDataSource(),
       _configLocalDataSource =
           configLocalDataSource ?? ConfigLocalDataSource(),
       _outboxWriter = outboxWriter ?? OutboxWriter(),
       _currentUser =
           currentUser ?? (() async => AuthLocalDataSource().getCurrentUser());

  Future<AccessGuard> get _guard async => AccessGuard(await _currentUser());

  @override
  Future<List<ExpirationRecord>> getRecords({
    String? sectorId,
    String? productId,
    String? userId,
    bool includeClosed = false,
  }) async {
    final rawRecords = await _localDataSource.getRecords(
      sectorId: sectorId,
      productId: productId,
      userId: userId,
      includeClosed: includeClosed,
    );
    return _enrich(rawRecords);
  }

  @override
  Future<List<ExpirationRecord>> getExpiredRecords({String? sectorId}) async {
    final rawRecords = await _localDataSource.getExpiredRecords(
      sectorId: sectorId,
    );
    return _enrich(rawRecords);
  }

  @override
  Future<ExpirationRecord?> getRecordById(String id) async {
    final raw = await _localDataSource.getRecordById(id);
    if (raw == null) return null;
    return ExpirationCalculatorService.enrich(
      raw,
      await _configLocalDataSource.getAlertConfigurations(),
    );
  }

  @override
  Future<ExpirationRecord?> findDuplicate({
    required String productId,
    required String sectorId,
    required String? batchNumber,
    required DateTime expirationDate,
  }) async {
    return _localDataSource.findDuplicate(
      productId: productId,
      sectorId: sectorId,
      batchNumber: batchNumber,
      expirationDate: expirationDate,
    );
  }

  @override
  Future<ExpirationRecord> saveRecord(ExpirationRecord record) async {
    final guard = await _guard;
    guard.requireAuthenticated();
    guard.requireOwnerOrAdmin(record.userId);
    final model = _buildModel(record);
    return _outboxWriter
        .write(
          entityName: 'expiration_records',
          entityId: model.id,
          operation: 'INSERT',
          payload: model.toMap(),
          action: (tx) => _localDataSource.saveRecord(model, executor: tx),
        )
        .then(
          (saved) async => ExpirationCalculatorService.enrich(
            saved,
            await _configLocalDataSource.getAlertConfigurations(),
          ),
        );
  }

  @override
  Future<List<ExpirationRecord>> saveMultipleRecords(
    List<ExpirationRecord> records,
  ) async {
    if (records.isEmpty) return [];
    final guard = await _guard;
    guard.requireAuthenticated();
    for (final record in records) {
      guard.requireOwnerOrAdmin(record.userId);
    }

    final models = records.map(_buildModel).toList();
    final existingIds = <String>{};
    for (final model in models) {
      final existing = await _localDataSource.getRecordById(model.id);
      if (existing != null) {
        guard.requireOwnerOrAdmin(existing.userId);
        existingIds.add(model.id);
      }
    }
    final saved = await _outboxWriter.writeMany(
      action: (tx) =>
          _localDataSource.saveMultipleRecords(models, executor: tx),
      events: [
        for (final model in models)
          (
            entityName: 'expiration_records',
            entityId: model.id,
            operation: existingIds.contains(model.id) ? 'UPDATE' : 'INSERT',
            payload: model.toMap(),
          ),
      ],
    );
    return _enrich(saved);
  }

  @override
  Future<ExpirationRecord> updateRecord(ExpirationRecord record) async {
    final guard = await _guard;
    final existing = await _localDataSource.getRecordById(record.id);
    if (existing == null) {
      throw const NotFoundFailure('Registro de validade não encontrado.');
    }
    guard.requireOwnerOrAdmin(existing.userId);
    guard.requireOwnerOrAdmin(record.userId);
    final model = _buildModel(record, createdAt: existing.createdAt);
    return _outboxWriter
        .write(
          entityName: 'expiration_records',
          entityId: model.id,
          operation: 'UPDATE',
          payload: model.toMap(),
          action: (tx) async {
            await _localDataSource.updateRecord(model, executor: tx);
            return model;
          },
        )
        .then(
          (saved) async => ExpirationCalculatorService.enrich(
            saved,
            await _configLocalDataSource.getAlertConfigurations(),
          ),
        );
  }

  @override
  Future<void> updateRecordQuantity(String recordId, double newQuantity) async {
    if (!newQuantity.isFinite || newQuantity < 0) {
      throw const ValidationFailure(
        'Informe uma quantidade válida, maior ou igual a zero.',
      );
    }
    final guard = await _guard;
    final existing = await _localDataSource.getRecordById(recordId);
    if (existing == null) {
      throw const NotFoundFailure('Registro de validade não encontrado.');
    }
    guard.requireOwnerOrAdmin(existing.userId);

    final now = DateTime.now().toUtc();
    await _outboxWriter.write(
      entityName: 'expiration_records',
      entityId: recordId,
      operation: 'UPDATE',
      payload: {
        'id': recordId,
        'quantity': newQuantity,
        'status': newQuantity <= 0 ? 'closed' : 'active',
        'updated_at': now.toIso8601String(),
      },
      action: (tx) => _localDataSource.updateRecordQuantity(
        recordId,
        newQuantity,
        executor: tx,
      ),
    );
  }

  @override
  Future<void> deleteRecord(
    String recordId, {
    required String requestedByUserId,
    required bool isAdmin,
  }) async {
    final guard = await _guard;
    final existing = await _localDataSource.getRecordById(recordId);
    if (existing == null) {
      throw const NotFoundFailure('Registro de validade não encontrado.');
    }
    guard.requireOwnerOrAdmin(existing.userId);

    final now = DateTime.now().toUtc();
    await _outboxWriter.write(
      entityName: 'expiration_records',
      entityId: recordId,
      operation: 'UPDATE',
      payload: {
        'id': recordId,
        'status': 'deleted',
        'updated_at': now.toIso8601String(),
      },
      action: (tx) => _localDataSource.softDeleteRecord(recordId, executor: tx),
    );
  }

  ExpirationRecordModel _buildModel(
    ExpirationRecord record, {
    DateTime? createdAt,
  }) {
    _validateRecord(record);
    return ExpirationRecordModel(
      id: record.id.isEmpty ? const Uuid().v4() : record.id,
      productId: record.productId,
      sectorId: record.sectorId,
      userId: record.userId,
      batchNumber: record.batchNumber?.trim().isEmpty ?? true
          ? null
          : record.batchNumber!.trim(),
      quantity: record.quantity,
      isApproximateQty: record.isApproximateQty,
      expirationDate: record.expirationDate,
      status: record.quantity > 0 ? 'active' : 'closed',
      notes: record.notes?.trim(),
      photoWebpBase64: record.photoWebpBase64,
      createdAt: createdAt ?? record.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Future<List<ExpirationRecord>> _enrich(
    List<ExpirationRecordModel> records,
  ) async {
    final configs = await _configLocalDataSource.getAlertConfigurations();
    return records
        .map((r) => ExpirationCalculatorService.enrich(r, configs))
        .toList();
  }

  void _validateRecord(ExpirationRecord record) {
    if (record.productId.trim().isEmpty) {
      throw const ValidationFailure('O produto deve ser informado.');
    }
    if (record.sectorId.trim().isEmpty) {
      throw const ValidationFailure('O setor físico do produto é obrigatório.');
    }
    if (record.userId.trim().isEmpty) {
      throw const ValidationFailure(
        'O funcionário responsável deve ser identificado.',
      );
    }
    if (!record.quantity.isFinite || record.quantity < 0) {
      throw const ValidationFailure(
        'Informe uma quantidade válida, maior ou igual a zero.',
      );
    }
    if (record.expirationDate.isBefore(DateTime(2000))) {
      throw const ValidationFailure('Informe uma data de validade válida.');
    }
  }
}
