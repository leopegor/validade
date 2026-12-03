# Estratégia de Sincronização e Offline-First — Validade Supermercado

Este documento detalha o funcionamento da sincronização de dados entre múltiplos dispositivos Android e o servidor Supabase PostgreSQL.

---

## 1. Princípio do Padrão Outbox (Caixa de Saída)

Para garantir operação 100% autônoma offline e resiliência contra falhas de rede transitórias, todas as mutações no aplicativo seguem o **Outbox Pattern**:

```
[ Usuário Realiza Ação ]
           │
           ▼
[ Transação SQLite Local ] ──► (1. Grava na Tabela: products / records / etc.)
           │                  (2. Grava evento na tabela: sync_queue)
           ▼
[ Confirmação Instantânea na UI ] (Latência zero para o operador)
           │
           ▼
[ Background Sync Worker ]
           │
   ┌───────┴────────┐
[Sem Internet]   [Com Internet]
   │                │
(Aguarda)    (Processa fila FIFO por entidade)
                    │
             [Upsert Idempotente no Supabase]
                    │
             [Puxa atualizações remotas desde o último sync]
                    │
             [Atualiza timestamp local & limpa sync_queue concluído]
```

---

## 2. Estrutura da Fila de Sincronização (`sync_queue`)

Cada modificação pendente possui:
- `id`: UUID único do evento na fila.
- `entity_name`: Tabela de destino (`products`, `expiration_records`, `sectors`, `alert_configurations`).
- `entity_id`: UUID do registro afetado.
- `operation`: `INSERT`, `UPDATE` ou `DELETE`.
- `payload_json`: Dados completos do objeto serializado no momento da operação.
- `retry_count`: Contador de tentativas malsucedidas.
- `status`: `pending`, `processing`, `failed`, `completed`.
- `error_message`: Mensagem descritiva em caso de exceção na comunicação.
- `created_at`: Data/hora em que a ação offline ocorreu.

---

## 3. Resolução de Conflitos e Concorrência

Em um ambiente com múltiplos funcionários utilizando aparelhos simultaneamente em corredores diferentes:

### 3.1. Operações Idempotentes
Como as chaves primárias são UUIDs gerados no cliente, inserções e atualizações utilizam operações `UPSERT` (`ON CONFLICT (id) DO UPDATE ...`). Caso a mesma requisição seja repetida após uma queda de conexão momentânea, o resultado no banco é estritamente idêntico.

### 3.2. Last-Write-Wins (LWW) Baseado em Timestamps
- Cada entidade possui o campo `updated_at`.
- Ao receber dados do servidor durante o pull:
  - Se o registro remoto tiver `updated_at` mais recente que o local, e **não** houver uma alteração pendente daquele mesmo `entity_id` na `sync_queue` local, o banco local é atualizado.
  - Se houver alteração pendente na `sync_queue` local, a alteração local tem precedência até que seja transmitida.

### 3.3. Conflitos de Lote Idêntico (Duplicidade entre Aparelhos)
Se dois funcionários cadastram o mesmo leite com mesma validade e lote em aparelhos diferentes durante o modo offline:
- Como cada um gerou um UUID distinto para o seu registro de validade, ambos os registros são sincronizados no Supabase como registros independentes.
- O sistema local e o dashboard exibem ambos os lotes sem perda de contagem. O operador poderá posteriormente consolidar as quantidades em uma verificação única.

---

## 4. Pull Incremental de Dados Remotos

Para evitar transferências desnecessárias e consumo de dados móveis:
1. O aplicativo armazena localmente o timestamp `last_sync_timestamp`.
2. Ao conectar, executa consultas com filtro: `WHERE updated_at > last_sync_timestamp`.
3. Os registros baixados são integrados ao SQLite local em transação atômica.
4. O `last_sync_timestamp` é atualizado para o horário do servidor.

---

## 5. Garantia de Não-Destrutividade

- **Regra de Ouro**: Nenhuma falha de rede, timeout HTTP ou erro de autenticação no servidor tem permissão para truncar, limpar ou reverter os dados persistidos no SQLite local.
- Se a sincronização falhar:
  - O status é marcado como `failed`.
  - A contagem de `retry_count` é incrementada com backoff exponencial.
  - A interface exibe aviso claro de itens pendentes de sincronização.
  - O operador continua trabalhando normalmente.

---

## 6. Estados da Interface de Sincronização

A barra superior do aplicativo exibe indicadores visuais dinâmicos:
- 🟢 **Sincronizado**: Conectado e sem itens na fila.
- 🟡 **Offline**: Sem internet; exibe crachá com o total de registros pendentes (Ex: "3 pendentes").
- 🔵 **Sincronizando...**: Enviando dados para o servidor (com indicador circular sutil).
- 🔴 **Atenção**: Erro na última tentativa de sincronização; toque para detalhes e reintento manual.


---

## Implementação Atual (2026-11-19)

- **Fila**: `OutboxWriter` grava dado + evento na mesma transação; `UNIQUE(entity_name, entity_id)` faz coalescência (último payload vence).
- **Execução**: `syncNow()` é single-flight, com timer periódico e reação à conectividade. Itens falhados recebem `next_attempt_at` com backoff exponencial limitado a 60 min + jitter.
- **Push**: sanitiza `password_hash`, `session_token_hash`, `session_expires_at`, `password_changed_locally` e `synced_at`; upsert aplica LWW condicional por `updated_at`.
- **Pull**: incremental por `updated_at`, cobre `users`, `sectors`, `products`, `expiration_records`, `alert_configurations`, `notification_settings` e `app_configurations`.
- **Conflitos**: entidades com eventos locais pendentes/falhados/processando nunca são sobrescritas pelo pull. O cursor avança apenas para registros efetivamente aplicados.
- **Exclusões**: registros de validade são replicados como `status='deleted'`; produtos usam `DELETE` na fila e o pull não aplica deletes remotos.
- **Manual**: "Tentar novamente" zera `retry_count`; "Reiniciar Cursor" força reprocessamento incremental completo.
