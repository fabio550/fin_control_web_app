# Dashboard — Fase 4: Relatório de conclusão

**Data:** 2026-11-18 · **Escopo:** §15 Fase 4 (Despesas, orçamento e operação) · **Resultado:** aceite (ver pendências).

## 1. Migrations aplicadas (registradas antes de aplicar, §0.3)

Propostas e aplicadas nesta fase, conforme §5.6 e a autorização explícita da tarefa:

1. **`alert_rules`** (tabela nova) — definição de regra de alerta (`type`, `severity`,
   `threshold_cents`, `threshold_percent`, `scope`, `enabled`), separada das ocorrências.
2. **`alert_occurrences`** (tabela nova) — evento detectado (`rule_type`, `severity`,
   `entity_type`/`entity_id`, `message`, `evidence`, `status`, `detected_at`).

`database/financas_schema_v2.dbml` atualizado, `lib/domain/schema.g.dart` regenerado
(`tool/generate_schema.dart`) e overlays de UI em `lib/domain/finance_module.dart`
adicionados. As tabelas são geridas pelo avaliador centralizado na camada analítica
(reconstruídas de forma determinística a cada rebuild; nenhuma migration escreveu
registros existentes).

## 2. Critérios de aceite × testes nomeados

| Critério (§15 Fase 4 / entregas) | Teste nomeado | Status |
|---|---|---|
| Estorno fora do cartão reduz despesa na competência, na categoria original (caso 5) | `RefundOffCardTest::test_refund_off_card_reduces_expense_in_refund_month`, `test_refund_off_card_uses_original_category` | ✅ |
| Estorno fora do cartão devolve dinheiro ao caixa (reversão, não saída) | `RefundOffCardTest::test_refund_off_card_is_cash_inflow` | ✅ |
| Despesas por categoria reconciliam com o total e incluem "Sem categoria" | `ExpenseCompositionTest::test_reconciles_total_and_includes_uncategorized` | ✅ |
| Composição absoluta/100% num único componente (percentual soma 100) | `ExpenseCompositionTest::test_percent_mode_sums_to_100` | ✅ |
| Evolução por categoria (mensal) | `ExpenseEvolutionTest::test_expense_evolution_by_category_monthly` | ✅ |
| Receitas por origem (categoria de receita) | `IncomeCompositionTest::test_income_by_origin` | ✅ |
| Despesas fixas × variáveis (fixa = vínculo com recorrência) | `ExpenseByNatureTest::test_fixed_vs_variable` | ✅ |
| Orçado × realizado (diferença e execução %) | `BudgetVsActualTest::test_budget_vs_actual_and_execution_percent` | ✅ |
| Sem orçamento → vazio, não "zero fabricado" (§12.6) | `BudgetVsActualTest::test_without_budget_returns_empty_not_fabricated_zeros` | ✅ |
| Ranking de estabelecimentos (total, compras, ticket médio) | `CounterpartyRankingTest::test_ranking_with_avg_ticket` | ✅ |
| Próximos vencimentos ordenados por data (§5.5) | `UpcomingDueTest::test_upcoming_due_sorted_by_due_date` | ✅ |
| `AlertRule` separada de `AlertOccurrence`; regras padrão por usuário | `AlertTest::test_alert_rules_separated_from_occurrences` | ✅ |
| Alerta "Saldo projetado negativo" | `AlertTest::test_saldo_projetado_negativo_alert` | ✅ |
| Alerta "Prestação vencida" | `AlertTest::test_prestacao_vencida_alert` | ✅ |
| Alerta "Categoria acima do orçamento" | `AlertTest::test_categoria_acima_orcamento_alert` | ✅ |
| Sem duplicação de ocorrências (avaliador determinístico) | `AlertTest::test_no_duplicate_occurrences_on_rebuild` | ✅ |
| Projeção mínima 30 dias: saldo − obrigações + receitas agendadas | `CashFlowForecastTest::test_forecast_subtracts_obligations_and_adds_scheduled_income` | ✅ |
| Projeção reproduzível a partir dos vencimentos cadastrados | `CashFlowForecastTest::test_forecast_reproducible_from_due_dates` | ✅ |
| Projeção rotulada como estimativa; contrato `CashFlowForecast` | `CashFlowForecastTest::test_forecast_labeled_estimate_and_contract` | ✅ |
| Motor de qualidade ampliado (valores, faturas, vínculos) | `QualityExpandedTest::test_expanded_quality_rules` | ✅ |
| CSV com `user_id` e filtros aplicáveis (§20, §18.6) | `CsvExportTest::test_csv_export_includes_user_id_and_respects_filters` | ✅ |
| Contrato de isolamento com 2 usuários (Fase 4) | `TwoUserContractPhase4Test::test_no_cross_user_leak_in_phase4_queries` | ✅ |
| Contrato HTTP dos endpoints da Fase 4 | `AnalyticsPhase4EndpointTest` (11) | ✅ |
| Modelos tipados (parsing) + `ExpensesSection` renderiza §7.2–§7.6 | `expenses_dashboard_test.dart` (2) | ✅ |
| Aba "Despesas" exibida; Visão Geral ganha "Próximos vencimentos"/"Alertas" | `dashboard_test.dart` (regressão) | ✅ |

