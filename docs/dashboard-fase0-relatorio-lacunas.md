# Dashboard — Fase 0: Relatório de lacunas (schema real)

**Data:** 2026-11-17
**Fonte da especificação:** `fin_control_dashboard_especificacao_v3.md` (anexo)
**Escopo:** verificação do schema real do `fin_control_web_app` (§0.3) antes da Fase 0.

## 1. Método

Foram inspecionados:

- `database/financas_schema_v2.dbml` — modelo conceitual (fonte única do schema).
- `backend/app/database.py` — persistência real (SQLite).
- `backend/app/main.py` — superfície da API.
- `tool/generate_schema.dart` → `lib/domain/schema.g.dart` — metadados no Flutter.
- `backend/.data/finance.sqlite3` — dados reais (contagem por módulo, `user_id`, tipos).
- Camadas Flutter (`lib/application`, `lib/infrastructure`, `lib/presentation`).

## 2. Como a persistência funciona hoje

O **schema físico real NÃO é relacional**. O SQLite contém apenas três tabelas:

```text
records(table_name, record_id, data)   -- data = JSON do registro
next_ids(table_name, next_id)
state(singleton, revision)
```

- Cada "linha" do DBML é um **documento JSON** chaveado por `(table_name, record_id)`.
- O DBML é o modelo **conceitual**: o backend o lê para validar tipos (`database.py`),
  e o `generate_schema.dart` o converte em metadados no Flutter.
- Não há FKs reais, índices relacionais, views SQL nem agregação no banco.
- O Flutter carrega o **estado inteiro** via `GET /finance/state` e agrega **em memória (Dart)**.

**Consequência:** a camada analítica exigida pela especificação (§13.1 "Arquitetura
definitiva: views SQL canônicas… consultas SQL parametrizadas… acesso via
`AnalyticsRepository`"; §18 `calendar_dim`, agregação no banco) **não é viável sobre o
armazenamento atual** sem uma decisão arquitetural.

## 3. Fatos apurados nos dados reais

| Verificação | Resultado |
|---|---|
| Módulos com dados | accounts, categories, counterparties, counterparty_aliases, import_batches, installment_purchases, loan_contracts, loan_installments, purchase_installments, recurring_transactions, transactions |
| Módulos do DBML sem dados | users, invoices, credit_card_details, tags, transaction_tags, budgets, products, transaction_items, categorization_rules |
| `user_id` | **vazio em 100% dos registros** (campo "managed" nunca preenchido; app é single-user) |
| `transactions.type` | só `expense` (1140) e `income` (156). Sem `transfer_out`/`transfer_in`/empréstimo/estorno |
| `transactions.status` | `confirmed` (1115) e vazio (181). Sem `pending`/cancelado/previsto/vencido |

## 4. Lacunas identificadas

### 4.1. Lacuna arquitetural crítica (não autorizada → parar e perguntar)

Armazenamento físico é um *document store* JSON; a especificação exige uma camada
analítica relacional (views SQL canônicas + `calendar_dim` + agregação no banco +
`AnalyticsRepository` + isolamento estrutural por `user_id`). É preciso decidir entre
materializar um schema relacional no backend, agregar no app, ou migrar a persistência.

### 4.2. Estruturas novas **autorizadas** pela especificação e ausentes

Todas exigem migration aprovada antes de aplicar (§0.3):

- `tracking_start_date` em `accounts`, `credit_card_details`, `loan_contracts` (§12.7).
- `calendar_dim` (§18.5) — ou, alternativamente, função central de chaves de bucket.
- `asset_valuation` (§8, §18.3) — Fase 6.
- `AlertRule` e `AlertOccurrence` (§5.6) — Fases 4/5.
- Ocorrências do motor de qualidade de dados (§19.1).
- Campo `origem` (`informado`/`calculado`) em parcelas e componentes de dívida (§12.3).
- Override de atipicidade por transação (§19.1).
- Preferências básicas de visualização (Fase 2).

### 4.3. Modelo/classificação insuficientes para as regras canônicas

- `transactions.type` só tem 4 valores (`expense`, `income`, `transfer_out`,
  `transfer_in`); não cobre a matriz §17.1 (desembolso de empréstimo, estorno,
  reavaliação, juros/encargos como despesa financeira, pagamento de fatura sem
  duplicar compra). §12.0 exige classificação canônica por efeito, não `CASE type`.
- `transactions.status` não distingue realizado/previsto/vencido/cancelado (§12.5, caso 8).
- `loan_installments`: tem `principal` e `interest`, mas **sem encargos separados** e **sem `origem`**.
- `invoices`: só `total_cents` (cache); falta decomposição (compras, encargos,
  créditos, pagamentos, saldo transportado) para §9.6/§9.7/§12.2.
- `credit_card_details`: sem `tracking_start_date`; "saldo em aberto" não derivável
  facilmente sem o estado da fatura.

### 4.4. Isolamento por usuário (§18.6)

- `user_id` é campo "managed", porém **vazio em todos os registros** e sem
  autenticação. Não há RLS, nem teste de contrato com dois usuários.
- A especificação exige isolamento **estrutural** por `user_id` (obrigatório desde
  Fase 0/Fase 1) e teste de contrato com dois usuários, mesmo sem login.

### 4.5. Camada analítica inexistente

- Sem `AnalyticsRepository`, sem métricas tipadas reutilizáveis, sem views SQL,
  sem `calendar_dim`, sem endpoints de analytics no backend.
- As agregações atuais (receitas/despesas/projeção) são ad-hoc em Dart
  (`dashboard_page.dart`, `expense_projection.dart`, `loan_analysis.dart`) e não
  seguem os contratos canônicos.

## 5. O que já atende (base aproveitável)

- Valores monetários em **centavos inteiros** (`*_cents bigint`) — §14.8, §17.2 (parcial).
- `deleted_at` (soft delete) nas tabelas principais.
- `transfer_group_id` (par de transferência) — base para §12.1/caso 6.
- `purchase_group_id` + `installment_number/total` (parcelas) — base para caso 7.
- `invoice_id` em `transactions` + `payment_transaction_id` em `invoices` — base §12.2.
- `loan_contracts`/`loan_installments` (principal/juros) — base §12.3.
- `budgets` (com `alert_threshold_percent`) — base §7.5.
- `recurring_transactions` — base para projeções.
- `categories` com `parent_id` (subcategorias) e `type` (expense/income).
- `products`/`transaction_items` — base para Fase 7.

## 6. Decisões necessárias (bloqueantes)

1. **Arquitetura da camada analítica** (bloqueia a Fase 0) — ver pergunta ao autor.
2. **Isolamento por usuário** (bloqueia a Fase 0/Fase 1): como tratar `user_id`
   estrutural sem autenticação.
3. **Decisões pendentes da §17.4** (não bloqueiam a Fase 0):
   - caso 3 (pagamento a maior/crédito na fatura) — antes da Fase 3;
   - caso 7a (exceções de competência em parcelado) — antes da Fase 3;
   - caso 9 (despesa a pagar fora do cartão) — antes da Fase 4;
   - caso 11 (ativos líquidos/reserva de emergência) — antes da Fase 6.

## 7. Próximo passo

Resolver as decisões 1 e 2 e, com a arquitetura aprovada, executar a Fase 0:
definições canônicas, `calendar_dim`/função de bucket, `tracking_start_date`,
isolamento por `user_id`, SQL/consultas canônicas mínimas e motor de qualidade mínimo.
