# Dashboard — Fase 6: Relatório de conclusão (Patrimônio e reserva de emergência)

**Data:** 2026-11-18 · **Escopo:** §15 Fase 6 (Patrimônio e reserva de emergência) · **Resultado:** aceite (ver pendências).

## 1. Migrations propostas e aplicadas (registradas antes de aplicar, §0.3)

Conforme a autorização explícita da tarefa (§0.3, §8, §18.3 + decisão 11b do autor):

1. **`asset_valuation`** (tabela nova) — avaliação datada de ativo não monetário
   ou investimento, com **fonte** (`source`) e **data de referência**
   (`reference_date`), mais `account_id` (opcional, para investimentos que são
   contas), `name`, `asset_type` (`investment`|`vehicle`|`real_estate`|`other`),
   `value_cents`, `created_at`/`updated_at`/`deleted_at`. É dado de origem, não
   snapshot de saldo (§18.3, V3-4).
2. **`accounts.is_emergency_reserve`** `boolean NOT NULL DEFAULT false` — flag
   explícita de designação da reserva de emergência (§17.4 caso 11b = A).

`database/financas_schema_v2.dbml` atualizado, `lib/domain/schema.g.dart`
regenerado (`tool/generate_schema.dart`) e overlays de UI em
`lib/domain/finance_module.dart` adicionados (`is_emergency_reserve` em
`accounts`; módulo `asset_valuation`). Nenhum registro existente foi reescrito;
a camada analítica é derivada/reconstruível (o `.data/analytics.sqlite3` foi
regenerado manualmente para materializar as novas estruturas — ver desvio 2).

## 2. Critérios de aceite × testes nomeados

| Critério (§15 Fase 6 / entregas) | Teste nomeado | Status |
|---|---|---|
| `asset_valuation` com fonte e data de referência | `AssetValuationTest::test_valuation_has_source_and_reference_date` | ✅ |
| Avaliação datada = mais recente até a data (não soma) | `AssetValuationTest::test_valuation_is_latest_at_reference_date` | ✅ |
| Composição só inclui classes com dados (§8.3) | `AssetValuationTest::test_asset_composition_includes_only_classes_with_data` | ✅ |
| PL = ativos − passivos (§8.1) | `NetWorthTest::test_net_worth_equals_assets_minus_liabilities` | ✅ |
| **Posição no fechamento, nunca soma de fechamentos de meses diferentes** (§12.4/§8.2) | `NetWorthTest::test_evolution_is_position_not_sum_of_closings` | ✅ |
| Variação do PL = fechamento atual − fechamento anterior (§8.5) | `NetWorthTest::test_net_worth_variation_is_closing_difference` | ✅ |
| Passivos sem dupla contagem (§8.4) | `NetWorthTest::test_liability_composition_no_double_count` | ✅ |
| Ativos líquidos elegíveis = checking + cash + investimento (11a) | `EmergencyReserveTest::test_eligible_liquid_assets_checking_cash_investment` | ✅ |
| Reserva designada via flag `is_emergency_reserve` (11b) | `EmergencyReserveTest::test_designated_reserve_via_flag` | ✅ |
| Fallback para ativos líquidos quando não designada | `EmergencyReserveTest::test_reserve_falls_back_to_liquid_when_not_designated` | ✅ |
| Bases essencial × padrão de consumo | `EmergencyReserveTest::test_essential_vs_consumption_reference` | ✅ |
| Métrica em meses + horizonte configurável (6/12) | `EmergencyReserveTest::test_reserve_in_months_and_horizon` | ✅ |
| Denominador zero → não calculável (§17.2) | `EmergencyReserveTest::test_zero_denominator_not_calculable` | ✅ |
| Contrato de isolamento com dois usuários (§18.6) | `TwoUserContractPhase6Test::test_no_cross_user_leak_in_net_worth_and_reserve` | ✅ |
| Contrato HTTP (endpoints da Fase 6) | `AnalyticsPhase6EndpointTest` (5) | ✅ |
| Medição de desempenho §18.3 | `PositionPerformanceTest::test_position_query_p95_recorded` | ✅ |
| Modelos tipados (parsing) | `net_worth_dashboard_test.dart::modelos da Fase 6…` | ✅ |
| Aba Patrimônio renderiza §8.1–§8.5 | `net_worth_dashboard_test.dart::aba Patrimônio renderiza…` | ✅ |
| Card da reserva §5.2 | `net_worth_dashboard_test.dart::card da reserva…` | ✅ |

