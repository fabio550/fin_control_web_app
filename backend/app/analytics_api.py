"""Endpoints de analytics do dashboard (Fases 1 e 2).

Consomem a camada analítica materializada (`analytics.py`) e expõem as
métricas do dashboard com isolamento estrutural por `user_id` (§18.6). O
`user_id` é fixo (1) enquanto não há autenticação; o repositório o recebe na
construção e nenhuma query aceita `user_id` como parâmetro.

Fase 2: filtros tipados (listas separadas por vírgula), granularidade
(§4.2), comparação temporal (§4.3) e validação dos contratos de
aplicabilidade por métrica (§4.4) — posições rejeitam filtros de categoria,
contraparte, tag, tipo e situação.
"""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Query

from .analytics import AnalyticsRepository, ensure_analytics
from .projection import scenario_from_params

router = APIRouter(prefix='/analytics', tags=['analytics'])

Regime = Literal['competencia', 'caixa']
Granularity = Literal['day', 'week', 'month', 'quarter', 'year']
Comparison = Literal['none', 'previous_period', 'previous_year']


def get_repository():
    conn = ensure_analytics()
    try:
        yield AnalyticsRepository(1, conn)
    finally:
        conn.close()


def _validate_range(start: date, end: date) -> None:
    if start > end:
        raise HTTPException(
            422, 'O início do período deve ser anterior ou igual ao fim.')


def _csv(value: str | None) -> list[str] | None:
    """Converte uma lista separada por vírgula (`1,2`) em lista de valores."""
    if not value:
        return None
    return [item for item in value.split(',') if item != '']


def _reject_incompatible(metric: str, **filters) -> None:
    """Rejeita filtros incompatíveis com a métrica (§4.4)."""
    incompatible = sorted(name for name, value in filters.items() if value)
    if incompatible:
        raise HTTPException(
            422, f'Filtros não aplicáveis a {metric}: {", ".join(incompatible)}.')