**Backend:** 159 testes OK (125 anteriores + 34 novos da Fase 4: 23 em
`test_analytics_phase4.py` + 11 em `test_analytics_api_phase4.py`).
**Flutter:** 97 testes OK (+2 novos); 2 falhas pré-existentes não relacionadas
(`transaction_recurrence_test.dart`, `web/json_export_test.dart` — as mesmas das
Fases 2 e 3). **`dart analyze`:** 0 erros / 0 avisos (restam 38 *infos* de estilo
pré-existentes).

## 3. Definições canônicas (Fase 4)

### Estorno fora do cartão (§17.4 caso 5)
- Transação `expense` com `refund_of_transaction_id` apontando a compra original
  (sem `invoice_id`): reduz a despesa econômica na **competência do estorno**, na
  **categoria/contraparte do lançamento original** (CTE `refund_origin` em
  `v_economic_events`); não reabre o período da compra.
- No caixa, o estorno fora do cartão é **entrada** (`entrada_estorno`), devolve
  dinheiro à conta (reversão, não saída); no saldo por conta, soma de volta
  (`v_account_balance`).

### Despesa a pagar fora do cartão (§17.4 caso 9)
- Vencimento define competência; pagamento define caixa; **sem obrigação
  intermediária explícita**. Realizado via view canônica `v_scheduled_obligations`
  (faturas, parcelas de empréstimo, parcelas de compra/reembolso e transações
  recorrentes), consumida por "próximos vencimentos" e pela projeção mínima.
- Obrigações futuras **não** entram em indicadores históricos (§12.5).

### Projeção mínima (§6.6) — contrato `CashFlowForecast`
- `saldo atual − obrigações conhecidas no horizonte` (faturas a vencer, parcelas de
  dívida, parcelas de compra, agendadas/recorrentes); receitas entram **somente** se
  agendadas/recorrentes. Rotulada `estimated=true`; expõe `series` diária,
  `minimum_balance_cents`, `ending_balance_cents`, `total_inflows/outflows_cents`.

## 4. Entregues

### Backend (`analytics.py`, `analytics_api.py`)
- `v_economic_events` reescrita com `refund_origin` (categoria/contraparte originais
  do estorno, casos 4 e 5) e `recurring_id`/`counterparty_name` expostos; `CAST` das
  colunas derivadas para preservar afinidade INTEGER nos filtros.
- `v_cash_events` e `v_account_balance` com tratamento de estorno fora do cartão
  (entrada/reversão).
- `v_scheduled_obligations` (canônica de vencimentos).
- Avaliador centralizado `_run_alerts`: 5 regras padrão por usuário
  (`saldo_projetado_negativo`, `fatura_proxima_vencimento`, `prestacao_vencida`,
  `categoria_acima_orcamento`, `comprometimento_elevado`) → `alert_occurrences`
  reconstruíveis (sem duplicação).
- Motor de qualidade ampliado: `valor_invalido`, `fatura_vencida`,
  `parcela_sem_contrato` (reutiliza `quality_occurrences`).
- Métodos novos: `expense_composition`, `income_composition`, `expense_by_nature`,
  `expense_by_counterparty`, `budget_vs_actual`, `upcoming_due`,
  `cash_flow_forecast`, `alerts`, `alert_rules`, `quality_occurrences_detail`,
  `export_transactions_csv`.
- Endpoints: `/analytics/{expense-composition,income-composition,expense-by-nature,
  expense-by-counterparty,budget-vs-actual,upcoming-due,cash-flow-forecast,alerts,
  alert-rules,quality-occurrences}` e `/analytics/export/transactions.csv`.

### Flutter
- `domain/analytics_models.dart`: `CategoryComposition`, `CompositionCategory/Item/
  Point`, `ExpenseNature`, `CounterpartyRanking`, `BudgetVsActual`, `UpcomingDue`,
  `CashFlowForecast`, `ForecastPoint`, `AlertOccurrence`, `AlertRule`,
  `QualityOccurrence`.
- `application/analytics_repository.dart` + infra web/stub; `analytics_providers.dart`
  com providers por métrica e por `FlowQuery`.
