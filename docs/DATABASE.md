# Modelagem de Banco de Dados — SQLite Local e Supabase PostgreSQL

Este documento especifica a estrutura do banco de dados relacional, tabelas, campos, chaves primárias e estrangeiras, índices e a política de versionamento por migrations.

---

## 1. Estratégia de Identificação e Padrões

- **Identificadores**: Todas as entidades utilizam **UUID v4** gerado no cliente como chave primária (`id TEXT PRIMARY KEY` no SQLite, `UUID PRIMARY KEY` no PostgreSQL). Isso viabiliza a criação offline sem risco de colisão de ID numérico sequencial.
- **Datas e Horários**: Armazenados em formato **ISO-8601 UTC** (`YYYY-MM-DDTHH:MM:SS.SSSZ`).
- **Data de Validade**: Armazenada como string de data (`YYYY-MM-DD`).
- **Nomenclatura**: Nomes de tabelas e colunas em inglês no padrão `snake_case` para consistência universal no SQLite e PostgreSQL.

---

## 2. Diagrama de Relacionamentos (ERD)

```mermaid
erDiagram
    USERS ||--o{ EXPIRATION_RECORDS : "creates"
    USERS ||--o| NOTIFICATION_SETTINGS : "has"
    SECTORS ||--o{ PRODUCTS : "primary sector"
    SECTORS ||--o{ EXPIRATION_RECORDS : "located in"
    PRODUCTS ||--o{ EXPIRATION_RECORDS : "contains"
    
    USERS {
        string id PK
        string email
        string full_name
        string role
        string password_hash
        boolean is_active
        string created_at
        string updated_at
    }

    SECTORS {
        string id PK
        string name
        string description
        int display_order
        boolean is_active
        string created_at
        string updated_at
    }

    PRODUCTS {
        string id PK
        string gtin UK
        string name
        string brand
        string category
        string description
        string unit
        string net_content
        string primary_sector_id FK
        boolean is_active
        string source
        string created_at
        string updated_at
    }

    EXPIRATION_RECORDS {
        string id PK
        string product_id FK
        string sector_id FK
        string user_id FK
        string batch_number
        real quantity
        boolean is_approximate_qty
        string expiration_date
        string status
        string notes
        string created_at
        string updated_at
        string synced_at
    }

    ALERT_CONFIGURATIONS {
        string id PK
        string name
        int days_threshold
        string urgency_level
        string color_hex
        boolean is_active
        string created_at
        string updated_at
    }

    NOTIFICATION_SETTINGS {
        string id PK
        string user_id FK
        boolean push_enabled
        boolean daily_digest
        string preferred_hour
        boolean notify_on_critical
        boolean notify_on_warning
        string updated_at
    }

    SYNC_QUEUE {
        string id PK
        string entity_name
        string entity_id
        string operation
        string payload_json
        int retry_count
        string status
        string error_message
        string created_at
        string updated_at
    }
```

---

## 3. Especificação das Tabelas

### 3.1. `users`
Armazena os operadores do sistema (administradores e funcionários).

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `email` | TEXT | TEXT | UNIQUE, NOT NULL | E-mail para autenticação |
| `full_name` | TEXT | TEXT | NOT NULL | Nome completo do usuário |
| `role` | TEXT | TEXT | NOT NULL, CHECK in ('admin', 'employee') | Papel no sistema |
| `password_hash` | TEXT | TEXT | NULLABLE | Hash de autenticação offline |
| `is_active` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | 1 = Ativo, 0 = Inativo |
| `created_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de cadastro |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data da última alteração |

### 3.2. `sectors`
Setores do supermercado (Ex: Laticínios, Mercearia, Hortifrúti, Padaria).

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `name` | TEXT | TEXT | NOT NULL | Nome do setor |
| `description` | TEXT | TEXT | NULLABLE | Descrição ou localização |
| `display_order` | INTEGER | INTEGER | NOT NULL DEFAULT 0 | Ordem de exibição na UI |
| `is_active` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | Soft delete (1 = Ativo, 0 = Desativado) |
| `created_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de criação |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de atualização |

