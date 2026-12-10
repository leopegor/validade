import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/database/database_factory.dart';
import 'core/security/branch_login.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/local/app_database.dart';
import 'domain/services/notification_service.dart';
import 'presentation/providers/app_providers.dart';
import 'presentation/providers/notification_provider.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/routing/app_router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDatabaseFactory();

  // 1. Inicializa o banco de dados SQLite local com Migrations
  if (branchLoginEnabled) await AppDatabase.instance.restoreSelectedDatabase();
  if (!branchLoginEnabled) await AppDatabase.instance.database;

  // 2. Inicializa o serviço de notificações locais do Android
  await NotificationService.instance.initialize();

  const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://xeayrssxpuynlksdmyay.supabase.co',
  );
  const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: 'sb_publishable_NsE3TIFFaaCCw8CAAHPrDw_rIiSbJ1S',
    ),
  );

  SupabaseClient? supabaseClient;
  if (supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty) {
    try {
      final supabase = await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );
      supabaseClient = supabase.client;
    } catch (_) {
      // Falha na inicialização do Supabase não bloqueia a operação offline do app
    }
  }

  runApp(
    ProviderScope(
      overrides: [supabaseClientProvider.overrideWithValue(supabaseClient)],
      child: const SupermarketExpiryApp(),
    ),
  );
}

class SupermarketExpiryApp extends ConsumerWidget {
  const SupermarketExpiryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateProvider, (_, next) {
      if (!next.isLoading &&
          next.asData?.value?.isMaster != true &&
          (!branchLoginEnabled || next.asData?.value != null)) {
        ref.read(notificationRescheduleProvider).rescheduleAll();
      }
    });
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'Validade Supermercado',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      routerConfig: router,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('pt', 'BR')],
    );
  }
}