- `presentation/widgets/dashboard/expenses_section.dart`: aba **Despesas** (§7.2 a
  §7.6, com seletor absoluto/100% no componente único de composição).
- `dashboard_page.dart`: quarta aba **Despesas**; Visão Geral ganha **Próximos
  vencimentos** e **Alertas**; Fluxo de Caixa ganha **Receitas por origem** (§6.4),
  **Despesas fixas × variáveis** (§6.5) e **Previsão de saldo** (§6.6).
- `financial_chart_card.dart`: parâmetro `trailing` (seletor do modo de composição).

## 5. Parâmetros iniciais adotados

- **Natureza fixa/variável (§6.5):** despesa "fixa" = lançamento gerado por
  recorrência cadastrada (`transactions.recurring_id`); "variável" = demais. Proxy
  determinístico, registrado como parâmetro (não há campo `natureza` autorizado).
- **Horizonte de projeção/prováveis vencimentos:** 30 dias (parâmetro ajustável).
- **Regras de alerta:** `fatura_proxima_vencimento` = 5 dias de antecedência;
  `comprometimento_elevado` = 30%; `categoria_acima_orcamento` usa o
  `alert_threshold_percent` do próprio orçamento (fallback 80%).
- **Ranking de estabelecimentos:** 10 primeiros (limit ajustável 1–100).

## 6. Desvios / decisões (registradas)

1. **Natureza fixa/variável** derivada de `recurring_id` (proxy), pois não há campo
   de natureza no schema e nenhuma migration foi autorizada para isso (§0.3). Nos
   dados reais não há `recurring_id` preenchido → toda despesa aparece como
   "variável" (resultado honesto, não estimado).
2. **Caso 9** não exige alteração em `v_economic_events`/`v_cash_events`: a
   "despesa a pagar" é representada pelas obrigações programadas
   (`recurring_transactions`, `purchase_installments`, faturas, parcelas) e entra na
   projeção/próximos vencimentos na data do vencimento; ao ser paga, vira transação
   (competência = data). Sem nova entidade "contas a pagar".
3. **`recurring_transactions.deleted_at`:** o DBML não declara soft-delete nessa
   tabela, mas os dados reais usam `deleted_at`. A camada analítica filtra por
   `is_active` apenas; uma recorrência excluída por soft-delete (ainda
   `is_active=true`, ex.: "Produtos Ford Ka I") aparece na projeção. **Pendência**
   de autorização de `deleted_at` em `recurring_transactions` (§0.3).
4. **Orçado × realizado** com dados reais fica vazio (0 orçamentos cadastrados),
   exibido como "sem orçamento", nunca como zero (§12.6).
5. **Encargos de cartão** na fatura permanecem 0 (pendência herdada da Fase 3, sem
   flag autorizada).

## 7. Pendências (fases seguintes)

1. `deleted_at` em `recurring_transactions` (desvio 3).
2. Campo de natureza fixa/variável explícito (se desejado) — desvio 1.
3. Motor completo de projeções (§6.6) substituindo a projeção mínima sem alterar o
   contrato `CashFlowForecast` (Fase 5).
4. Outliers estatísticos com override por transação (§19.1, V3-7) — Fase 7.
5. Hook de invalidação no `FinanceStore` → `analyticsDataRevisionProvider`
   (herdado da Fase 2).
6. Falhas pré-existentes em `transaction_recurrence_test.dart` e
   `web/json_export_test.dart` (não relacionadas à Fase 4).

## 8. Smoke test com dados reais (backend na porta 8000)

- Saldo disponível (2026-11-18): **R$ 1.000,43**.
- Projeção 30 dias: mínimo **R$ −4.521,81**; obrigações **R$ 5.522,24**;
  recebimentos previstos **R$ 0** (sem receitas recorrentes cadastradas).
- Alertas: **2** (`saldo_projetado_negativo` error, `comprometimento_elevado` warning).
- Próximos vencimentos: **26** itens (parcelas de empréstimo + recorrências).
- Despesas por categoria: **13** categorias; top "Sem categoria" R$ 12.518,14.
- Receitas por origem: "Sem categoria" R$ 17.135,63 (rendas sem categoria).
- Despesas fixas×variáveis: fixa R$ 0 / variável R$ 9.065,44 (out) — sem `recurring_id`.
- Ranking: "Sem estabelecimento", "Valdelice da Silva", "Stellantis Financiamentos".
- Qualidade: **1677** ocorrências (`sem_categoria` 1054, `composicao_nao_informada`
  614, `data_inicio_inferida` 9).
- CSV: 90 linhas em nov/2026, com coluna `user_id=1`.
