# Dashboard — Fase 3: Relatório de conclusão

**Data:** 2026-11-18 · **Escopo:** §15 Fase 3 (Dívidas e Cartões) · **Resultado:** aceite (ver pendências).

## 1. Critérios de aceite × testes nomeados

| Critério (§15 Fase 3 / entregas) | Teste nomeado | Status |
|---|---|---|
| Definição canônica de empréstimo (principal, juros, amortização, encargos, desembolso) — reconciliação `prestação = amortização + juros + encargos` | `DebtCanonicalTest::test_installment_reconciles_principal_interest_fees` | ✅ |
| `origem` informado × calculado em parcelas | `DebtCanonicalTest::test_origem_informado_vs_calculado` | ✅ |
| Desembolso não é receita econômica; saldo devedor deriva do cronograma | `DebtCanonicalTest::test_disbursement_is_not_economic_income` | ✅ |
| Saldo devedor consolidado e por contrato; principal em aberto | `DebtBalanceTest::test_consolidated_and_per_contract_outstanding` | ✅ |
| Posição prevista × realizada | `DebtBalanceTest::test_position_prevista_vs_realizada` | ✅ |
| Juros/amortização/encargos por mês com `origem` e % de juros | `DebtCompositionTest::test_amortization_interest_fees_by_month_with_origem` | ✅ |
| Abertura ausente ≠ zero → `origem=nao_informado` + ocorrência de qualidade | `DebtCompositionTest::test_composicao_nao_informada_when_breakdown_absent` | ✅ |
| Parcelas futuras por mês | `DebtFutureScheduleTest::test_future_installments_by_month` | ✅ |
| Comprometimento da renda + denominador zero não calculável (§17.2) | `DebtIncomeCommitmentTest::test_commitment_and_zero_denominator` | ✅ |
| Custos financeiros acumulados e relativos à renda | `FinancialCostsTest::test_accumulated_and_relative_to_income` | ✅ |
| Abrir contrato e parcela (drill-down) | `LoanDrillDownTest::test_open_contract_and_installment` | ✅ |
| Pagamento parcial + transporte de saldo (§17.4 caso 2) | `InvoiceTest::test_partial_payment_carries_balance` | ✅ |
| Pagamento a maior → crédito (§17.4 caso 3) | `InvoiceTest::test_overpayment_creates_credit` | ✅ |
| Evolução de faturas sem dupla contabilização (§9.6) | `InvoiceTest::test_invoice_evolution_no_double_count` | ✅ |
| Estorno de cartão reduz despesa no mês do estorno (§17.4 caso 4) | `RefundCanonicalTest::test_refund_reduces_expense_in_refund_month` | ✅ |
| Caso 7a: serviço continuado distribuído × bem total na compra | `InstallmentCompetenceTest::test_continued_service_distributes_expense`, `test_good_recognizes_total_at_purchase` | ✅ |
| Contrato de isolamento com dois usuários (dívidas/faturas) | `TwoUserContractPhase3Test::test_no_cross_user_leak_in_debt_and_invoices` | ✅ |
| Contrato HTTP (endpoints `/analytics/*` da Fase 3) | `AnalyticsPhase3EndpointTest` (9) | ✅ |
| Modelos tipados + `DebtQuery` imutável (Flutter) | `debt_cards_test.dart` (2) | ✅ |
| Aba "Dívidas e Cartões" renderiza indicadores e gráficos | `debt_cards_test.dart::aba Dívidas e Cartões renderiza…` | ✅ |

**Backend:** 125 testes OK (98 anteriores + 27 novos).
**Flutter:** 95 testes OK (+3 novos); 2 falhas pré-existentes não relacionadas
(`transaction_recurrence_test.dart`, `web/json_export_test.dart` — as mesmas da Fase 2).
**`flutter analyze`:** 0 erros; 1 aviso novo removido no decorrer da fase; resta 1
aviso pré-existente (`statement_import_test.dart`).

## 2. Migrations aplicadas (aprovadas pelo autor, §0.3)

Registradas antes de aplicar, conforme decisões do autor:

