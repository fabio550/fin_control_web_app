# Dashboard — Fase 2: Relatório de conclusão

**Data:** 2026-11-17 · **Escopo:** §15 Fase 2 · **Resultado:** aceite (ver pendências).

## 1. Critérios de aceite × testes nomeados

| Critério (§15 Fase 2) | Teste nomeado | Status |
|---|---|---|
| Dia/semana/mês/ano nos gráficos compatíveis; trimestre na consulta | `GranularityTest::test_flow_series_day_and_week_buckets`, `test_flow_series_month_quarter_year_buckets` | ✅ |
| Zero confirmado dentro da cobertura | `GranularityTest::test_flow_series_zero_confirmado_within_coverage` | ✅ |
| Período anterior equivalente (mesma duração, imediatamente anterior) | `ComparisonTest::test_previous_period_equivalent_range_and_values` | ✅ |
| Mesmo período do ano anterior | `ComparisonTest::test_previous_year_same_period` | ✅ |
| Variação percentual + denominador zero → não calculável (§17.2) | `ComparisonTest::test_variation_percent_and_zero_denominator` | ✅ |
| Comparação indisponível (faixa anterior à cobertura) | `ComparisonTest::test_comparison_indisponivel_before_coverage` | ✅ |
| Comparação parcial (entidades sem cobertura) | `ComparisonTest::test_comparison_parcial_with_partial_coverage` | ✅ |
| Série de comparação alinhada por granularidade | `ComparisonTest::test_flow_series_comparison_series_aligned` | ✅ |
| Filtros por conta/categoria/subcategoria/contraparte/tag/sem categoria | `FilterTest::test_filter_by_account`, `…_category_and_subcategory`, `…_counterparty_and_tag`, `…_uncategorized` | ✅ |
| Filtros em categorias e em saldo (só conta) | `FilterTest::test_expense_by_category_respects_filters`, `…_balance_series_only_account_filter_applies` | ✅ |
| Saldo por conta + consolidado (posição, não soma) | `BalanceSeriesTest::test_per_account_and_consolidated_balance`, `test_closing_balance_is_position_not_sum` | ✅ |
| Drill-down com informações de origem | `DrillDownTest::test_transactions_include_origin_info`, `test_transactions_respect_filters_and_origin` | ✅ |
| Opções de filtro escopadas por usuário | `FilterOptionsTest::test_lists_user_scoped_entities` | ✅ |
| Contrato de isolamento com 2 usuários (Fase 2) | `TwoUserContractPhase2Test::test_no_cross_user_leak_in_phase2_queries` | ✅ |
| Contrato HTTP: granularidade/comparação/filtros/saldo por conta | `AnalyticsPhase2EndpointTest` (8) | ✅ |
| Aplicabilidade: posição rejeita filtros incompatíveis (HTTP 422) | `AnalyticsPhase2EndpointTest::test_balance_series_rejects_incompatible_filters` | ✅ |
| Granularidade/comparação inválidas rejeitadas | `test_invalid_granularity_rejected`, `test_invalid_comparison_rejected` | ✅ |
| **Aceite:** mudar filtro altera `FlowQuery` mas não `BalanceQuery` | `dashboard_filters_test.dart::Chaves de consulta… mudar categoria/regime…` | ✅ |
| Matriz de aplicabilidade (§4.4) | `dashboard_filters_test.dart::Matriz de aplicabilidade` (2) | ✅ |
| Chaves imutáveis com igualdade por valor e ordem canônica | `dashboard_filters_test.dart::DashboardFilterState (igualdade por valor)` (2) | ✅ |
| Preferências persistidas (round-trip) | `dashboard_filters_test.dart::Preferências persistidas` | ✅ |
| "Últimos 5 anos" sempre disponível (granularidade anual) | `dashboard_filters_test.dart::Períodos pré-definidos` | ✅ |
| UI: KPIs + navegação para a aba Fluxo de Caixa | `dashboard_test.dart::dashboard exibe KPIs…`, `dashboard troca para a aba Fluxo de Caixa` | ✅ |

**Backend:** 98 testes OK (69 anteriores + 29 novos da Fase 2).
**Flutter:** 92 testes OK (+12 novos); 2 falhas pré-existentes não relacionadas
(`transaction_recurrence_test.dart`, `web/json_export_test.dart`).
**`dart analyze`:** 0 erros / 0 avisos novos (1 aviso pré-existente em
`statement_import_test.dart`).

## 2. Entregues

### Backend (`analytics.py`, `analytics_api.py`)
- Views `v_economic_events`/`v_cash_events` ganham `counterparty_id` (e `status`/`category_id` no caixa) para filtros.
- `_event_filters`: cláusulas de filtro tipadas (conta, categoria, contraparte, tag, tipo, situação) com tratamento de "sem categoria".
- `_bucket_exprs`/`_calendar_buckets`: agrupamento por **dia/semana/mês/trimestre/ano** via `calendar_dim` (sem funções de data de dialeto, §18.5).
- `_comparison_range`/`_comparison_state`: período anterior equivalente (mesma duração) e mesmo período do ano anterior, com estados `ok`/`parcial`/`indisponivel` (§4.3/§12.7).
- Novos métodos: `flow_series`, `balance_series` (saldo por conta), `filter_options`; `flow_summary`/`flow_evolution`/`balance_evolution`/`expense_by_category`/`transactions` estendidos com filtros e comparação; `transactions` agora retorna `counterparty_name`, `invoice_id`, `status`, `payment_method`, `source_origin`.
- Endpoints: `/analytics/flow-series`, `/analytics/balance-series`, `/analytics/filter-options`; demais endpoints estendidos; `_reject_incompatible` valida a matriz de aplicabilidade no backend (posição rejeita categoria/contraparte/tag/tipo/situação → 422).

