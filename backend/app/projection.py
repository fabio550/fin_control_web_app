"""Motor de projeções de caixa independente das visualizações (§6.6, §12.5).

Especificação própria do motor
------------------------------

**Entradas** (a partir da camada analítica materializada, por `user_id`):

1. **Saldo atual** — posição monetária realizada na *data de corte*: saldo
   inicial das contas monetárias (`checking`, `cash`) somado aos fluxos de caixa
   **realizados** (transações `confirmed`, não excluídas, com `date <= corte`).
2. **Recebimentos previstos** — recorrências de receita ativas e transações
   programadas de entrada (deduplicadas).
3. **Recorrências** — `recurring_transactions` ativas e não soft-deletadas,
   expandidas pela `frequency` (`monthly`/`weekly`/`yearly`) até o horizonte,
   respeitando `end_date`.
4. **Parcelas** — `loan_installments` e `purchase_installments` não pagas.
5. **Faturas a vencer** — `invoices` em aberto no horizonte.
6. **Pagamentos/transações programadas** — `transactions.status = 'pending'`.

**Premissas (parâmetros explícitos e reproduzíveis):**

- *Data de corte* (`cutoff_date`): separa **realizado** (posição/transações
  confirmadas com data <= corte) de **previsto** (eventos com data >= corte).
- **Vencido**: obrigações com vencimento < corte e não pagas **não** são
  projetadas (são sinalizadas pelo alerta "prestação vencida").
- **Cancelado**: `transactions.status = 'cancelled'` é excluído de tudo (§17.4
  caso 8).
- **Cenário** (`Scenario`): renda variável mensal esperada e volatilidade
  percentual, com direções `base`/`otimista`/`pessimista`. Renda variável entra
  como entrada mensal a partir do 1º dia do mês seguinte ao corte.
- **Deduplicação**: uma obrigação representada por mais de uma fonte (parcela +
  transação programada vinculada; fatura + compra no cartão; recorrência +
  lançamento gerado) conta **uma única vez**, pela chave canônica da fonte.

**Saídas:** contrato `CashFlowForecast` (§6.6) — série diária de saldo projetado,
saldo mínimo, saldo final, totais de entradas/saídas — acrescido de
`scenario`/`premises` (premissas), `cutoff_date` e `historical_series` (série
realizada, para a linha sólida). Projeções **nunca** entram em indicadores
históricos (§12.5); a série histórica deriva apenas de valores realizados.
"""
from __future__ import annotations

import calendar
import math
import sqlite3
from dataclasses import dataclass
from datetime import date, timedelta

MONETARY_ACCOUNT_TYPES = ('checking', 'cash')


@dataclass(frozen=True)
class ScheduleEvent:
    """Evento de caixa previsto, normalizado e deduplicado por fonte canônica."""

    kind: str            # fatura | parcela_emprestimo | parcela_compra | recorrente | programada
    flow: str            # 'expense' | 'income'
    date: str            # data ISO (AAAA-MM-DD)
    amount_cents: int    # sempre positivo
    entity_type: str     # tabela-fonte canônica (p/ dedupe)
    entity_id: int       # id canônico da fonte
    description: str = ''


@dataclass(frozen=True)
class Scenario:
    """Cenário com premissas explícitas de renda variável e volatilidade."""

    name: str = 'base'                         # base | otimista | pessimista
    variable_income_monthly_cents: int = 0     # renda variável mensal esperada
    volatility_percent: int = 0                # volatilidade percentual

    @property
    def direction(self) -> str:
        return self.name if self.name in ('otimista', 'pessimista') else 'base'

    def variable_income_cents(self) -> int:
        if self.variable_income_monthly_cents <= 0:
            return 0
        factor = {'otimista': 1.0 + self.volatility_percent / 100.0,
                  'pessimista': 1.0 - self.volatility_percent / 100.0}.get(
                      self.direction, 1.0)
        return _round_half_up(self.variable_income_monthly_cents * factor)

    @property
    def premises(self) -> dict:
        return {
            'variable_income_monthly_cents': self.variable_income_monthly_cents,
            'volatility_percent': self.volatility_percent,
            'direction': self.direction,
            'variable_income_cents_effective': self.variable_income_cents(),
            'cutoff_rule': ('realizado = posição monetária confirmada com data '
                            '<= corte; previsto = evento com data >= corte; '
                            'vencido não projetado; cancelado excluído'),
        }


