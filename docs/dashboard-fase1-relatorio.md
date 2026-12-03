# Dashboard — Fase 1: Relatório de conclusão

**Data:** 2026-11-17 · **Escopo:** §15 Fase 1 · **Resultado:** aceite (ver pendências).

## 1. Critérios de aceite × testes

| Critério (§15 / entregas) | Teste nomeado | Status |
|---|---|---|
| Saldo disponível como **posição** (data de referência + nº de contas) | `BalancePositionTest::test_available_balance_is_position_with_account_count` | ✅ |
| Ausência de contas monetárias → "sem informação" | `BalancePositionTest::test_available_balance_without_monetary_accounts` | ✅ |
| Receitas/despesas/resultado como **fluxos** + taxa do regime (competência) | `FlowSummaryTest::test_competencia_flow_and_tax` | ✅ |
| Taxa do regime em caixa (superávit) sem duplicar compra no cartão | `FlowSummaryTest::test_caixa_flow_and_tax` | ✅ |
| Taxa "não calculável" com denominador zero (§17.2) | `FlowSummaryTest::test_tax_not_calculable_when_no_income` | ✅ |
| Evolução mensal de receitas × despesas (preenche meses, zero confirmado) | `FlowEvolutionTest::test_monthly_buckets_fill_zero_months` | ✅ |
| Transações excluídas (soft delete) fora dos totais | `FlowEvolutionTest::test_deleted_transactions_are_excluded` | ✅ |
| Saldo consolidado = posição no fechamento (não soma) | `BalanceEvolutionTest::test_monthly_closing_balance_is_position_not_sum` | ✅ |
| Transferência entre contas próprias com efeito líquido zero no saldo | `BalanceEvolutionTest::test_transfer_between_own_accounts_nets_zero` | ✅ |
| Top categorias reconciliam com o total e incluem "Sem categoria" | `ExpenseByCategoryTest::test_reconciles_total_and_includes_uncategorized` | ✅ |
| Cobertura: sem informação / zero confirmado / parcial (§12.7) | `CoverageTest::test_sem_informacao_before_tracking` etc. (3) | ✅ |
| Contrato de isolamento com dois usuários nas consultas da fase | `TwoUserContractPhase1Test::test_no_cross_user_leak_in_phase1_queries` | ✅ |
| Endpoints `/analytics/*` (contrato HTTP + validação de regime/data) | `test_analytics_api.py::AnalyticsEndpointTest` (11) | ✅ |
| Modelos tipados + propagação de regime nos providers (Flutter) | `test/dashboard_test.dart` | ✅ |

Backend: **32 testes OK** (7 da Fase 0 + 25 novos). Flutter: **14 testes OK** (`dashboard_test.dart`, `widget_test.dart`, `table_controls_test.dart`). `dart analyze` em `lib`/`test`: **0 erros**.

## 2. Entregues

### Backend
- `backend/app/analytics.py` — métodos novos em `AnalyticsRepository`: `available_balance()` (posição), `flow_summary()` (fluxos + taxa), `flow_evolution()` (mensal), `balance_evolution()` (fechamento), `expense_by_category()`, `transactions()` (drill-down), `quality_summary()` e cobertura §12.7 (`_coverage_state`).
- Filtro `deleted_at` adicionado às views `v_economic_events`, `v_cash_events`, `v_account_balance` (soft delete fora dos totais).
- `backend/app/analytics_api.py` — endpoints `GET /analytics/{balance,flows,flow-evolution,balance-evolution,expense-by-category,transactions,quality-summary}`; `user_id` fixo (1) via `AnalyticsRepository(1, conn)`; validação de regime (`competencia|caixa`) e datas ISO.
- `backend/app/main.py` — `app.include_router(analytics_router)`.

### Flutter
- `lib/domain/analytics_models.dart` — modelos tipados (`BalancePosition`, `FlowSummary`, `MonthlyFlow`, `BalancePoint`, `CategoryBreakdown`, `TransactionRow`, `CoverageInfo`, `QualitySummary`, `AnalyticsRegime`).
- `lib/application/analytics_repository.dart` + `lib/infrastructure/analytics_repository_{web,stub}.dart` — cliente (fetch JS no web; stub em memória fora da web).
- `lib/application/analytics_providers.dart` — providers Riverpod (`analyticsRepositoryProvider`, `analyticsRegimeProvider`, `nowProvider` e `FutureProvider`s por métrica).
- Design System (`lib/presentation/widgets/dashboard/`): `DashboardHeader`, `DashboardTabBar`, `FinancialKpiCard`, `FinancialChartCard`, `ChartLegend`, `ChartEmptyState`/`CoverageBadge`, `FinancialLineChart` (fl_chart), `FinancialBarChart`.
- `lib/presentation/pages/dashboard_page.dart` — aba **Visão Geral** (única exibida): 4 KPIs + evolução receitas×despesas + principais categorias + saldo consolidado + banner de qualidade.
- `lib/main.dart` — `ProviderScope`; `home_page.dart` atualizado.
- Dependências novas: `flutter_riverpod` e `fl_chart` (autorizadas por §3.3/§13.1).

## 3. Desvios / decisões (registradas)

1. **Saldo consolidado (§6.3)** entregue na aba Visão Geral (a aba Fluxo de Caixa não está pronta; §0.2 proíbe exibir abas inacabadas). O "saldo por conta" fica para a Fase 2.
2. **Categorias de despesa (§5.4)** sempre em regime econômico: categorias são econômicas por natureza (pagamento de fatura, p.ex., não tem categoria de consumo). O total reconcilia com a despesa econômica do KPI no regime competência.
3. **Renderizadores**: `fl_chart` usado nas linhas (`FinancialLineChart`); o ranking horizontal de categorias usa barras proporcionais próprias (`FinancialBarChart`) por serem mais acessíveis que a rotação do `fl_chart`.
4. **Filtro de regime** é o único filtro essencial exposto na Fase 1 (demais filtros são da Fase 2).
5. **Drill-down**: endpoint `/analytics/transactions` pronto; a navegação agregado→lançamentos completa entra nas fases 2+.

## 4. Parâmetros iniciais adotados

- Regime padrão: **competência**.
- Posição de saldo na **data de hoje** (`reference_date`); contas monetárias = `checking` + `cash`.
- Períodos: KPIs e categorias = **mês atual**; evolução de fluxo = **últimos 6 meses**; saldo consolidado = **últimos 12 meses** (§16).
- Recebimentos de caixa "elegíveis" (denominador da taxa de caixa) = todos os inflows, sem exclusões por ora.

## 5. Pendências

1. `user_id` no caminho de escrita (registros JSON) ainda vazio (Fase 0, follow-up).
2. Drill-down completo, filtros avançados e comparação temporal → Fases 2+.
3. "Saldo por conta" (§6.3) → Fase 2.

## 6. Próximo passo

Fase 2 — filtros (essenciais, avançados e locais), granularidades, comparação temporal e drill-down até transações.