### Flutter
- `domain/analytics_models.dart`: `TimeGranularity`, `ComparisonMode`, `ComparisonState`, `ComparisonInfo`, `FlowSeries(Point|Comparison)`, `BalanceSeries(Point|Comparison|Account|AccountPoint)`, `FilterOptions` e opções de filtro; `TransactionRow` com origem; `FlowSummary` com `comparison`.
- `domain/dashboard_filters.dart`: `DashboardFilterState` (imutável, coleções em ordem canônica), `FlowQuery`/`BalanceQuery` (chaves tipadas com igualdade por valor, §18.2) e `MetricApplicability` (matriz métrica × dimensão, §4.4).
- `domain/dashboard_period.dart`: presets §4.1 ("Últimos 5 anos" sempre disponível).
- `application/analytics_providers.dart`: `dashboardFiltersProvider` (Notifier + persistência), `flowQueryProvider`/`balanceQueryProvider`, providers `family` por métrica com `autoDispose` e `analyticsDataRevisionProvider` (invalidação).
- `application/preferences_store.dart` + infra web/stub: persistência em `localStorage`.
- UI: aba **Fluxo de Caixa** (§6.2 `FinancialCombinedChart` colunas+linha, §6.3 saldo consolidado/por conta), `DashboardFilters` (essenciais + avançados), `TransactionsDrilldown` (drill-down até transações com origem), `DashboardTabBar` interativo, `DashboardHeader` simplificado.

## 3. Desvios / decisões (registradas)

1. **Período anterior equivalente** = faixa de **mesma duração em dias** imediatamente anterior (`[end−2L+1, end−L]`), e **mesmo período do ano anterior** = cada data deslocada 1 ano (29/fev → 28/fev). Coerente com §4.3 ("intervalos equivalentes de dias transcorridos" para períodos incompletos). Parâmetro ajustável.
2. **`user_id` fixo (1)** mantido da Fase 0; `AnalyticsRepository(1, conn)` na API. Isolamento coberto pelo contrato de 2 usuários.
3. **Preferências persistidas no `localStorage`** do navegador (e não no document store), por serem preferências de visualização per-navegador. O **período não é persistido** (é relativo à data corrente); persistem regime, granularidade, comparação e os filtros financeiros.
4. **Cartão e conta** são dimensões separadas na matriz e na UI, mas convergem para o mesmo `account_ids` no backend (cartões são contas `credit_card`); `BalanceQuery` usa apenas `accountIds` (posição ignora cartão).
5. **`MonthlyFlow` removido** em favor de `FlowSeriesPoint` (o endpoint `/analytics/flow-evolution` agora usa `bucket_start`/`bucket_end`, unificando o contrato).
6. **Invalidação direcionada**: as chaves específicas por métrica garantem que mudança de filtro só recompõe a métrica afetada; a invalidação após **mutações financeiras** usa `analyticsDataRevisionProvider` (o hook no `FinanceStore` fica como integração futura).
7. **Trimestre** suportado na consulta (`granularity=quarter`) e exposto no seletor apenas na aba Fluxo de Caixa (Despesas e Dívidas/Cartões ainda não estão prontas, §0.2).

## 4. Parâmetros iniciais adotados

- Período padrão: **mês atual** (Visão Geral) / **últimos 12 meses** (Fluxo de Caixa, §4.5) — via `DashboardFilterState.defaults`.
- Granularidade padrão: **mensal**; comparação padrão: **sem comparação**.
- Contas monetárias (saldo): `checking` + `cash` (mantido da Fase 0).

## 5. Pendências

1. **Backend em execução na porta 8000 precisa ser reiniciado** para servir os novos endpoints (`/analytics/flow-series`, `/analytics/balance-series`, `/analytics/filter-options`); o processo atual roda o código da Fase 1 (verificado: `/analytics/filter-options` retorna 404). Smoke test com dados reais passou na porta 8001.
2. Hook de invalidação no `FinanceStore` (após `flush`) → `analyticsDataRevisionProvider` (integração futura).
3. Drill-down em pontos do gráfico §6.2 (barra/ponto → transações do intervalo) e "detalhamento da posição" do §6.3 ficam como refinamento de interação; o drill-down por categoria e por período já está funcional.
4. Falhas pré-existentes em `transaction_recurrence_test.dart` e `web/json_export_test.dart` (não relacionadas à Fase 2).

## 6. Próximo passo

Fase 3 — Dívidas e Cartões (§9, §12.2, §12.3), após resolver as decisões pendentes §17.4 casos 3 e 7a.