1. **`loan_installments.origem`** `varchar(16) NOT NULL DEFAULT 'informado'` — `informado` | `calculado` (§12.3, V3-6).
2. **`loan_installments.fees_amount_cents`** `bigint NOT NULL DEFAULT 0` — encargos/tarifas separados, para a reconciliação `amortização + juros + encargos = prestação` (§9.3).
3. **`transactions.is_continued_service`** `boolean NOT NULL DEFAULT false` — critério explícito/determinístico "serviço continuado × bem" (§17.4 caso 7a).
4. **`transactions.refund_of_transaction_id`** `integer` — vínculo explícito do estorno à compra original (§17.4 caso 4).

`lib/domain/schema.g.dart` regenerado e overlays de UI (`finance_module.dart`)
atualizados. Nenhum registro existente foi reescrito; os campos novos são
tratados com `COALESCE`/default seguro na camada analítica.

## 3. Definições canônicas (Fase 3)

### Empréstimo (§12.3, §17.1, caso 10)
- **Principal contratado** = `loan_contracts.total_amount_cents`.
- **Amortização** (`principal_amount_cents`) reduz o passivo; **juros**
  (`interest_amount_cents`) e **encargos** (`fees_amount_cents`) são despesa
  financeira, nunca despesa de consumo.
- **Prestação** = `total_amount_cents` e reconcilia com `amortização + juros +
  encargos` (§19.2).
- **Desembolso** = aumenta caixa e passivo, **não** é receita econômica; o saldo
  devedor deriva do cronograma (contrato + parcelas), não de uma transação de
  desembolso.
- **Pago** = `status IN ('paid','historical_paid')` ou `transaction_id` vinculado.
  A data de pagamento usada para "realizado" é a data do lançamento vinculado;
  para pagamentos históricos (sem lançamento), aproxima-se pela data de vencimento
  (parâmetro documentado).
- **Saldo devedor (obrigação remanescente)** = Σ `total_amount_cents` das parcelas
  não pagas (computável sem abertura). **Principal em aberto** =
  `total_amount_cents − Σ amortização paga`, disponível apenas com abertura
  informada/calculada; caso contrário, `indisponível` (§12.6).

### Cartão (§12.2, §9.6/§9.7, casos 2–4)
- **Pagamento parcial (caso 2):** caixa = valor efetivamente pago; o saldo
  remanescente permanece obrigação e é **transportado** para a fatura seguinte
  (`carried_to_next_cents`).
- **Pagamento a maior/crédito (caso 3):** o excedente vira **crédito**
  (`credit_to_next_cents`) que abate a fatura seguinte; não reabre períodos, não
  gera despesa negativa.
- **Estorno (caso 4):** transação `expense` com `refund_of_transaction_id`
  apontando a compra original → reduz a despesa econômica na **competência do
  estorno** (valor negativo em `v_economic_events`), na categoria original; não
  reabre o período da compra.
- **Fechamento (reconciliação §19.2):** `saldo anterior + compras + encargos −
  créditos − pagamentos = saldo devido`; compras e pagamentos são séries
  distintas (nunca duas despesas econômicas).

### Parceladas (§17.4 casos 7/7a)
- **Regra geral (bem/durável):** despesa econômica pelo **total** (sem juros) na
  data da compra (`v_economic_events` reconhece o total no primeiro lançamento do
  `purchase_group_id`).
- **Exceção (serviço continuado, `is_continued_service=true`):** despesa
  **distribuída** pelos vencimentos das parcelas.

## 4. Entregues

### Backend (`analytics.py`, `analytics_api.py`)
- `v_economic_events` reescrita com estorno (caso 4) e competência de parceladas
  (casos 7/7a) — classificação canônica, não `CASE` por widget (§12.0).
- View canônica **`v_debt_installments`** (parcela + contrato + instituição +
  abertura + `origem` + flag `is_paid` + `paid_date`).
- Motor de qualidade ampliado: `composicao_nao_informada` e `composicao_estimada`
  (§12.3).
- Métodos novos em `AnalyticsRepository`: `debt_summary`, `debt_evolution`,
  `debt_composition`, `debt_future_schedule`, `debt_income_commitment`,
  `financial_costs`, `invoice_evolution`, `invoice_composition`, `invoices`,
  `loan_contracts`, `loan_installments`.
- Endpoints: `/analytics/debt-summary`, `/debt-evolution`, `/debt-composition`,
  `/debt-future-schedule`, `/debt-income-commitment`, `/financial-costs`,
  `/invoice-evolution`, `/invoice-composition`, `/invoices`, `/loan-contracts`,
  `/loan-installments`.

