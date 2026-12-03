# Regras de Negócio — Validade Supermercado

Este documento detalha as regras de negócio canônicas implementadas no aplicativo.

---

## 1. Escopo e Propósito do Sistema

- **Objetivo Central**: Monitorar produtos, lotes, quantidades e datas de validade para prevenir perdas e assegurar a conformidade sanitária em supermercados.
- **Não-Escopo Rígido**:
  - Não há controle de vendas ou integração com PDV/caixa.
  - Não há emissão fiscal, nota fiscal ou inventário contábil.
  - Não há gestão de preços, custos ou margens financeiras.

---

## 2. Cadastro e Identificação de Produtos

1. **Código de Barras (GTIN/EAN)**:
   - Formatos suportados: EAN-13, EAN-8, UPC-A, UPC-E e Code 128.
   - O código de barras identifica o **produto**, nunca a validade ou o lote.
2. **Fluxo de Leitura**:
   - O operador escaneia o código ou digita manualmente.
   - O sistema busca primeiro no banco SQLite local.
   - Se existir localmente, exibe imediatamente os dados consolidados.
   - Se não existir e houver conexão com a internet, consulta o Open Food Facts.
   - Os dados externos são apresentados em formulário de revisão para que o funcionário possa complementar nome, marca, categoria e setor principal.
   - Se não houver internet ou o produto não for encontrado, o operador pode cadastrar manualmente.
   - Finalizado o cadastro do produto, o sistema direciona automaticamente para o registro de validade, sem exigir nova leitura do código de barras.
3. **Prioridade de Dados**:
   - A base do supermercado possui precedência soberana sobre qualquer dado vindo de APIs públicas externas.
4. **Unidades de Medida**:
   - Suporte nativo a `UN` (Unidade), `KG` (Quilograma), `G` (Grama), `L` (Litro), `ML` (Mililitro), `PCT` (Pacote), `CX` (Caixa), `FD` (Fardo).

---

## 3. Registro de Validades

1. **Obrigatoriedade e Flexibilidade**:
   - **Data de validade**: Obrigatória. Padrão de apresentação visual brasileiro: `DD/MM/AAAA`.
   - **Quantidade**: Obrigatória. Pode ser informada como exata ou aproximada (marcador `is_approximate_qty`).
   - **Lote**: Opcional. Se desconhecido ou não impresso na embalagem, pode ser deixado em branco.
   - **Setor do registro**: Pré-preenchido com o setor principal do produto, podendo ser alterado pelo operador caso o lote esteja alocado em outro corredor/depósito.
2. **Múltiplos Lotes em Lote Único (Multi-batch)**:
   - A tela de registro permite adicionar 2, 3 ou mais lotes com validades distintas para o mesmo produto em uma única sessão, sem obrigar o operador a escanear repetidamente.

---

## 4. Regra de Detecção de Duplicidade

Considera-se **registro duplicado** quando coincidem simultaneamente:
- O mesmo Produto (`product_id`).
- O mesmo Setor (`sector_id`).
- A mesma Data de Validade (`expiration_date`).
- O mesmo Número de Lote (`batch_number`), normalizando espaços em branco e tratando `null` e string vazia como equivalentes.

### Comportamento em Caso de Duplicidade:
1. O sistema **NUNCA** soma ou sobrescreve automaticamente sem anuência do operador.
2. Uma caixa de diálogo modal de confirmação apresenta os detalhes do registro existente e oferece duas opções explícitas:
   - **Somar à quantidade existente**: Atualiza a quantidade do registro existente somando a nova contagem.
   - **Criar registro separado**: Persiste o novo registro mantendo os dois independentes.

---

## 5. Setores do Supermercado

1. Setores iniciais pré-carregados: Mercearia, Açougue, Padaria, Hortifrúti, Bebidas, Congelados, Laticínios, Higiene e Limpeza, Perfumaria, Outros.
2. O Administrador pode criar novos setores, editar nomes e ordenar sua exibição.
3. **Não-Destrutividade de Setores**: Setores com registros vinculados não podem ser excluídos fisicamente do banco de dados; eles são desativados (`is_active = false`), preservando a rastreabilidade histórica.

