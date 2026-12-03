import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/database/database_factory.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/local/app_database.dart';
import 'domain/services/notification_service.dart';
import 'presentation/providers/notification_provider.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/routing/app_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDatabaseFactory();

  // 1. Inicializa o banco de dados SQLite local com Migrations
  await AppDatabase.instance.database;

  // 2. Inicializa o serviço de notificações locais do Android
  await NotificationService.instance.initialize();

  // 3. Inicializa Supabase opcionalmente caso as variáveis de ambiente tenham sido passadas
  const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        // ignore: deprecated_member_use
        anonKey: supabaseAnonKey,
      );
    } catch (_) {
      // Falha na inicialização do Supabase não bloqueia a operação offline do app
    }
  }

  runApp(const ProviderScope(child: SupermarketExpiryApp()));
}

class SupermarketExpiryApp extends ConsumerWidget {
  const SupermarketExpiryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(authStateProvider, (_, next) {
      if (!next.isLoading) {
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