BASE_SCENARIO = Scenario()


def otimista(monthly_cents: int, volatility_percent: int) -> Scenario:
    return Scenario('otimista', monthly_cents, volatility_percent)


def pessimista(monthly_cents: int, volatility_percent: int) -> Scenario:
    return Scenario('pessimista', monthly_cents, volatility_percent)


def scenario_from_params(name, variable_income_cents=0, volatility_percent=20):
    """Constrói um cenário a partir dos parâmetros do endpoint."""
    if name not in ('base', 'otimista', 'pessimista'):
        name = 'base'
    return Scenario(name=name,
                    variable_income_monthly_cents=int(variable_income_cents or 0),
                    volatility_percent=int(volatility_percent or 0))


def _round_half_up(x: float) -> int:
    return int(math.floor(x + 0.5)) if x >= 0 else int(math.ceil(x - 0.5))


def _days_in_month(year: int, month: int) -> int:
    return calendar.monthrange(year, month)[1]


def _add_months(d: date, n: int) -> date:
    month = d.month - 1 + n
    year = d.year + month // 12
    month = month % 12 + 1
    return date(year, month, min(d.day, _days_in_month(year, month)))


def _add_years(d: date, n: int) -> date:
    return date(d.year + n, d.month, min(d.day, _days_in_month(d.year + n, d.month)))


def _advance(d: date, frequency: str) -> date:
    if frequency == 'weekly':
        return d + timedelta(days=7)
    if frequency == 'yearly':
        return _add_years(d, 1)
    return _add_months(d, 1)  # monthly (padrão determinístico)


def expand_recurrence(frequency, start_date, end_date, horizon_end):
    """Datas de ocorrência de uma recorrência, da próxima data até o horizonte.

    Determinístico: `monthly` soma meses (clampeando o dia no fim do mês),
    `weekly` soma 7 dias, `yearly` soma anos (29/fev → 28/fev). Para no
    `horizon_end` e, quando informado, no `end_date` (inclusive).
    """
    d = date.fromisoformat(start_date)
    horizon = date.fromisoformat(horizon_end)
    stop = date.fromisoformat(end_date) if end_date else None
    dates = []
    while d <= horizon:
        if stop is not None and d > stop:
            break
        dates.append(d.isoformat())
        nxt = _advance(d, frequency)
        if nxt <= d:  # segurança contra falta de progresso
            break
        d = nxt
    return dates


def _variable_income_dates(start: date, end: date):
    """Datas mensais de renda variável (1º dia de cada mês, a partir do seguinte)."""
    first = _add_months(date(start.year, start.month, 1), 1)
    dates = []
    d = first
    while d <= end:
        dates.append(d.isoformat())
        d = _add_months(d, 1)
    return dates


