import '../entities/sector.dart';

abstract class SectorRepository {
  Future<List<Sector>> getSectors({bool includeInactive = false});
  Future<Sector?> getSectorById(String id);
  Future<Sector> saveSector(Sector sector);
  Future<void> setSectorActiveStatus(String sectorId, bool isActive);
}
