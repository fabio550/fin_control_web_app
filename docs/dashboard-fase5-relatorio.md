# Dashboard — Fase 5: Relatório de conclusão

**Data:** 2026-11-18 · **Escopo:** §15 Fase 5 (Projeções de caixa e renda variável) · **Resultado:** aceite (ver pendências).

## 1. Migração aplicada (autorizada pelo autor, §0.3)

Antes de codar, foi **parado e perguntado** sobre a pendência herdada da Fase 4:
`recurring_transactions` usa `deleted_at` nos dados reais mas o DBML não
declarava o campo. O autor **autorizou** a migração:

1. **`recurring_transactions.deleted_at`** `timestamp` — soft delete explícito na
   tabela de recorrências, para tratamento determinístico de recorrências
   excluídas (o motor e a view `v_scheduled_obligations` filtram
   `deleted_at IS NULL OR deleted_at = ''`).

`database/financas_schema_v2.dbml` atualizado, `lib/domain/schema.g.dart`
regenerado (`tool/generate_schema.dart`) e overlay de UI em
`lib/domain/finance_module.dart` adicionado. Nenhum registro existente foi
reescrito. A camada analítica é derivada/reconstruível: o
`.data/analytics.sqlite3` foi regenerado (apagado e reconstruído) para
materializar a nova coluna — a mudança de schema no DBML não altera a revisão do
estado financeiro, então a reconstrução é manual/idempotente (ver desvio 3).

## 2. Critérios de aceite × testes nomeados

| Critério (§15 Fase 5 / entregas) | Teste nomeado | Status |
|---|---|---|
| Motor separado das visualizações, com especificação própria, substituindo a projeção mínima **sem alterar o contrato `CashFlowForecast`** | `ProjectSeriesTest::test_reproduces_minimal_forecast_contract`; `ForecastEngineIntegrationTest::test_contract_includes_scenario_premises_cutoff_and_history` | ✅ |
| Recorrências expandem por frequência (monthly/weekly/yearly) e respeitam `end_date` | `RecurrenceExpansionTest::test_monthly_weekly_yearly`, `test_end_date_limits_occurrences`; `RecurrenceIntegrationTest::test_recurrence_expands_across_horizon` | ✅ |
| Sem dupla contagem: parcela + transação programada vinculada | `DedupIntegrationTest::test_no_double_count_loan_installment_and_linked_pending_transaction` | ✅ |
| Sem dupla contagem: recorrência + lançamento gerado | `DedupIntegrationTest::test_no_double_count_recurrence_and_generated_pending_transaction` | ✅ |
| Sem dupla contagem: fatura + compra no cartão | `DedupIntegrationTest::test_no_double_count_invoice_and_card_purchase_transaction` | ✅ |
| Recorrência soft-deletada excluída deterministicamente | `RecurrenceIntegrationTest::test_soft_deleted_recurrence_is_excluded` | ✅ |
| Cenários de renda variável e volatilidade com premissas explícitas | `ScenarioTest::test_variable_income_scenarios_and_volatility`, `test_scenario_premises_are_explicit_and_reproducible`, `test_variable_income_adds_monthly_inflow_from_next_month` | ✅ |
| Previsões reproduzíveis por conjunto de premissas | `ProjectSeriesTest::test_reproducible_for_same_premises` | ✅ |
| Backtesting quando há histórico | `BacktestIntegrationTest::test_backtest_compares_projected_vs_realized` | ✅ |
| Projeções nunca entram em indicadores históricos (§12.5) | `ForecastEngineIntegrationTest::test_projection_never_enters_historical_indicators` | ✅ |
| Contrato de isolamento com 2 usuários (§18.6) | `TwoUserContractPhase5Test::test_no_cross_user_leak_in_projection` | ✅ |
| Contrato HTTP (endpoint com cenário + backtest) | `AnalyticsPhase5EndpointTest` (3) | ✅ |
| Modelos tipados: contrato aditivo `CashFlowForecast` (cenário/premissas/corte/histórico) + retrocompatibilidade | `forecast_dashboard_test.dart` (2) | ✅ |

