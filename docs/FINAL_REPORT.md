# Relatório Final — Validade Supermercado

## Escopo

Implementação autônoma do aplicativo Flutter Android de monitoramento de validades, mantendo o limite funcional: controle de validade/lotes/quantidades aproximadas e alertas. Não há PDV, estoque completo, ERP ou vendas.

## Entregas por área

| Área | Resultado | Código principal |
|---|---|---|
| Auth local | Bootstrap do primeiro admin, PBKDF2-HMAC-SHA256 com 210000 iterações e salt de 16 bytes, sessão com token de 12h armazenado por hash | `lib/core/security/password_hasher.dart`, `lib/data/datasources/local/auth_local_datasource.dart`, `lib/data/repositories/auth_repository_impl.dart` |
| Auth remota | Supabase Auth opcional; criação online reusa o `auth.users.id` retornado; restaura sessão anterior após `signUp`; falha remota não invalida a sessão local offline | `lib/data/datasources/remote/supabase_auth_datasource.dart` |
| RBAC | `AccessGuard` no domínio, guards no GoRouter e RLS no PostgreSQL via `auth.uid()` + funções `SECURITY DEFINER` | `lib/domain/services/access_guard.dart`, `lib/presentation/routing/app_router.dart`, `supabase/migrations/20261119010000_sync_hardening.sql` |
| Banco local | Migration v2 com sessão, fila com backoff, `notification_events`, `app_configurations`, dedupe da fila e limpeza segura de usuários demo | `lib/data/datasources/local/migrations/migration_v2.dart` |
| Outbox/sync | Escrita atômica, coalescência, single-flight, backoff com jitter, LWW condicional, sanitização de payloads, cursor incremental que avança só com registros aplicados | `lib/data/datasources/local/outbox_writer.dart`, `lib/data/repositories/sync_repository_impl.dart`, `lib/data/datasources/remote/supabase_sync_datasource.dart` |
| Fluxo de validade | Captura manual de foto do código de barras, OCR manual da data na embalagem, revisão de produto externo; lote opcional; quantidade aproximada; múltiplas datas salvas atomicamente; duplicidade soma só após confirmação | `lib/presentation/screens/scanner/scanner_screen.dart`, `lib/presentation/screens/scanner/expiration_ocr_screen.dart`, `lib/core/utils/expiration_date_ocr_parser.dart`, `lib/presentation/widgets/manual_camera_capture_view.dart`, `lib/presentation/screens/expiration/batch_expiration_register_screen.dart` |
| Edição/baixa | Edição e soft delete restritos a owner/admin; zerar quantidade apenas em lotes vencidos; admin controla catálogo e regras | `lib/presentation/screens/product/product_detail_screen.dart`, `lib/presentation/providers/expiration_provider.dart` |
| Notificações | Agendamento local com `zonedSchedule` nos modos `band_entry`, `daily` e `digest`; dedupe por `notification_events`; reagendamento em login/logout, mutações, settings e sync | `lib/domain/services/notification_service.dart`, `lib/data/services/notification_scheduler_service.dart`, `lib/data/datasources/local/notification_local_datasource.dart` |
| Testes | 46 testes unitários cobrindo hashing, RBAC, papéis, serialização, sanitização, duplicidade, cálculo de urgência, IDs estáveis, APIs externas e parser de data OCR | `test/unit/` |

## Comandos executados

```bash
flutter pub get                 # EXIT 0
dart format lib test            # EXIT 0 — 115 arquivos formatados
flutter analyze --no-pub        # EXIT 0 — No issues found
flutter test                    # EXIT 0 — 46 testes aprovados
flutter build apk --debug       # EXIT 0 — build/app/outputs/flutter-apk/app-debug.apk
flutter run -d linux            # iniciado sem exceções; encerrado por timeout após validação
```

## Migrações Supabase

Aplicar em ordem:

1. `supabase/migrations/20261119000000_initial_schema.sql`
2. `supabase/migrations/20261119010000_sync_hardening.sql`
3. `supabase/migrations/20261123000000_product_delete.sql`

O segundo arquivo adiciona triggers `updated_at`, índices, tabela `app_configurations`, políticas RLS restritivas e auxiliares `public.is_active_user()` / `public.is_admin()`. O terceiro adiciona a política `DELETE` de produtos restrita a administradores.

## Segurança

- Senha: `pbkdf2-sha256$210000$<base64 salt>$<base64 digest>`, salt aleatório de 16 bytes, digest de 32 bytes.
- Sessão local: dois UUIDs concatenados; apenas SHA-256 do token é persistido; expiração de 12h.
- Campos locais sensíveis são removidos antes de qualquer push: `password_hash`, `session_token_hash`, `session_expires_at`, `password_changed_locally` e `synced_at`.
- Autorização validada três vezes: UI/GoRouter, repositórios (`AccessGuard`) e RLS no Supabase.

## Sincronização

- Uma mutação local gera dado + evento na mesma transação; eventos repetidos para a mesma entidade são coalescidos.
- Push com LWW condicional e retry/backoff; pull incremental protege entidades com eventos locais pendentes.
- Cursor avança somente quando o registro remoto foi efetivamente aplicado, evitando perda por linhas ignoradas.
- Exclusão de registros de validade é UPDATE `status='deleted'`; o pull não replica deletes remotos. Exclusão de produto é `DELETE` administrativo com cascata local/remota.
- A UI exibe estado offline/syncing/pending/error e contagem da fila; admin pode forçar sync, retry por item e reiniciar cursor.
- Navegação inferior é persistente em todas as telas via `AppBottomNavigationBar`; ações próprias de formulários ficam acima da barra.
- No cadastro de produto, categoria vem dos setores pré-cadastrados e define o setor principal; conteúdo é informado como quantidade ao lado da unidade e normalizado para `12 UN`. Valores legados `g`/`L` são preservados quando não editados. GTIN consulta base local → OSCBR (base nacional, credenciais via `--dart-define`) → Open Food Facts (fallback) e preenche nome, marca, categoria e conteúdo vazios, com busca manual e aviso em caso de falha.

## Riscos e limitações conhecidas

- Backend Supabase não foi executado neste ambiente (sem URL/anon key); políticas RLS e FK foram revisadas estaticamente, não em instância real.
- Datasources remotos passam a receber o `SupabaseClient` explicitamente; sem `--dart-define`, `isConfigured` é `false` e o app opera offline sem tocar em `Supabase.instance`.
- Usuários criados apenas localmente antes de configurar o Supabase podem ter ID UUID incompatível com a FK `public.users.id -> auth.users(id)`. Quando online no momento da criação, o ID retornado pelo `signUp` é reutilizado.
- Execução em dispositivo/emulador não foi realizada neste ambiente; APK debug gerado com sucesso.
- `notification_events` é local; o agendamento usa fuso fixo `America/Sao_Paulo`.
- A redefinição de senha por e-mail depende de Supabase configurado e online; offline, o admin gera senha temporária local.
- `flutter_local_notifications` está fixado em `22.3.1` para manter compatibilidade com Android SDK 36; o app habilita core library desugaring em `android/app/build.gradle.kts`.
- No desktop, `lib/core/database/database_factory_io.dart` inicializa `sqflite_common_ffi`; em Android/iOS a factory nativa permanece inalterada.
- Notificações locais são no-op fora de Android/iOS; o fuso continua `America/Sao_Paulo` quando ativo.
- Mudanças extensas em `lib/`, `android/`, docs e novos arquivos SQL/testes permanecem não commitadas, conforme solicitação de não realizar commits.