### Flutter
- `domain/analytics_models.dart`: `DebtSummary`, `DebtEvolution`,
  `DebtComposition`, `DebtFutureSchedule`, `DebtCommitment`, `FinancialCosts`,
  `InvoiceEvolution`, `InvoiceComposition`, `InvoiceListItem`,
  `LoanContractSummary`, `LoanInstallment`, `DebtOrigem`.
- `domain/dashboard_filters.dart`: `DebtQuery` (chave imutável, igualdade por
  valor, §18.2).
- `application/analytics_repository.dart` + infra web/stub; `analytics_providers.dart`
  com `debtQueryProvider`, `debtLoanIdsProvider` e providers por métrica.
- `presentation/widgets/dashboard/debt_cards_section.dart`: aba **Dívidas e
  Cartões** com KPIs (§9.1) e os seis gráficos (§9.2–§9.7), consumindo os
  endpoints. Drill-down de contrato → parcelas e de fatura → composição.
- `dashboard_page.dart`: terceira aba exibida; `DashboardTabBar` agora rola
  horizontalmente (corrige overflow mobile com 3 abas, §14.10).

## 5. Parâmetros iniciais adotados

- **Saldo devedor** = obrigação remanescente (Σ parcelas não pagas), por ser
  computável sem abertura. "Principal em aberto" é exibido quando há abertura.
- **Renda de referência (comprometimento §9.5)** = receitas econômicas
  (competência) do mês. A seleção bruta/líquida/disponível por recorrência e
  variabilidade fica como refinamento (§9.5).
- **Custos financeiros realizados** atribuídos pela data de pagamento
  (lançamento vinculado; data de vencimento para histórico).
- **Horizonte de parcelas futuras** = 12 meses (§9.4).
- **Período da aba** = reutiliza o filtro global (não força "últimos 12 meses"
  automaticamente); o usuário seleciona o preset "Últimos 12 meses" (§16).

## 6. Desvios / decisões (registradas)

1. **Encargos de cartão** (juros rotativo/multa na fatura) não têm flag no schema
   e não foram autorizados por §0.3; `charges_cents` permanece 0 na composição da
   fatura até haver representação. Documentado como pendência (não estimado).
2. **Composição das prestações (§9.3)** renderizada com colunas agrupadas + linha
   (via `FinancialCombinedChart` existente) em vez de colunas empilhadas — o
   contrato numérico é idêntico; empilhamento visual é refinamento de apresentação.
3. **`interest_rate`** nos dados reais usa vírgula decimal (`"1,52"`); a
   materialização não converte (coluna `decimal`), logo a taxa fica `NULL` na
   camada analítica e a abertura nunca é "calculada" automaticamente (a abertura
   calculada depende de um campo de sistema de amortização inexistente). Registrado.
4. **Desembolso** não tem tipo transacional dedicado no schema (era "tratamento
   pendente" na Fase 0); o saldo devedor deriva do cronograma, sem exigir a
   transação de desembolso.

## 7. Pendências (fases seguintes)

1. Estorno fora do cartão (§17.4 caso 5) → Fase 4.
2. Despesa a pagar fora do cartão (§17.4 caso 9) → Fase 4.
3. Ativos líquidos / reserva de emergência (§17.4 caso 11) → Fase 6.
4. Representação de encargos de cartão na fatura (flag não autorizada em §0.3).
5. Seleção de renda de referência (bruta/líquida/disponível) e filtro local por
   contrato na UI (§9.3/§9.5) como refinamento.
6. Hook de invalidação no `FinanceStore` → `analyticsDataRevisionProvider`
   (herdado da Fase 2).

## 8. Smoke test com dados reais

- Saldo devedor consolidado (2026-11-18): **R$ 212.744,57** (7 contratos);
  prestações do mês **R$ 3.888,32**; comprometimento **50,51%**.
- Evolução 2026-11: realizado R$ 214.077,65 × previsto R$ 212.372,18 (diferença =
  parcelas vencidas ainda não pagas).
- Composição das prestações: `origem = nao_informado` (abertura ausente nos 614
  registros reais) — exibido como "abertura não informada", nunca como zero.
- Custos financeiros realizados: R$ 0 (juros/encargos só computáveis com abertura).