**Backend:** 198 testes OK (178 anteriores + 20 novos: 14 em `test_analytics_phase6.py`
+ 5 em `test_analytics_api_phase6.py` + 1 em `test_performance_phase6.py`).
**Flutter:** 102 testes OK (+3 novos); 2 falhas pré-existentes não relacionadas
(`transaction_recurrence_test.dart`, `web/json_export_test.dart` — as mesmas das
Fases 2 a 5).
**`dart analyze` (lib+test):** 0 erros / 0 avisos nos arquivos da fase (verificado
durante a fase; o pub cache efêmero do sandbox foi reinicializado ao final, e a
suíte `flutter test` — que compila todo o código — é a verificação autoritativa).

## 3. Medição de desempenho das consultas de posição (§18.3)

Volume de referência **50.000 transações/usuário**, série mensal de posição dos
últimos 24 meses (`net_worth_evolution`), 31 execuções:

- **p95 = 178,16 ms** · p50 = 169,39 ms · média = 170,93 ms.

**Critério (500 ms no p95) NÃO atingido → `account_balance_snapshot` e
`debt_balance_snapshot` NÃO foram implementados** (apenas a medição, conforme
§18.3 e §0.4).

Nota de engenharia: a primeira medição (antes de otimizar) marcou p95 ≈ 1882 ms
porque a posição re-executava a agregação de transações a cada fechamento
(24×). A reconstrução direta foi refatorada para pré-computar os insumos de
posição **uma única vez** (`_precompute_positions`) e derivar cada fechamento em
memória — “consultas acumuladas indexadas” (§18.3) — reduzindo o p95 em ~10,5×.

## 4. Definições canônicas (Fase 6)

### Ativos (§8.3) — posição na data de referência
- **Dinheiro e contas** = saldo de `checking` + `cash` (inicial + fluxos até a data).
- **Investimentos** = contas `investment` (avaliação mais recente ≤ data via
  `asset_valuation.account_id`, senão `initial_balance_cents`) + avaliações
  `investment` sem conta.
- **Veículos / Imóveis / Outros ativos** = avaliação mais recente (≤ data) por
  identidade de ativo (`asset_type` + `name`), via `asset_valuation`.

### Passivos (§8.4) — posição na data de referência
- **Empréstimos e financiamentos** = Σ parcelas não pagas até a data (cronograma
  canônico `v_debt_installments`).
- **Cartões de crédito** = saldo em aberto das faturas fechadas ≤ data
  (encadeamento de saldo anterior + compras − crédito − pagamentos aplicados ≤ data).
- **Outras obrigações** = Σ parcelas de compra/reembolso não pagas até a data.

### Reserva de emergência (§5.2, §17.4 caso 11)
- **Ativos líquidos elegíveis** = `checking` + `cash` + `investment` (11a).
- **Reserva designada** = Σ saldo das contas com `is_emergency_reserve = true` (11b).
- **Reserva efetiva** = designada se houver alguma conta sinalizada; senão,
  fallback para os ativos líquidos elegíveis (`reserve_source` `designada`|`liquida`).
- **Referências de despesa** (média mensal dos últimos `RESERVE_REFERENCE_MONTHS`
  meses): **gastos essenciais** (categorias de 1º nível essenciais) e **padrão de
  consumo** (toda despesa econômica). **Métrica em meses** = reserva / despesa de
  referência (não calculável se denominador ≤ 0); **meta** = despesa × horizonte
  (6/12 meses) e **cobertura da meta** = reserva / meta.

## 5. Entregues

### Backend (`analytics.py`, `analytics_api.py`)
- `analytics.py`: constantes de Fase 6 (`LIQUID_ACCOUNT_TYPES`,
  `RESERVE_REFERENCE_MONTHS`, `ESSENTIAL_TOP_LEVEL_CATEGORIES`) e métodos novos em
  `AnalyticsRepository` — `net_worth_summary`, `net_worth_evolution`,
  `net_worth_variation`, `asset_composition`, `liability_composition`,
  `emergency_reserve`, com helpers `_precompute_positions`, `_asset_values`,
  `_liability_values`, `_latest_valuations_by_asset`, `_card_outstanding`,
  `_purchase_outstanding`, `_monthly_expense_average`, `_essential_category_ids`.
- `analytics_api.py`: endpoints `GET /analytics/{net-worth-summary,
  net-worth-evolution,net-worth-variation,asset-composition,liability-composition,
  emergency-reserve}`.