def project_series(events, starting_balance_cents, cutoff_date, horizon_days,
                   scenario=None):
    """Projeta a série diária de saldo a partir de eventos deduplicados.

    Função pura e determinística: mesma entrada → mesma saída. Considera apenas
    eventos com data >= corte (previsto) e <= fim do horizonte. Entradas e saídas
    são reportadas em **valores brutos** por dia (não líquidos); o saldo é o
    acumulado de (entradas − saídas) sobre o saldo inicial realizado.
    """
    scenario = scenario or BASE_SCENARIO
    start = date.fromisoformat(cutoff_date)
    end = start + timedelta(days=int(horizon_days) - 1)
    end_iso = end.isoformat()

    daily_in = {}
    daily_out = {}
    for ev in events:
        if ev.date < cutoff_date or ev.date > end_iso:
            continue
        amount = int(ev.amount_cents)
        if ev.flow == 'income':
            daily_in[ev.date] = daily_in.get(ev.date, 0) + amount
        else:
            daily_out[ev.date] = daily_out.get(ev.date, 0) + amount

    variable_cents = scenario.variable_income_cents()
    if variable_cents > 0:
        for d in _variable_income_dates(start, end):
            daily_in[d] = daily_in.get(d, 0) + variable_cents

    total_inflows = sum(daily_in.values())
    total_outflows = sum(daily_out.values())

    series = []
    balance = int(starting_balance_cents)
    minimum = balance
    d = start
    while d <= end:
        iso = d.isoformat()
        inflow = daily_in.get(iso, 0)
        outflow = daily_out.get(iso, 0)
        balance += inflow - outflow
        minimum = min(minimum, balance)
        series.append({
            'date': iso, 'balance_cents': balance,
            'inflows_cents': inflow, 'outflows_cents': outflow,
        })
        d += timedelta(days=1)

    return {
        'reference_date': cutoff_date,
        'horizon_days': int(horizon_days),
        'estimated': True,
        'starting_balance_cents': int(starting_balance_cents),
        'ending_balance_cents': balance,
        'minimum_balance_cents': minimum,
        'total_inflows_cents': total_inflows,
        'total_outflows_cents': total_outflows,
        'series': series,
        'scenario': {'name': scenario.name, 'premises': scenario.premises},
        'cutoff_date': cutoff_date,
    }


def _realized_balance_cents(conn: sqlite3.Connection, user_id: int,
                            at_date: str) -> int:
    """Posição monetária realizada até `at_date` (data de corte)."""
    row = conn.execute('''
      SELECT COALESCE(SUM(balance), 0) AS total FROM (
        SELECT a.id,
          COALESCE(a.initial_balance_cents, 0)
          + COALESCE(SUM(CASE WHEN t.type = 'income' THEN t.amount_cents ELSE 0 END), 0)
          - COALESCE(SUM(CASE WHEN t.type = 'expense'
                AND (t.refund_of_transaction_id IS NULL OR t.refund_of_transaction_id = '')
              THEN t.amount_cents ELSE 0 END), 0)
          + COALESCE(SUM(CASE WHEN t.type = 'expense'
                AND t.refund_of_transaction_id IS NOT NULL
                AND t.refund_of_transaction_id != ''
              THEN t.amount_cents ELSE 0 END), 0)
          + COALESCE(SUM(CASE WHEN t.type = 'transfer_in' THEN t.amount_cents ELSE 0 END), 0)
          - COALESCE(SUM(CASE WHEN t.type = 'transfer_out' THEN t.amount_cents ELSE 0 END), 0)
          AS balance
        FROM accounts a
        LEFT JOIN transactions t ON t.account_id = a.id
          AND (t.deleted_at IS NULL OR t.deleted_at = '')
          AND COALESCE(NULLIF(t.status, ''), 'confirmed') = 'confirmed'
          AND t.date <= ?
        WHERE a.user_id = ? AND a.type IN ('checking', 'cash')
        GROUP BY a.id
      )
    ''', (at_date, user_id)).fetchone()
    return int(row['total'] or 0)


