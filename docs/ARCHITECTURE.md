# Arquitetura do Sistema — Validade Supermercado

Este documento detalha a arquitetura de software, decisões de design, padrões e fluxo de dados do aplicativo móvel de monitoramento de validades para supermercados.

---

## 1. Princípios Fundamentais

1. **Foco Estrito**: O sistema é focado exclusivamente na identificação de produtos, registro de validades por lote/setor, monitoramento de vencimentos e alertas. Não é um ERP, nem PDV, nem controle fiscal de estoque.
2. **Offline-First Absoluto**: O dispositivo funciona de maneira autônoma e completa sem conectividade à internet. Toda leitura, cadastro, edição e consulta grava primeiro no banco local SQLite e enfileira alterações para sincronização posterior.
3. **Integridade de Dados & Não-Destrutividade**: Produtos vencidos nunca são excluídos automaticamente. O registro permanece no histórico até que um operador declare quantidade zero. Sincronizações com erro nunca apagam dados locais.
4. **Agilidade Operacional**: Leitura de código de barras rápida, fluxo contínuo para múltiplos lotes/validades do mesmo produto sem reescanear, e detecção proativa de duplicidades.

---

## 2. Visão Geral da Arquitetura em Camadas

O aplicativo adota os princípios da **Clean Architecture**, dividindo o código em 4 camadas desacopladas:

```
┌─────────────────────────────────────────────────────────┐
│                   Presentation Layer                    │
│   (Screens, Widgets, Riverpod Providers, GoRouter)      │
└────────────────────────────┬────────────────────────────┘
                             │
┌────────────────────────────▼────────────────────────────┐
│                      Domain Layer                       │
│    (Entities, Repository Interfaces, Domain Services)   │
└────────────────────────────▲────────────────────────────┘
                             │
┌────────────────────────────┴────────────────────────────┐
│                       Data Layer                        │
│   (DataSources, Models/DTOs, Repository Implementations)│
│       ├── Local: SQLite (Sqflite) + Migrations          │
│       ├── Remote: Supabase Client (PostgreSQL + RLS)    │
│       └── External: Open Food Facts REST Client         │
└─────────────────────────────────────────────────────────┘
                             │
┌────────────────────────────┴────────────────────────────┐
│                       Core Layer                        │
│   (Constants, Theme, Errors/Failures, Date Utils, Net)  │
└─────────────────────────────────────────────────────────┘
```

### 2.1. Camada de Domínio (`lib/domain/`)
- **Entities**: Objetos puros em Dart (`User`, `Product`, `Sector`, `ExpirationRecord`, `AlertConfiguration`, `NotificationSettings`). Não possuem dependências de frameworks ou pacotes externos.
- **Repositories (Interfaces)**: Contratos abstratos (`AuthRepository`, `ProductRepository`, `ExpirationRepository`, `SectorRepository`, `SyncRepository`, `ConfigRepository`).
- **Domain Services**: Regras de negócio centralizadas:
  - `ExpirationCalculatorService`: Cálculo de dias até o vencimento, mapeamento para níveis de urgência (`normal`, `near`, `warning`, `critical`, `expired`) baseados nas configurações ativas.
  - `DuplicateDetectionService`: Detecção de registros coincidentes (mesmo produto, setor, validade e lote).
  - `NotificationService`: Agendamento de alertas locais e in-app respeitando frequência e limites.

### 2.2. Camada de Dados (`lib/data/`)
- **DataSources**:
  - `Local`: `AppDatabase` gerencia o SQLite com controle formal de migrations sequenciais versionadas. DataSources locais executam consultas parametrizadas e transações atômicas.
  - `Remote`: `SupabaseSyncDataSource` interage com o backend Supabase (PostgreSQL) usando autenticação JWT e chamadas PostgREST.
  - `External`: `OscbrGtinApi` consulta a base nacional brasileira primeiro e `OpenFoodFactsApi` atua como fallback internacional, ambos com timeouts e tratamento de falhas.