**Backend:** 178 testes OK (159 anteriores + 19 novos da Fase 5: 7 em
`test_projection.py` + 9 em `test_analytics_phase5.py` + 3 em
`test_analytics_api_phase5.py`).
**Flutter:** 99 testes OK (+2 novos); 2 falhas pré-existentes não relacionadas
(`transaction_recurrence_test.dart`, `web/json_export_test.dart` — as mesmas das
Fases 2 a 4). **`dart analyze` (lib+test):** 0 erros / 0 avisos (restam 38
*infos* de estilo pré-existentes).

## 3. Especificação do motor de projeções (`backend/app/projection.py`)

Motor **independente das visualizações**, com especificação própria (entradas,
premissas, saídas), consumido pelo repositório e pelo avaliador de alertas.

### Entradas (a partir da camada analítica materializada, por `user_id`)
1. **Saldo atual** = posição monetária realizada na *data de corte* (contas
   `checking`/`cash`: saldo inicial + fluxos `confirmed` com `date <= corte`).
2. **Recebimentos previstos** — recorrências de receita ativas + transações
   programadas de entrada (deduplicadas).
3. **Recorrências** — ativas e não soft-deletadas, expandidas por `frequency`.
4. **Parcelas** — `loan_installments` e `purchase_installments` não pagas.
5. **Faturas a vencer** — `invoices` em aberto no horizonte.
6. **Pagamentos/transações programadas** — `transactions.status = 'pending'`.

### Premissas explícitas (reproduzíveis)
- **Data de corte** (`cutoff_date`): separa **realizado** (posição/transações
  confirmadas com `date <= corte`) de **previsto** (eventos com `date >= corte`).
- **Vencido**: obrigação com vencimento < corte e não paga **não** é projetada
  (é sinalizada pelo alerta "prestação vencida").
- **Cancelado**: `transactions.status = 'cancelled'` é excluído (§17.4 caso 8).
- **Cenário** (`base`/`otimista`/`pessimista`): renda variável mensal esperada e
  volatilidade percentual; a renda variável entra como entrada mensal a partir do
  1º dia do mês seguinte ao corte. `otimista` = `(1 + vol/100)`,
  `pessimista` = `(1 − vol/100)`.
- **Deduplicação**: uma obrigação representada por mais de uma fonte conta **uma
  única vez** (parcela + transação programada vinculada; fatura + compra no
  cartão; recorrência + lançamento gerado), pela chave canônica da fonte.
- **Entradas/saídas**: reportadas em **valores brutos** por dia (não líquidos);
  o saldo é o acumulado `(entradas − saídas)` sobre o saldo inicial.

### Saídas
Contrato `CashFlowForecast` preservado + campos aditivos: `scenario`/`premises`
(premissas), `cutoff_date` e `historical_series` (série realizada para a linha
sólida). `project_series` é função pura e determinística (mesma entrada → mesma
saída). Backtesting em `backtest_forecast` (projeção em corte passado × realizado
no fim do horizonte).

## 4. Entregues

### Backend
- **`backend/app/projection.py`** (novo): `ScheduleEvent`, `Scenario`
  (`base`/`otimista`/`pessimista`, `variable_income_cents`, `volatility_percent`,
  `premises`), `expand_recurrence`, `project_series` (puro), `_assemble_events`
  (dedup), `_realized_balance_cents`, `realized_balance_series`,
  `build_projection`, `backtest_forecast`.
- **`backend/app/analytics.py`**: `v_scheduled_obligations` filtra `deleted_at`
  em recorrências; `_forecast_for` delega ao motor (alerta
  `saldo_projetado_negativo`); `AnalyticsRepository.cash_flow_forecast(...,
  scenario=None)` e `backtest_forecast(...)`.
- **`backend/app/analytics_api.py`**: `GET /analytics/cash-flow-forecast` ganha
  `scenario` (`base|otimista|pessimista`), `variable_income_cents`,
  `volatility_percent`; novo `GET /analytics/cash-flow-backtest`.
- **`database/financas_schema_v2.dbml`** + `lib/domain/schema.g.dart` +
  `lib/domain/finance_module.dart`: `deleted_at` em `recurring_transactions`.

### Flutter
- `domain/analytics_models.dart`: `ForecastHistoryPoint` + `CashFlowForecast`
  aditivo (`scenarioName`, `premises`, `cutoffDate`, `historicalSeries`), com
  retrocompatibilidade no `fromJson`.
- `application/analytics_providers.dart`: `forecastHorizonProvider` (Notifier) e
  `cashFlowForecastProvider` passa o horizonte selecionado.
