import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/network/network_info.dart';
import '../../data/datasources/local/app_database.dart';
import '../../data/datasources/local/auth_local_datasource.dart';
import '../../data/datasources/local/config_local_datasource.dart';
import '../../data/datasources/local/expiration_local_datasource.dart';
import '../../data/datasources/local/outbox_writer.dart';
import '../../data/datasources/local/product_local_datasource.dart';
import '../../data/datasources/local/sector_local_datasource.dart';
import '../../data/datasources/local/sync_queue_local_datasource.dart';
import '../../data/datasources/remote/open_food_facts_api.dart';
import '../../data/datasources/remote/oscbr_gtin_api.dart';
import '../../data/datasources/remote/supabase_auth_datasource.dart';
import '../../data/datasources/remote/supabase_sync_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/config_repository_impl.dart';
import '../../data/repositories/expiration_repository_impl.dart';
import '../../data/repositories/product_repository_impl.dart';
import '../../data/repositories/sector_repository_impl.dart';
import '../../data/repositories/sync_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/config_repository.dart';
import '../../domain/repositories/expiration_repository.dart';
import '../../domain/repositories/product_repository.dart';
import '../../domain/repositories/sector_repository.dart';
import '../../domain/services/notification_service.dart';

// Database & Network
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => AppDatabase.instance,
);
final networkInfoProvider = Provider<NetworkInfo>((ref) => NetworkInfoImpl());
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService.instance,
);

SupabaseClient? _supabaseClientOrNull() {
  const url = String.fromEnvironment('SUPABASE_URL');
  const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || anonKey.isEmpty) return null;
  return Supabase.instance.client;
}

// Remote Data Sources
final oscbrGtinApiProvider = Provider<OscbrGtinApi>((ref) => OscbrGtinApi());
final openFoodFactsApiProvider = Provider<OpenFoodFactsApi>(
  (ref) => OpenFoodFactsApi(),
);
final supabaseSyncDataSourceProvider = Provider<SupabaseSyncDataSource>(
  (ref) => SupabaseSyncDataSource(_supabaseClientOrNull()),
);
final supabaseAuthDataSourceProvider = Provider<SupabaseAuthDataSource>(
  (ref) => SupabaseAuthDataSource(_supabaseClientOrNull()),
);

// Local Data Sources
final authLocalDataSourceProvider = Provider<AuthLocalDataSource>((ref) {
  return AuthLocalDataSource(dbManager: ref.watch(appDatabaseProvider));
});

final sectorLocalDataSourceProvider = Provider<SectorLocalDataSource>((ref) {
  return SectorLocalDataSource(ref.watch(appDatabaseProvider));
});

final productLocalDataSourceProvider = Provider<ProductLocalDataSource>((ref) {
  return ProductLocalDataSource(ref.watch(appDatabaseProvider));
});

final expirationLocalDataSourceProvider = Provider<ExpirationLocalDataSource>((
  ref,
) {
  return ExpirationLocalDataSource(ref.watch(appDatabaseProvider));
});

final configLocalDataSourceProvider = Provider<ConfigLocalDataSource>((ref) {
  return ConfigLocalDataSource(ref.watch(appDatabaseProvider));
});

final syncQueueLocalDataSourceProvider = Provider<SyncQueueLocalDataSource>((
  ref,
) {
  return SyncQueueLocalDataSource(ref.watch(appDatabaseProvider));
});

final outboxWriterProvider = Provider<OutboxWriter>((ref) {
  return OutboxWriter(
    dbManager: ref.watch(appDatabaseProvider),
    queueDataSource: ref.watch(syncQueueLocalDataSourceProvider),
    syncRepository: ref.watch(syncRepositoryProvider),
    networkInfo: ref.watch(networkInfoProvider),
  );
});

// Repositories
final syncRepositoryProvider = Provider<SyncRepositoryImpl>((ref) {
  final repo = SyncRepositoryImpl(
    queueDataSource: ref.watch(syncQueueLocalDataSourceProvider),
    supabaseDataSource: ref.watch(supabaseSyncDataSourceProvider),
    networkInfo: ref.watch(networkInfoProvider),
    productLocalDataSource: ref.watch(productLocalDataSourceProvider),
    sectorLocalDataSource: ref.watch(sectorLocalDataSourceProvider),
    expirationLocalDataSource: ref.watch(expirationLocalDataSourceProvider),
    configLocalDataSource: ref.watch(configLocalDataSourceProvider),
    authLocalDataSource: ref.watch(authLocalDataSourceProvider),
    appDatabase: ref.watch(appDatabaseProvider),
  );
  ref.onDispose(() => repo.dispose());
  return repo;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    localDataSource: ref.watch(authLocalDataSourceProvider),
    outboxWriter: ref.watch(outboxWriterProvider),
    networkInfo: ref.watch(networkInfoProvider),
    remoteAuth: ref.watch(supabaseAuthDataSourceProvider),
  );
});

final sectorRepositoryProvider = Provider<SectorRepository>((ref) {
  return SectorRepositoryImpl(
    localDataSource: ref.watch(sectorLocalDataSourceProvider),
    outboxWriter: ref.watch(outboxWriterProvider),
  );
});

final productRepositoryProvider = Provider<ProductRepository>((ref) {
  return ProductRepositoryImpl(
    localDataSource: ref.watch(productLocalDataSourceProvider),
    oscbrGtinApi: ref.watch(oscbrGtinApiProvider),
    openFoodFactsApi: ref.watch(openFoodFactsApiProvider),
    outboxWriter: ref.watch(outboxWriterProvider),
  );
});

final expirationRepositoryProvider = Provider<ExpirationRepository>((ref) {
  return ExpirationRepositoryImpl(
    localDataSource: ref.watch(expirationLocalDataSourceProvider),
    configLocalDataSource: ref.watch(configLocalDataSourceProvider),
    outboxWriter: ref.watch(outboxWriterProvider),
  );
});

final configRepositoryProvider = Provider<ConfigRepository>((ref) {
  return ConfigRepositoryImpl(
    localDataSource: ref.watch(configLocalDataSourceProvider),
    outboxWriter: ref.watch(outboxWriterProvider),
  );
});