### 3.3. `products`
Base própria de produtos do supermercado.

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `gtin` | TEXT | TEXT | UNIQUE, NOT NULL | Código de barras (EAN-13, EAN-8, UPC) |
| `name` | TEXT | TEXT | NOT NULL | Nome comercial do produto |
| `brand` | TEXT | TEXT | NULLABLE | Marca ou fabricante |
| `category` | TEXT | TEXT | NULLABLE | Categoria mercadológica |
| `description` | TEXT | TEXT | NULLABLE | Detalhes adicionais |
| `unit` | TEXT | TEXT | NOT NULL DEFAULT 'UN' | Unidade (UN, KG, G, L, ML, PCT, CX, FD) |
| `net_content` | TEXT | TEXT | NULLABLE | Conteúdo líquido (Ex: "1L", "500g") |
| `primary_sector_id` | TEXT | UUID | REFERENCES sectors(id) | Setor padrão sugerido |
| `is_active` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | 1 = Ativo, 0 = Desativado |
| `source` | TEXT | TEXT | NOT NULL DEFAULT 'manual' | Origem: 'manual', 'open_food_facts', 'import' |
| `created_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de cadastro |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data da última alteração |

### 3.4. `expiration_records`
Registros individuais de validade vinculados a produtos e lotes.

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `product_id` | TEXT | UUID | NOT NULL REFERENCES products(id) | Produto associado |
| `sector_id` | TEXT | UUID | NOT NULL REFERENCES sectors(id) | Setor físico onde o lote está |
| `user_id` | TEXT | UUID | NOT NULL REFERENCES users(id) | Funcionário que registrou |
| `batch_number` | TEXT | TEXT | NULLABLE | Número do lote (opcional) |
| `quantity` | REAL | NUMERIC(10,2) | NOT NULL | Quantidade monitorada |
| `is_approximate_qty` | INTEGER | BOOLEAN | NOT NULL DEFAULT 0 | 1 = Quantidade aproximada |
| `expiration_date` | TEXT | DATE | NOT NULL | Data de validade (YYYY-MM-DD) |
| `status` | TEXT | TEXT | NOT NULL DEFAULT 'active' | 'active', 'closed' (quando qty = 0) |
| `notes` | TEXT | TEXT | NULLABLE | Observações adicionais |
| `created_at` | TEXT | TIMESTAMPTZ | NOT NULL | Timestamp de criação |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Timestamp de atualização |
| `synced_at` | TEXT | TIMESTAMPTZ | NULLABLE | Timestamp da última sincronização |

### 3.5. `alert_configurations`
Faixas e períodos de alerta de validade configurados pelo Administrador.

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `name` | TEXT | TEXT | NOT NULL | Ex: "Atenção 30 dias", "Crítico 3 dias" |
| `days_threshold` | INTEGER | INTEGER | NOT NULL | Dias até o vencimento para disparar |
| `urgency_level` | TEXT | TEXT | NOT NULL | 'normal', 'near', 'warning', 'critical', 'expired' |
| `color_hex` | TEXT | TEXT | NOT NULL | Cor visual correspondente (#RRGGBB) |
| `is_active` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | 1 = Ativo, 0 = Desativado |
| `created_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de criação |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Data de atualização |

### 3.6. `notification_settings`
Preferências individuais de notificação por usuário.