- **Models / DTOs**: Serialização e desserialização (`toMap`, `fromMap`, `toJson`, `fromJson`) garantindo tipagem forte entre o banco e o domínio.
- **Repository Implementations**: Orquestram consultas locais prioritárias e adicionam eventos na fila de sincronização (`sync_queue`).

### 2.3. Camada de Apresentação (`lib/presentation/`)
- **State Management**: **Flutter Riverpod** (v2.x / v3.x). Provedores imutáveis, reativos e facilmente testáveis via `ProviderContainer` e `overrideWithValue`.
- **Navigation**: **GoRouter** com suporte a rotas declarativas e `redirect` guard para proteção de rotas restritas a administradores (`/admin/*`) e redirecionamento de usuários deslogados.
- **UI Components**: Componentes ergonômicos desenhados para uso com uma mão em corredores de supermercado (botões com touch target de 48dp+, cards de alto contraste, indicação visual com texto + ícone + cor para daltonismo).

### 2.4. Camada Core (`lib/core/`)
- Utilitários reutilizáveis de data (padrão DD/MM/AAAA brasileiro via `intl`), constantes, mapeamento de unidades de medida (UN, KG, G, L, ML, PCT, CX, FD), exceções e falhas de domínio.

---

## 3. Decisão Técnica: Banco de Dados Local

Optou-se pelo uso de **SQLite através de `sqflite` com Migrations Versionadas**, ao invés de Drift com `sqlite3_flutter_libs`:
1. **Estabilidade e Ciclo de Vida**: No ecossistema atual do Flutter, `sqlite3_flutter_libs` entrou em estado `eol` (end of life), enquanto `sqflite` utiliza a implementação nativa de SQLite do Android, garantindo máxima performance e suporte contínuo.
2. **Controle Rigoroso de Migrações**: Migrações Dart versionadas (`migration_v1.dart`, `migration_v2.dart`, orquestradas por `schema_migrations.dart`) executadas incrementalmente no evento `onUpgrade`, sem risco de perda de dados locais.
3. **Testabilidade Rápida**: Ausência de dependência de `build_runner` elimina atrasos de compilação contínua e conflitos de código gerado em branches de desenvolvimento.
4. **Isolamento de Domínio**: As entidades de domínio permanecem puras e desacopladas dos geradores de código.

---

## 4. Backend Central e Sincronização

- **Backend**: Supabase (PostgreSQL 15+).
- **Segurança**: Row Level Security (RLS) habilitado em todas as tabelas. As permissões são validadas no PostgreSQL via `auth.uid()` e funções `SECURITY DEFINER` `public.is_active_user()` / `public.is_admin()`, que consultam `public.users`.
- **Sincronização com Outbox Pattern**:
  1. Toda mutação grava no SQLite e enfileira um evento atômico em `sync_queue`; eventos da mesma entidade são coalescidos (`UNIQUE(entity_name, entity_id)`).
  2. `syncNow()` é single-flight, observa conectividade, usa timer periódico e aplica backoff exponencial com jitter em falhas.
  3. O push sanitiza campos locais (hash de senha, token de sessão, `synced_at`) e usa LWW condicional por `updated_at`.
  4. O pull é incremental por cursor e ignora entidades com eventos locais pendentes; exclusões de validade são UPDATE `status='deleted'`, enquanto produtos usam DELETE remoto.
  5. IDs UUID estáveis mantêm a operação idempotente.

---

## 5. Permissões e Segurança (RBAC)

O sistema possui dois perfis:
- **Administrador**:
  - Acesso irrestrito a configurações, gerenciamento de funcionários, setores, regras de alerta e indicadores gerais.
  - Pode editar ou excluir registros de qualquer usuário.
- **Funcionário**:
  - Pode escanear, pesquisar, cadastrar produtos e registrar validades.
  - Pode editar ou excluir **exclusivamente os seus próprios registros**.
  - Pode ajustar quantidades para zero em produtos vencidos durante vistorias.
  - Não tem acesso às rotas ou comandos administrativos.
- **Validação Dupla**: O bloqueio ocorre tanto na UI (GoRouter guard e widgets condicionais) quanto no banco remoto através das políticas RLS do PostgreSQL.