- `presentation/widgets/dashboard/financial_line_chart.dart`: `FinancialLineSeries`
  com `startIndex` e `dashed`; `FinancialLineChart` com eixo-y negativo (saldo
  abaixo de zero), linha tracejada e linha de referência em zero.
- `presentation/pages/dashboard_page.dart`: card "Previsão de saldo" agora exibe
  **série realizada (sólida) × projeção (tracejada)**, seletor de horizonte
  **30/60/90/180 dias**, destaque de saldo negativo e rótulo do cenário.

## 5. Parâmetros iniciais adotados

- **Horizonte** padrão 30 dias, selecionável 30/60/90/180 (§6.6).
- **Renda variável**: mensal, primeiro evento no 1º dia do mês seguinte ao corte;
  valor esperado e volatilidade **explícitos** via endpoint (defaults 0 e 20%).
- **Lookback da série histórica**: 30 dias.
- **Saldo inicial da projeção** = posição realizada na data de corte
  (`confirmed`, `date <= corte`), não o saldo "all-time".
- **Vencido não projetado** (sinalizado por alerta); **cancelado excluído**.
- **Entradas/saídas brutas** por dia.

## 6. Desvios / decisões (registradas)

1. **`deleted_at` em `recurring_transactions`** — autorizado pelo autor (§0.3),
   resolvendo a pendência herdada da Fase 4. Com os dados reais, a recorrência
   excluída "Produtos Ford Ka I" (R$ 109,41) deixa de aparecer na projeção.
2. **Entradas/saídas brutas × líquidas** — a projeção mínima reportava o fluxo
   **líquido** por dia; o motor reporta **brutos** (mais transparente para
   "recebimentos previstos" × "pagamentos previstos"). Os campos do contrato são
   os mesmos; os testes existentes usam datas sem sobreposição, então não há
   regressão.
3. **Reconstrução da camada analítica após mudança de schema** — o DBML define as
   colunas materializadas, mas a mudança de schema não altera a revisão do estado
   financeiro (`current_revision()`); portanto `ensure_analytics()` não
   reconstrói sozinho. Foi necessário apagar `.data/analytics.sqlite3`
   (reconstruível por design) para materializar `deleted_at`. Registrado como
   nota operacional; em produção, um rebuild idempotente equivale.
4. **Renda variável** é **premissa explícita** (não derivada automaticamente do
   histórico): entra via parâmetros do endpoint/cenário. A derivação estatística
   automática (média/volatilidade do histórico) fica como refinamento futuro, sem
   antecipar a Fase 7.

## 7. Pendências (fases seguintes)

1. Hook de invalidação no `FinanceStore` → `analyticsDataRevisionProvider`
   (herdado da Fase 2).
2. Falhas pré-existentes em `transaction_recurrence_test.dart` e
   `web/json_export_test.dart` (não relacionadas à Fase 5).
3. Cenários personalizados **persistidos** e derivação estatística da renda
   variável → Fase 7 (fora do escopo desta fase, §0.4).
4. Reconstrução automática da camada analítica ao detectar mudança de schema
   (desvio 3), se desejado.

## 8. Smoke test com dados reais (backend na porta 8000)

- Saldo disponível (corte 2026-11-18): **R$ 1.000,43**.
- Projeção 30 dias (base): mínimo **R$ −4.412,40**; saídas **R$ 5.412,83**;
  entradas **R$ 0**. A diferença de R$ 109,41 ante a Fase 4 (−R$ 4.521,81 /
  R$ 5.522,24) é exatamente a recorrência excluída "Produtos Ford Ka I", agora
  corretamente fora da projeção.
- Série histórica: **30 pontos** (2026-10-20 → 2026-11-18), terminando no saldo
  realizado R$ 1.000,43 (transição para a projeção).
- Cenário `otimista` (renda variável R$ 20.000/mês, volatilidade 10%): premissas
  explícitas com `variable_income_cents_effective = 22000`; entradas brutas
  **R$ 44.000** (2 ocorrências em 60 dias).
- Backtest (corte 2026-11-01, 30 dias): início R$ 796,40; projetado R$ −3.684,74;
  realizado R$ 1.000,43; erro R$ −4.685,17.
- Alertas: **2** — `saldo_projetado_negativo` (error, mínimo −441.240 ¢) e
  `comprometimento_elevado` (warning, 50,51%).
