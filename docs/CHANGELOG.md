# Histórico de Alterações (CHANGELOG)

Todas as alterações notáveis neste projeto serão documentadas neste arquivo.

---

## [1.2.0] - 2026-11-23

### Adicionado
- Captura manual de foto para leitura de código de barras: câmera com botão explícito e análise da imagem via Mobile Scanner, sem disparo automático.
- Tela de OCR da embalagem via Google ML Kit Text Recognition com botão explícito de foto, texto reconhecido expansível e correção manual da data.
- Parser de datas de validade em texto OCR, incluindo `DD/MM/AAAA`, `DD/MM/AA`, ISO, `MM/AAAA` e último dia do mês quando aplicável.
- Fluxo barcode → revisão do produto quando externo → OCR → cadastro de lote/validade com a data lida pré-preenchida.

### Alterado
- `BatchExpirationRegisterScreen` aceita `initialExpirationDate` e pré-preenche a primeira linha quando a data vem do OCR.

## [1.1.0] - 2026-11-19

### Adicionado
- Primeiro acesso seguro do administrador; senhas PBKDF2-HMAC-SHA256 (210000 iterações, salt aleatório de 16 bytes).
- Sessão local com token de 12h armazenado por hash; Supabase Auth opcional e RBAC em `AccessGuard` + RLS.
- Migration SQLite v2: colunas de sessão, `next_attempt_at`, `notification_events`, `app_configurations` e dedupe da fila.
- Outbox atômico com coalescência, sync single-flight, backoff com jitter, LWW condicional, cursor incremental e sanitização de payloads.
- Notificações locais agendadas (`zonedSchedule`) nos modos `band_entry`, `daily` e `digest`, com dedupe e reagendamento.
- SQL de endurecimento: triggers `updated_at`, índices, políticas RLS restritivas e configurações globais.
- Testes unitários de hashing, RBAC, serialização, sanitização, duplicidade e agendamento.
- Build Android debug validado com `flutter_local_notifications: 22.3.1` e core library desugaring.
- Execução Linux desktop corrigida com inicialização condicional de `sqflite_common_ffi` e desativação de notificações fora de Android/iOS.
- Corrigido acesso inseguro a `Supabase.instance` em datasources remotos; teste de regressão cobre primeiro acesso + login offline.
- Barra inferior de navegação extraída para `AppBottomNavigationBar` e fixada em todas as telas, inclusive formulários e telas administrativas.
- Cadastro de produto: categoria passou a ser seleção entre setores pré-cadastrados; unidade e quantidade lado a lado, com normalização e testes.
- Exclusão de produto restrita a administradores, com confirmação e remoção em cascata das validades; evento `DELETE` replicado pela fila e política RLS dedicada.
- Cadastro de produto preenche automaticamente nome, marca, categoria e conteúdo a partir do GTIN: base local → OSCBR (base nacional) → Open Food Facts (fallback), sem sobrescrever campos já informados; busca manual por ícone e avisos de não encontrado/falha de conexão.

### Alterado
- Cadastro de múltiplas validades agora é atômico e confirma duplicidade antes de somar.
- Edição/soft-delete respeitam ownership; zerar quantidade apenas em lotes vencidos.
- Scanner e entrada manual compartilham o mesmo fluxo de revisão de produtos externos.

## [1.0.0] - 2026-11-19

### Adicionado
- **Etapa 1**: Análise arquitetural, modelagem conceitual do banco de dados relacional e estratégia offline-first documentadas em `docs/`.
- Documentação técnica completa (`ARCHITECTURE.md`, `DATABASE.md`, `BUSINESS_RULES.md`, `SYNC.md`, `DEVELOPMENT.md`).
- Script de migração PostgreSQL com Row Level Security (RLS) para o Supabase.
- Inicialização do repositório Git local para rastreamento de mudanças.