def _assemble_events(conn: sqlite3.Connection, user_id: int, start: str,
                     end: str) -> list[ScheduleEvent]:
    """Monta os eventos previstos deduplicados a partir da camada materializada."""
    events: list[ScheduleEvent] = []
    covered_tx_ids: set[int] = set()
    active_recurring_ids: set[int] = set()
    projected_invoice_ids: set[int] = set()

    def _append(kind, flow, dt, amount, etype, eid):
        events.append(ScheduleEvent(kind=kind, flow=flow, date=dt,
                                    amount_cents=int(amount or 0),
                                    entity_type=etype, entity_id=int(eid)))

    # 1) Faturas a vencer (abertas, sem pagamento confirmado).
    for row in conn.execute('''
        SELECT i.id, i.due_date, i.total_cents, i.payment_transaction_id
        FROM invoices i
        LEFT JOIN transactions t ON t.id = i.payment_transaction_id
        WHERE i.user_id = ? AND i.due_date BETWEEN ? AND ?
          AND COALESCE(NULLIF(i.status, ''), 'open') NOT IN ('paid', 'historical_paid')
          AND (i.payment_transaction_id IS NULL OR i.payment_transaction_id = ''
               OR COALESCE(NULLIF(t.status, ''), 'confirmed') = 'pending')
    ''', (user_id, start, end)).fetchall():
        projected_invoice_ids.add(int(row['id']))
        if row['payment_transaction_id']:
            covered_tx_ids.add(int(row['payment_transaction_id']))
        _append('fatura', 'expense', row['due_date'], row['total_cents'],
                'invoice', row['id'])

    # 2) Parcelas de empréstimo (não pagas; vínculo pendente é deduplicado).
    for row in conn.execute('''
        SELECT i.id, i.due_date, i.total_amount_cents, i.transaction_id
        FROM loan_installments i
        JOIN loan_contracts c ON c.id = i.loan_id
        LEFT JOIN transactions t ON t.id = i.transaction_id
        WHERE c.user_id = ? AND i.due_date BETWEEN ? AND ?
          AND COALESCE(NULLIF(i.status, ''), 'pending') NOT IN ('paid', 'historical_paid')
          AND (i.transaction_id IS NULL OR i.transaction_id = ''
               OR COALESCE(NULLIF(t.status, ''), 'confirmed') = 'pending')
    ''', (user_id, start, end)).fetchall():
        if row['transaction_id']:
            covered_tx_ids.add(int(row['transaction_id']))
        _append('parcela_emprestimo', 'expense', row['due_date'],
                row['total_amount_cents'], 'loan_installment', row['id'])

    # 3) Parcelas de compra (não pagas).
    for row in conn.execute('''
        SELECT pi.id, pi.due_date, pi.amount_cents, pi.transaction_id
        FROM purchase_installments pi
        JOIN installment_purchases p ON p.id = pi.purchase_id
        LEFT JOIN transactions t ON t.id = pi.transaction_id
        WHERE p.user_id = ? AND pi.due_date BETWEEN ? AND ?
          AND (pi.deleted_at IS NULL OR pi.deleted_at = '')
          AND (p.deleted_at IS NULL OR p.deleted_at = '')
          AND COALESCE(NULLIF(pi.status, ''), 'pending') NOT IN ('paid', 'historical_paid')
          AND (pi.transaction_id IS NULL OR pi.transaction_id = ''
               OR COALESCE(NULLIF(t.status, ''), 'confirmed') = 'pending')
    ''', (user_id, start, end)).fetchall():
        if row['transaction_id']:
            covered_tx_ids.add(int(row['transaction_id']))
        _append('parcela_compra', 'expense', row['due_date'],
                row['amount_cents'], 'purchase_installment', row['id'])

    # 4) Recorrências ativas (expandidas por frequência; soft-delete excluído).
    for rec in conn.execute('''
        SELECT id, amount_cents, type, frequency, next_due_date, end_date
        FROM recurring_transactions
        WHERE user_id = ? AND is_active = 1
          AND (deleted_at IS NULL OR deleted_at = '')
    ''', (user_id,)).fetchall():
        active_recurring_ids.add(int(rec['id']))
        flow = 'income' if rec['type'] == 'income' else 'expense'
        for occ in expand_recurrence(rec['frequency'], rec['next_due_date'],
                                     rec['end_date'] or None, end):
            if occ < start:
                continue
            _append('recorrente', flow, occ, rec['amount_cents'],
                    'recurring_transaction', rec['id'])

    # 5) Transações programadas (pendentes), sem duplicar as fontes canônicas.
    for row in conn.execute('''
        SELECT id, date, type, amount_cents, recurring_id, invoice_id
        FROM transactions
        WHERE user_id = ? AND status = 'pending'
          AND date BETWEEN ? AND ?
          AND (deleted_at IS NULL OR deleted_at = '')
    ''', (user_id, start, end)).fetchall():
        tid = int(row['id'])
        if tid in covered_tx_ids:
            continue
        if row['recurring_id'] and int(row['recurring_id']) in active_recurring_ids:
            continue
        if row['invoice_id'] and int(row['invoice_id']) in projected_invoice_ids:
            continue
        if row['type'] == 'income':
            _append('programada', 'income', row['date'], row['amount_cents'],
                    'transaction', row['id'])
        elif row['type'] == 'expense' and (not row['invoice_id'] or row['invoice_id'] == ''):
            _append('programada', 'expense', row['date'], row['amount_cents'],
                    'transaction', row['id'])
        # Transferências programadas ficam fora do escopo §6.6.

    return events


