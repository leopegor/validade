import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/sector.dart';
import 'app_providers.dart';

final sectorsProvider = FutureProvider.autoDispose<List<Sector>>((ref) async {
  final repo = ref.watch(sectorRepositoryProvider);
  return await repo.getSectors(includeInactive: false);
});

final allSectorsAdminProvider = FutureProvider.autoDispose<List<Sector>>((
  ref,
) async {
  final repo = ref.watch(sectorRepositoryProvider);
  return await repo.getSectors(includeInactive: true);
});

final sectorActionsProvider = Provider<SectorActions>((ref) {
  return SectorActions(ref);
});

class SectorActions {
  final Ref _ref;
  SectorActions(this._ref);

  Future<Sector> saveSector(Sector sector) async {
    final repo = _ref.read(sectorRepositoryProvider);
    final saved = await repo.saveSector(sector);
    _ref.invalidate(sectorsProvider);
    _ref.invalidate(allSectorsAdminProvider);
    return saved;
  }

  Future<void> toggleStatus(String sectorId, bool isActive) async {
    final repo = _ref.read(sectorRepositoryProvider);
    await repo.setSectorActiveStatus(sectorId, isActive);
    _ref.invalidate(sectorsProvider);
    _ref.invalidate(allSectorsAdminProvider);
  }
}