### Flutter
- `domain/analytics_models.dart`: `NetWorthSummary`, `NetWorthEvolution(Point)`,
  `NetWorthVariation(Point)`, `AssetCompositionItem`, `EmergencyReserve`,
  `ReserveReference`.
- `application/analytics_repository.dart` + infra web/stub: métodos da Fase 6.
- `application/analytics_providers.dart`: `reserveHorizonProvider` (Notifier
  6/12) e providers por métrica (`netWorthSummary`, `netWorthEvolution`,
  `netWorthVariation`, `assetComposition`, `liabilityComposition`,
  `emergencyReserve`).
- `presentation/widgets/dashboard/net_worth_section.dart`: aba **Patrimônio**
  (§8.1 KPIs, §8.2 evolução, §8.3/§8.4 composições, §8.5 variação em colunas
  divergentes).
- `presentation/widgets/dashboard/emergency_reserve_card.dart`: card §5.2 com
  seletor de horizonte 6/12 e as duas bases de referência.
- `presentation/pages/dashboard_page.dart`: quinta aba **Patrimônio**; Visão
  Geral ganha o card **Reserva de emergência**.

## 6. Parâmetros iniciais adotados (ajustáveis)

- **Investimentos = liquidez imediata** por padrão (sem campo de liquidez
  autorizado; veículos/imóveis/outros sempre excluídos).
- **Gastos essenciais** = categorias de 1º nível `{Alimentação, Moradia,
  Transporte, Saúde, Educação, Família e filhos, Impostos e taxas}`.
- **Meses de referência da despesa** = 3.
- **Horizonte da reserva** = 6 meses (selecionável 6/12).
- **Fallback da reserva** = ativos líquidos quando nada é designado.

## 7. Desvios / decisões (registradas)

1. **Liquidez de investimentos** — a regra 11a exige “resgate D+0/D+1”, mas não
   há campo de liquidez em `accounts` e nenhuma migration foi autorizada (§0.3).
   Adotou-se o parâmetro “todo investimento é tratado como liquidez imediata”;
   a distinção de resgate longo fica pendente de um campo futuro (`liquidity`).
2. **Reconstrução manual da camada analítica** — a mudança de schema no DBML não
   altera a revisão do estado financeiro (`current_revision()`), logo
   `ensure_analytics()` não reconstrói sozinho. O `.data/analytics.sqlite3` foi
   apagado para materializar `asset_valuation`/`is_emergency_reserve`
   (idempotente; ver nota da Fase 5, desvio 3).
3. **Conta `payroll`** — o tipo `payroll` (registro “Folha de pagamento”) não é
   ativo monetário/investimento e foi excluído dos ativos (documentado).

## 8. Smoke test com dados reais (2026-11-18, backend na porta 8001)

- Patrimônio líquido: **R$ −220.695,00** (ativos **R$ 1.000,43** − passivos
  **R$ 221.695,43**); relação passivos/ativos **22.160,01%**.
- Composição dos ativos: apenas **Dinheiro e contas** (R$ 1.000,43) — não há
  investimentos/veículos/imóveis cadastrados.
- Composição dos passivos: **Empréstimos** R$ 214.077,65 + **Outras obrigações**
  R$ 7.617,78 (sem cartões).
- Reserva: líquida **R$ 1.000,43** (não designada); essencial **R$ 1.316,21/mês**
  → cobertura **0,76 meses**; consumo **R$ 8.102,84/mês** → **0,12 meses**.

## 9. Pendências

1. **Backend na porta 8000 precisa ser reiniciado** para servir os novos
   endpoints (o processo persistente roda o código da Fase 5 — verificado:
   `/analytics/net-worth-summary` retorna 404). O sandbox desta sessão isola o
   processo em outro namespace de PID, impedindo o restart por aqui; comando:
   `backend/.venv/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8000`.
   Smoke test dos novos endpoints passou na porta 8001.
2. Hook de invalidação no `FinanceStore` → `analyticsDataRevisionProvider`
   (herdado da Fase 2).
3. Campo de liquidez de investimentos (desvio 1) e UI de designação da reserva
   já exposta no módulo `accounts` (flag editável) — validação de usabilidade.
4. Falhas pré-existentes em `transaction_recurrence_test.dart` e
   `web/json_export_test.dart` (não relacionadas à Fase 6).

## 10. Próximo passo

Fase 7 — Consumo e preços, outliers estatísticos (§19.1) e exportações
PDF/XLSX/imagem (§20).