---

## 6. Motor de Monitoramento e Níveis de Urgência

O cálculo do status de vencimento é executado dinamicamente com base na data corrente do dispositivo:

- **Dias Restantes**: $dias = DataValidade - DataAtual$
- **Níveis de Urgência**:
  - `expired` (Vencido): $dias < 0$
  - `critical` (Vencimento Iminente): $0 \le dias \le 3$
  - `warning` (Vencendo em Breve): $4 \le dias \le 15$
  - `near` (Próximo do Vencimento): $16 \le dias \le 30$
  - `normal` (Dentro da Validade): $dias > 30$

As faixas e descrições são customizáveis pelo Administrador via tabela de configuração `alert_configurations`.

---

## 7. Tratamento de Produtos Vencidos

1. Produtos vencidos não são descartados automaticamente pelo software.
2. Eles permanecem listados na aba/seção dedicada **"Vencidos"** e no Dashboard até que um funcionário realize a auditoria física e ajuste a quantidade para **zero** (`quantity = 0`).
3. Registros com quantidade zero mudam seu status para `closed`, servindo para histórico e auditoria.

---

## 8. Notificações e Frequência

1. **Notificações Locais (Android)**: Agendadas localmente para alertar a equipe mesmo quando o aplicativo estiver fechado.
2. **Prevenção de Spam**: Cada registro gera notificação apenas ao ingressar em uma nova faixa de alerta (ex: ao cruzar de 15 para 7 dias), a menos que o usuário tenha ativado explicitamente a opção de "Resumo Diário" (`daily_digest`).
3. **Notificações In-App**: Banner e crachá de alertas no topo do Dashboard.

---

## 9. Controle de Acesso Baseado em Papel (RBAC)

| Ação | Administrador | Funcionário |
|---|:---:|:---:|
| Login e Redefinição de Senha | Sim | Sim |
| Visualizar Dashboard e Urgências | Sim | Sim |
| Escanear e Buscar Produtos | Sim | Sim |
| Cadastrar / Editar Produtos | Sim | Sim |
| Registrar Validades (Lotes/Quantidades) | Sim | Sim |
| Editar / Excluir **Próprios** Registros | Sim | Sim |
| Editar / Excluir Registros de **Outros** | Sim | **Não** |
| Zerar Quantidade de Produtos Vencidos | Sim | Sim |
| Gerenciar Usuários (Criar/Ativar/Desativar)| Sim | **Não** |
| Gerenciar Setores | Sim | **Não** |
| Configurar Regras de Alerta e Faixas | Sim | **Não** |
| Acessar Relatórios de Sincronização | Sim | **Não** |


---

## Implementação Atual (2026-11-19)

- **Frequências**: `band_entry` (notificação ao entrar em faixa ativa), `daily` (um alerta por lote por dia) e `digest` (resumo diário). Horário configurável pelo administrador.
- **Dedupe**: `notification_events` registra `(user_id, record_id, band_key, event_key)`. O agendamento usa IDs determinísticos e `cancelAll()` antes de reagendar.
- **Duplicidade**: soma apenas após confirmação explícita; o cancelamento não persiste nada; todas as entradas do lote são salvas em uma única transação.
- **Origem do produto**: qualquer `source` diferente de `manual`/`local_reviewed` exige revisão e é salvo como `local_reviewed`.
- **Edição e baixa**: funcionário edita/exclui apenas seus registros; administrador edita qualquer um; zerar quantidade é permitido apenas para lotes vencidos.
- **Exclusão**: registros de validade não são apagados automaticamente; `deleted` é um soft delete reversible apenas por administração direta de dados. Administradores podem excluir produtos; validades associadas são removidas em cascata.