| Coluna | Tipo SQLite | Tipo PG | Restrições | Descrição |
|---|---|---|---|---|
| `id` | TEXT | UUID | PRIMARY KEY | Identificador único |
| `user_id` | TEXT | UUID | UNIQUE, NOT NULL REFERENCES users(id) | Usuário associado |
| `push_enabled` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | Notificações push habilitadas |
| `daily_digest` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | Resumo diário habilitado |
| `preferred_hour` | TEXT | TEXT | NOT NULL DEFAULT '08:00' | Horário preferido para lembretes |
| `notify_on_critical`| INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | Notificar vencimentos iminentes |
| `notify_on_warning` | INTEGER | BOOLEAN | NOT NULL DEFAULT 1 | Notificar produtos próximos |
| `updated_at` | TEXT | TIMESTAMPTZ | NOT NULL | Timestamp de atualização |

### 3.7. `sync_queue`
Fila local de eventos pendentes de envio ao servidor remoto (Outbox Pattern).

| Coluna | Tipo SQLite | Restrições | Descrição |
|---|---|---|---|
| `id` | TEXT | PRIMARY KEY | UUID do evento da fila |
| `entity_name` | TEXT | NOT NULL | 'products', 'expiration_records', 'sectors', etc. |
| `entity_id` | TEXT | NOT NULL | ID do registro afetado |
| `operation` | TEXT | NOT NULL | 'INSERT', 'UPDATE', 'DELETE' |
| `payload_json` | TEXT | NOT NULL | Conteúdo JSON serializado do registro |
| `retry_count` | INTEGER | NOT NULL DEFAULT 0 | Número de tentativas com falha |
| `status` | TEXT | NOT NULL DEFAULT 'pending' | 'pending', 'processing', 'failed', 'completed' |
| `error_message` | TEXT | NULLABLE | Última mensagem de erro encontrada |
| `created_at` | TEXT | NOT NULL | Timestamp de inclusão na fila |
| `updated_at` | TEXT | NOT NULL | Timestamp de última tentativa |

---

## 4. Índices de Alta Performance

Para garantir consultas instantâneas no dispositivo móvel, criamos os seguintes índices:

1. `idx_products_gtin`: Consulta instantânea por código de barras.
2. `idx_expiration_records_date`: Ordenação e filtragem rápida por data de validade.
3. `idx_expiration_records_product`: Busca de todos os lotes de um produto.
4. `idx_expiration_records_sector`: Filtragem de relatórios por setor físico.
5. `idx_expiration_duplicate_check`: Índice composto em `(product_id, sector_id, expiration_date, batch_number)`.
6. `idx_sync_queue_status`: Busca de itens pendentes de envio com alta velocidade.

---

## 5. Política de Migrações (Migrations)

O banco de dados SQLite local utiliza um versionador sequencial (`schema_migrations.dart`):
- A versão inicial é `v1`.
- Toda alteração estrutural futura (novas colunas, novos índices, novas tabelas) deve ser adicionada como uma nova função de migração incrementando a versão (`v2`, `v3`, etc.).
- Nunca são executadas instruções `DROP TABLE` em upgrades de produção.
- O histórico de migrações garante que o app possa ser atualizado sem perda de dados locais pendentes de sincronização.


---

## Atualização da Migração v2 (2026-11-19)

- `users`: colunas locais `session_token_hash` e `session_expires_at`; `password_hash` usa PBKDF2-SHA256 versionado e **nunca** é enviado ao Supabase.
- `sync_queue`: `next_attempt_at` para backoff e índice único `idx_sync_queue_entity(entity_name, entity_id)`; eventos da mesma entidade são coalescidos.
- `notification_events` (local): `id`, `user_id`, `record_id`, `band_key`, `event_key`, `created_at`, com `UNIQUE(user_id, record_id, band_key, event_key)`.
- `app_configurations` (localSQL + PostgreSQL): `key`, `value`, `updated_at`; seeds `notification_frequency=band_entry` e `digest_preferred_hour=08:00`.
- `expiration_records.status` aceita `active`, `closed` e `deleted`; `deleted` é aplicado por soft delete local e replicado como UPDATE remoto.
- Seeds usam UUIDs fixos válidos; entidades criadas pelo cliente usam UUID v4.
- A migration v2 remove usuários demo antigos **somente** quando não possuem registros de validade.