def realized_balance_series(conn: sqlite3.Connection, user_id: int,
                            cutoff_date: str, lookback_days: int = 30):
    """Série diária de saldo realizado (linha sólida) até a data de corte."""
    cutoff = date.fromisoformat(cutoff_date)
    window_start = cutoff - timedelta(days=int(lookback_days) - 1)
    base = _realized_balance_cents(
        conn, user_id, (window_start - timedelta(days=1)).isoformat())
    rows = conn.execute('''
      SELECT t.date,
        CASE WHEN t.type = 'income' THEN t.amount_cents
             WHEN t.type = 'expense'
               AND t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != '' THEN t.amount_cents
             WHEN t.type = 'expense' THEN -t.amount_cents
             WHEN t.type = 'transfer_in' THEN t.amount_cents
             WHEN t.type = 'transfer_out' THEN -t.amount_cents
             ELSE 0 END AS delta
      FROM transactions t
      JOIN accounts a ON a.id = t.account_id
      WHERE a.user_id = ? AND a.type IN ('checking', 'cash')
        AND (t.deleted_at IS NULL OR t.deleted_at = '')
        AND COALESCE(NULLIF(t.status, ''), 'confirmed') = 'confirmed'
        AND t.date BETWEEN ? AND ?
      ORDER BY t.date
    ''', (user_id, window_start.isoformat(), cutoff_date)).fetchall()
    deltas = {}
    for r in rows:
        deltas[r['date']] = deltas.get(r['date'], 0) + int(r['delta'] or 0)
    series = []
    balance = base
    d = window_start
    while d <= cutoff:
        balance += deltas.get(d.isoformat(), 0)
        series.append({'date': d.isoformat(), 'balance_cents': balance})
        d += timedelta(days=1)
    return series


def build_projection(conn: sqlite3.Connection, user_id: int, cutoff_date: str,
                     horizon_days: int, scenario: Scenario | None = None) -> dict:
    """Motor completo: saldo realizado + eventos deduplicados + cenário."""
    scenario = scenario or BASE_SCENARIO
    end = (date.fromisoformat(cutoff_date)
           + timedelta(days=int(horizon_days) - 1)).isoformat()
    starting = _realized_balance_cents(conn, user_id, cutoff_date)
    events = _assemble_events(conn, user_id, cutoff_date, end)
    out = project_series(events, starting, cutoff_date, horizon_days, scenario)
    out['historical_series'] = realized_balance_series(
        conn, user_id, cutoff_date, lookback_days=30)
    return out


def backtest_forecast(conn: sqlite3.Connection, user_id: int, cutoff_date: str,
                      horizon_days: int, scenario: Scenario | None = None) -> dict:
    """Backtesting: projeção em corte passado × realizado no fim do horizonte."""
    scenario = scenario or BASE_SCENARIO
    end = (date.fromisoformat(cutoff_date)
           + timedelta(days=int(horizon_days) - 1)).isoformat()
    out = build_projection(conn, user_id, cutoff_date, horizon_days, scenario)
    starting = out['starting_balance_cents']
    projected = out['ending_balance_cents']
    actual = _realized_balance_cents(conn, user_id, end)
    return {
        'cutoff_date': cutoff_date,
        'horizon_days': int(horizon_days),
        'starting_balance_cents': starting,
        'projected_ending_balance_cents': projected,
        'actual_ending_balance_cents': actual,
        'error_cents': projected - actual,
        'scenario': out['scenario'],
    }
