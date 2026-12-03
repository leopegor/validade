import 'package:uuid/uuid.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/sector.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/sector_repository.dart';
import '../../domain/services/access_guard.dart';
import '../datasources/local/auth_local_datasource.dart';
import '../datasources/local/outbox_writer.dart';
import '../datasources/local/sector_local_datasource.dart';
import '../models/sector_model.dart';

class SectorRepositoryImpl implements SectorRepository {
  final SectorLocalDataSource _localDataSource;
  final OutboxWriter _outboxWriter;
  final Future<User?> Function() _currentUser;

  SectorRepositoryImpl({
    SectorLocalDataSource? localDataSource,
    OutboxWriter? outboxWriter,
    Future<User?> Function()? currentUser,
  }) : _localDataSource = localDataSource ?? SectorLocalDataSource(),
       _outboxWriter = outboxWriter ?? OutboxWriter(),
       _currentUser =
           currentUser ?? (() async => AuthLocalDataSource().getCurrentUser());

  @override
  Future<List<Sector>> getSectors({bool includeInactive = false}) =>
      _localDataSource.getSectors(includeInactive: includeInactive);

  @override
  Future<Sector?> getSectorById(String id) =>
      _localDataSource.getSectorById(id);

  @override
  Future<Sector> saveSector(Sector sector) async {
    AccessGuard(await _currentUser()).requireAdmin();
    if (sector.name.trim().isEmpty) {
      throw const ValidationFailure('O nome do setor é obrigatório.');
    }

    final id = sector.id.isEmpty ? const Uuid().v4() : sector.id;
    final now = DateTime.now().toUtc();
    final model = SectorModel(
      id: id,
      name: sector.name.trim(),
      description: sector.description?.trim(),
      displayOrder: sector.displayOrder,
      isActive: sector.isActive,
      createdAt: sector.createdAt,
      updatedAt: now,
    );

    return _outboxWriter.write(
      entityName: 'sectors',
      entityId: model.id,
      operation: 'INSERT',
      payload: model.toMap(),
      action: (tx) => _localDataSource.saveSector(model, executor: tx),
    );
  }

  @override
  Future<void> setSectorActiveStatus(String sectorId, bool isActive) async {
    AccessGuard(await _currentUser()).requireAdmin();
    final now = DateTime.now().toUtc();
    await _outboxWriter.write(
      entityName: 'sectors',
      entityId: sectorId,
      operation: 'UPDATE',
      payload: {
        'id': sectorId,
        'is_active': isActive ? 1 : 0,
        'updated_at': now.toIso8601String(),
      },
      action: (tx) => _localDataSource.setSectorActiveStatus(
        sectorId,
        isActive,
        executor: tx,
      ),
    );
  }
}