@router.get('/balance')
def available_balance(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.available_balance()


@router.get('/flows')
def flows(
    regime: Regime = Query('competencia'),
    start: date = Query(...),
    end: date = Query(...),
    comparison: Comparison = Query('none'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.flow_summary(
        regime, start.isoformat(), end.isoformat(), comparison=comparison,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/flow-evolution')
def flow_evolution(
    regime: Regime = Query('competencia'),
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.flow_evolution(
        regime, start.isoformat(), end.isoformat(), granularity=granularity,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/flow-series')
def flow_series(
    regime: Regime = Query('competencia'),
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    comparison: Comparison = Query('none'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.flow_series(
        regime, start.isoformat(), end.isoformat(), granularity=granularity,
        comparison=comparison, account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/balance-evolution')
def balance_evolution(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.balance_evolution(start.isoformat(), end.isoformat(),
                                  account_ids=_csv(account_ids))


@router.get('/balance-series')
def balance_series(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    comparison: Comparison = Query('none'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    _reject_incompatible(
        'saldo (posição)', category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        types=_csv(types), statuses=_csv(statuses))
    return repo.balance_series(
        start.isoformat(), end.isoformat(), granularity=granularity,
        comparison=comparison, account_ids=_csv(account_ids))


@router.get('/expense-by-category')
def expense_by_category(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.expense_by_category(
        start.isoformat(), end.isoformat(), account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/transactions')
def transactions(
    start: date = Query(...),
    end: date = Query(...),
    type: str | None = Query(None),
    category_id: str | None = Query(None),
    account_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.transactions(
        start.isoformat(), end.isoformat(), type_filter=type,
        category_id=category_id, account_ids=_csv(account_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/filter-options')
def filter_options(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.filter_options()


@router.get('/quality-summary')
def quality_summary(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.quality_summary()


# ---- Fase 3: Dívidas e Cartões ----

@router.get('/debt-summary')
def debt_summary(
    reference_date: date | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.debt_summary((reference_date or date.today()).isoformat())


@router.get('/debt-evolution')
def debt_evolution(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    loan_ids: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.debt_evolution(
        start.isoformat(), end.isoformat(), granularity=granularity,
        loan_ids=_csv(loan_ids))


@router.get('/debt-composition')
def debt_composition(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    loan_ids: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.debt_composition(
        start.isoformat(), end.isoformat(), granularity=granularity,
        loan_ids=_csv(loan_ids))


@router.get('/debt-future-schedule')
def debt_future_schedule(
    reference_date: date | None = Query(None),
    months: int = Query(12, ge=1, le=60),
    loan_ids: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.debt_future_schedule(
        (reference_date or date.today()).isoformat(), months=months,
        loan_ids=_csv(loan_ids))


@router.get('/debt-income-commitment')
def debt_income_commitment(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.debt_income_commitment(
        start.isoformat(), end.isoformat(), granularity=granularity)


@router.get('/financial-costs')
def financial_costs(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    loan_ids: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.financial_costs(
        start.isoformat(), end.isoformat(), granularity=granularity,
        loan_ids=_csv(loan_ids))


@router.get('/invoice-evolution')
def invoice_evolution(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.invoice_evolution(
        start.isoformat(), end.isoformat(), granularity=granularity)


@router.get('/invoice-composition')
def invoice_composition(
    invoice_id: int = Query(...),
    repo: AnalyticsRepository = Depends(get_repository),
):
    result = repo.invoice_composition(invoice_id)
    if result is None:
        raise HTTPException(404, 'Fatura não encontrada.')
    return result


@router.get('/invoices')
def invoices(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.invoices()


@router.get('/loan-contracts')
def loan_contracts(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.loan_contracts()


@router.get('/loan-installments')
def loan_installments(
    loan_id: int = Query(...),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.loan_installments(loan_id)


# ---- Fase 4: Despesas, receitas por origem, projeção, alertas e CSV ----

@router.get('/expense-composition')
def expense_composition(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.expense_composition(
        start.isoformat(), end.isoformat(), granularity=granularity,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/income-composition')
def income_composition(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.income_composition(
        start.isoformat(), end.isoformat(), granularity=granularity,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/expense-by-nature')
def expense_by_nature(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.expense_by_nature(
        start.isoformat(), end.isoformat(), granularity=granularity,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/expense-by-counterparty')
def expense_by_counterparty(
    start: date = Query(...),
    end: date = Query(...),
    limit: int = Query(10, ge=1, le=100),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.expense_by_counterparty(
        start.isoformat(), end.isoformat(), limit=limit,
        account_ids=_csv(account_ids), category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))


@router.get('/budget-vs-actual')
def budget_vs_actual(
    start: date = Query(...),
    end: date = Query(...),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.budget_vs_actual(start.isoformat(), end.isoformat())


@router.get('/upcoming-due')
def upcoming_due(
    reference_date: date | None = Query(None),
    days: int = Query(30, ge=1, le=365),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.upcoming_due(
        (reference_date or date.today()).isoformat(), days=days)


@router.get('/cash-flow-forecast')
def cash_flow_forecast(
    reference_date: date | None = Query(None),
    days: int = Query(30, ge=1, le=365),
    scenario: Literal['base', 'otimista', 'pessimista'] = Query('base'),
    variable_income_cents: int = Query(0, ge=0),
    volatility_percent: int = Query(20, ge=0, le=100),
    repo: AnalyticsRepository = Depends(get_repository),
):
    sc = scenario_from_params(scenario, variable_income_cents,
                              volatility_percent)
    return repo.cash_flow_forecast(
        (reference_date or date.today()).isoformat(), days=days, scenario=sc)


@router.get('/cash-flow-backtest')
def cash_flow_backtest(
    cutoff_date: date | None = Query(None),
    days: int = Query(30, ge=1, le=365),
    scenario: Literal['base', 'otimista', 'pessimista'] = Query('base'),
    variable_income_cents: int = Query(0, ge=0),
    volatility_percent: int = Query(20, ge=0, le=100),
    repo: AnalyticsRepository = Depends(get_repository),
):
    sc = scenario_from_params(scenario, variable_income_cents,
                              volatility_percent)
    return repo.backtest_forecast(
        (cutoff_date or date.today()).isoformat(), days=days, scenario=sc)


@router.get('/alerts')
def alerts(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.alerts()


@router.get('/alert-rules')
def alert_rules(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.alert_rules()


@router.get('/quality-occurrences')
def quality_occurrences(repo: AnalyticsRepository = Depends(get_repository)):
    return repo.quality_occurrences_detail()


@router.get('/export/transactions.csv')
def export_transactions_csv(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    from fastapi.responses import Response

    _validate_range(start, end)
    csv_text = repo.export_transactions_csv(
        start.isoformat(), end.isoformat(), account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))
    return Response(
        content=csv_text, media_type='text/csv',
        headers={'Content-Disposition': 'attachment; filename="transactions.csv"'},
    )


# ---- Fase 6: Patrimônio e reserva de emergência ----

@router.get('/net-worth-summary')
def net_worth_summary(
    reference_date: date | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.net_worth_summary((reference_date or date.today()).isoformat())


@router.get('/net-worth-evolution')
def net_worth_evolution(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.net_worth_evolution(
        start.isoformat(), end.isoformat(), granularity=granularity)


@router.get('/net-worth-variation')
def net_worth_variation(
    start: date = Query(...),
    end: date = Query(...),
    granularity: Granularity = Query('month'),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.net_worth_variation(
        start.isoformat(), end.isoformat(), granularity=granularity)


@router.get('/asset-composition')
def asset_composition(
    reference_date: date | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.asset_composition((reference_date or date.today()).isoformat())


@router.get('/liability-composition')
def liability_composition(
    reference_date: date | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.liability_composition(
        (reference_date or date.today()).isoformat())


@router.get('/emergency-reserve')
def emergency_reserve(
    reference_date: date | None = Query(None),
    horizon_months: int = Query(6, ge=1, le=24),
    repo: AnalyticsRepository = Depends(get_repository),
):
    return repo.emergency_reserve(
        (reference_date or date.today()).isoformat(),
        horizon_months=horizon_months)


# ---- Fase 7: outliers estatísticos (§19.1) e exportações (§20) ----

@router.get('/outliers')
def outliers(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    return repo.outliers(
        start.isoformat(), end.isoformat(), account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types))


def _file_response(content: bytes, media_type: str, filename: str):
    from fastapi.responses import Response

    return Response(
        content=content, media_type=media_type,
        headers={'Content-Disposition': f'attachment; filename="{filename}"'},
    )


@router.get('/export/transactions.xlsx')
def export_transactions_xlsx(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    content = repo.export_transactions_xlsx(
        start.isoformat(), end.isoformat(), account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))
    return _file_response(
        content,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'transactions.xlsx')


@router.get('/export/transactions.pdf')
def export_transactions_pdf(
    start: date = Query(...),
    end: date = Query(...),
    account_ids: str | None = Query(None),
    category_ids: str | None = Query(None),
    counterparty_ids: str | None = Query(None),
    tag_ids: str | None = Query(None),
    types: str | None = Query(None),
    statuses: str | None = Query(None),
    repo: AnalyticsRepository = Depends(get_repository),
):
    _validate_range(start, end)
    content = repo.export_transactions_pdf(
        start.isoformat(), end.isoformat(), account_ids=_csv(account_ids),
        category_ids=_csv(category_ids),
        counterparty_ids=_csv(counterparty_ids), tag_ids=_csv(tag_ids),
        transaction_types=_csv(types), transaction_statuses=_csv(statuses))
    return _file_response(content, 'application/pdf', 'transactions.pdf')
