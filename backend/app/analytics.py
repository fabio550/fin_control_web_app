"""Camada analítica relacional (somente leitura) do Fin Control Dashboard.

Materializa, em um SQLite separado (`.data/analytics.sqlite3`), as tabelas
relacionais derivadas do *document store* (`records`) e expõe a dimensão de
calendário, as views canônicas de classificação econômica/caixa e o motor de
qualidade mínimo. O *document store* continua sendo a fonte de verdade de
escrita; esta camada é reconstruível e é reconstruída quando a revisão do
estado muda.

Especificação: §12, §17, §18 (calendar_dim, isolamento por user_id) e §19.
"""
from __future__ import annotations

import sqlite3
from datetime import date, timedelta
from pathlib import Path

from .database import COLUMNS, TABLES, current_revision, load_state
from .projection import (
    BASE_SCENARIO,
    Scenario,
    backtest_forecast as _backtest_projection,
    build_projection,
)

ANALYTICS_DB = Path(__file__).resolve().parents[1] / '.data' / 'analytics.sqlite3'

# Faixa inicial da dimensão de calendário (a rotina de extensão cresce sob demanda).
CALENDAR_MIN = date(2000, 1, 1)
CALENDAR_MAX = date(2100, 12, 31)

_INT_TYPES = {'integer', 'bigint'}
_BOOL_TYPES = {'boolean'}
_DECIMAL_TYPES = {'decimal'}
# Contas cujo saldo conta como "dinheiro disponível" (§5.2).
MONETARY_ACCOUNT_TYPES = ('checking', 'cash')

# ---- Fase 6: patrimônio e reserva de emergência (§8, §5.2, §17.4 caso 11) ----

# Ativos líquidos elegíveis (reserva acessível, §17.4 caso 11a): checking + cash
# + investimentos. Parâmetro registrado: na ausência de um campo de liquidez
# autorizado pelo §0.3, todo investimento é tratado como liquidez imediata
# (D+0/D+1); veículos, imóveis e outros ativos não monetários são sempre
# excluídos (a distinção de resgate longo fica pendente de um campo futuro).
LIQUID_ACCOUNT_TYPES = ('checking', 'cash', 'investment')
INVESTMENT_ACCOUNT_TYPES = ('investment',)

# Parâmetro (§5.2): meses de referência para a média mensal de despesa.
RESERVE_REFERENCE_MONTHS = 3

# Parâmetro (§5.2): categorias de primeiro nível consideradas "gastos
# essenciais". Ajustável; a despesa sem categoria não é tratada como essencial.
ESSENTIAL_TOP_LEVEL_CATEGORIES = frozenset({
    'Alimentação', 'Moradia', 'Transporte', 'Saúde', 'Educação',
    'Família e filhos', 'Impostos e taxas',
})

# ---- Fase 7: outliers estatísticos (§19.1) e exportações (§20) ----

# Parâmetro inicial (§19.1): amostra mínima de observações por categoria para
# que o detector estatístico seja aplicável.
OUTLIER_MIN_SAMPLE_SIZE = 6

# Parâmetro inicial (§19.1): limiar do z-score modificado (MAD) para marcar uma
# despesa como atípica. Usa-se a cauda alta (despesa acima do padrão da
# categoria); o fator 0.6745 torna o MAD consistente com o desvio-padrão.
OUTLIER_MODIFIED_Z_THRESHOLD = 3.5
OUTLIER_MAD_SCALE = 0.6745

# Parâmetro inicial (§19.1): termos que identificam despesas de recorrência
# anual conhecida (IPVA, IPTU, seguro etc.). A comparação é case-insensitive
# sobre o nome da categoria e a descrição do lançamento.
ANNUAL_EXPENSE_KEYWORDS = ('ipva', 'iptu', 'seguro', 'licenciamento', 'dpvat')

# Parâmetro inicial (§19.1): janela (em dias) centrada em "um ano antes" para
# procurar a ocorrência equivalente no ano anterior.
ANNUAL_PREVIOUS_YEAR_TOLERANCE_DAYS = 90

# Parâmetro inicial (§19.1): tolerância relativa (±25%) para considerar a
# ocorrência do ano anterior como "equivalente" em valor.
ANNUAL_PREVIOUS_YEAR_AMOUNT_TOLERANCE = 0.25


def _quarter(d: date) -> int:
    return (d.month - 1) // 3 + 1


def _sqlite_type(dbml_type: str) -> str:
    base = dbml_type.split('(')[0]
    if base in _INT_TYPES or base in _BOOL_TYPES:
        return 'INTEGER'
    if base in _DECIMAL_TYPES:
        return 'REAL'
    return 'TEXT'


def _to_value(value, dbml_type: str):
    base = dbml_type.split('(')[0]
    if value is None or value == '':
        return None
    if base in _INT_TYPES:
        try:
            return int(value)
        except (TypeError, ValueError):
            return None
    if base in _BOOL_TYPES:
        return 1 if value in ('true', True, 1) else 0
    if base in _DECIMAL_TYPES:
        try:
            return float(value)
        except (TypeError, ValueError):
            return None
    return str(value)


def connect_analytics() -> sqlite3.Connection:
    ANALYTICS_DB.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(ANALYTICS_DB, timeout=15)
    conn.row_factory = sqlite3.Row
    conn.execute('PRAGMA journal_mode=WAL')
    conn.execute('PRAGMA foreign_keys=OFF')
    _ensure_infra(conn)
    return conn


def _ensure_infra(conn: sqlite3.Connection) -> None:
    conn.executescript('''
      CREATE TABLE IF NOT EXISTS analytics_meta (
        singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
        revision INTEGER NOT NULL
      );
      CREATE TABLE IF NOT EXISTS calendar_dim (
        date TEXT PRIMARY KEY,
        week_start TEXT NOT NULL,
        iso_year INTEGER NOT NULL,
        iso_week INTEGER NOT NULL,
        year_week TEXT NOT NULL,
        month INTEGER NOT NULL,
        quarter INTEGER NOT NULL,
        year INTEGER NOT NULL,
        is_week_end INTEGER NOT NULL,
        is_month_end INTEGER NOT NULL,
        is_quarter_end INTEGER NOT NULL,
        is_year_end INTEGER NOT NULL
      );
    ''')
    _populate_calendar(conn)


def _populate_calendar(conn: sqlite3.Connection) -> None:
    if conn.execute('SELECT COUNT(*) FROM calendar_dim').fetchone()[0] > 0:
        return
    rows = []
    d = CALENDAR_MIN
    while d <= CALENDAR_MAX:
        iso = d.isocalendar()
        week_start = d - timedelta(days=iso.weekday - 1)
        nxt = d + timedelta(days=1)
        rows.append((
            d.isoformat(), week_start.isoformat(), iso.year, iso.week,
            f'{iso.year}-W{iso.week:02d}', d.month, _quarter(d), d.year,
            1 if iso.weekday == 7 else 0,
            1 if nxt.month != d.month else 0,
            1 if _quarter(nxt) != _quarter(d) else 0,
            1 if nxt.year != d.year else 0,
        ))
        d = nxt
    conn.executemany(
        'INSERT INTO calendar_dim VALUES (?,?,?,?,?,?,?,?,?,?,?,?)', rows)
    conn.commit()


def _materialize(conn: sqlite3.Connection, tables: dict) -> None:
    """Reconstrói as tabelas relacionais a partir do estado (dict de linhas)."""
    for table in TABLES:
        conn.execute(f'DROP TABLE IF EXISTS "{table}"')
    for table in TABLES:
        columns = COLUMNS.get(table, {})
        if not columns:
            continue
        cols = ['"id" INTEGER' if c == 'id' else
                f'"{c}" {_sqlite_type(t)}' for c, (t, _) in columns.items()]
        conn.execute(f'CREATE TABLE "{table}" ({", ".join(cols)})')
        rows = tables.get(table, [])
        if not rows:
            continue
        names = list(columns.keys())
        types = {c: t for c, (t, _) in columns.items()}
        quoted = ', '.join('"' + c + '"' for c in names)
        placeholders = ', '.join('?' for _ in names)
        sql = f'INSERT INTO "{table}" ({quoted}) VALUES ({placeholders})'
        def values():
            for row in rows:
                yield tuple(
                    1 if (c == 'user_id' and (row.get(c) in (None, '')))
                    else _to_value(row.get(c), types[c])
                    for c in names)
        conn.executemany(sql, list(values()))
    conn.commit()


def _build_views(conn: sqlite3.Connection) -> None:
    conn.executescript('''
      DROP VIEW IF EXISTS v_economic_events;
      DROP VIEW IF EXISTS v_cash_events;
      DROP VIEW IF EXISTS v_account_balance;
      DROP VIEW IF EXISTS v_debt_installments;
      DROP VIEW IF EXISTS v_scheduled_obligations;
      DROP VIEW IF EXISTS v_quality_occurrences;
    ''')

    conn.executescript('''
      -- Eventos econômicos (competência): despesa/receita por data pertinente.
      -- Inclui a exceção de competência em parceladas (§17.4 casos 7/7a) e o
      -- estorno de cartão (caso 4): compra parcelada de bem reconhece o total
      -- na data da compra; serviço continuado distribui pelos vencimentos;
      -- estorno reduz a despesa econômica na competência do estorno.
      CREATE VIEW v_economic_events AS
      WITH purchase_groups AS (
        SELECT purchase_group_id, user_id,
               MIN(id) AS first_id,
               SUM(amount_cents) AS group_total_cents,
               MAX(COALESCE(is_continued_service, 0)) AS continued
        FROM transactions
        WHERE purchase_group_id IS NOT NULL AND purchase_group_id != ''
          AND (deleted_at IS NULL OR deleted_at = '')
          AND type = 'expense'
        GROUP BY purchase_group_id, user_id
      ),
      refund_origin AS (
        -- Estorno (casos 4 e 5): a despesa é reduzida na competência do estorno,
        -- na categoria/contraparte do lançamento original (não reabre a compra).
        SELECT id AS original_id, user_id, category_id, counterparty_id,
               counterparty_name
        FROM transactions
        WHERE (deleted_at IS NULL OR deleted_at = '')
      )
      SELECT
        t.id, t.user_id, t.date, t.type, t.status, t.amount_cents,
        CAST(CASE
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != ''
          THEN ro.category_id ELSE t.category_id
        END AS INTEGER) AS category_id,
        t.account_id, t.invoice_id, t.transfer_group_id,
        CAST(CASE
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != ''
          THEN ro.counterparty_id ELSE t.counterparty_id
        END AS INTEGER) AS counterparty_id,
        CASE
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != ''
          THEN ro.counterparty_name ELSE t.counterparty_name
        END AS counterparty_name,
        t.refund_of_transaction_id,
        t.recurring_id,
        CASE
          WHEN t.status = 'cancelled' THEN 'cancelado'
          WHEN COALESCE(NULLIF(t.status, ''), 'confirmed') != 'confirmed'
               THEN 'nao_realizado'
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != '' THEN 'estorno'
          WHEN t.type = 'income' THEN 'receita'
          WHEN t.type = 'expense' THEN 'despesa'
          WHEN t.type IN ('transfer_out', 'transfer_in') THEN 'transferencia'
          ELSE 'pendente'
        END AS classification,
        CASE WHEN t.type = 'income'
              AND (t.refund_of_transaction_id IS NULL
                   OR t.refund_of_transaction_id = '')
              AND COALESCE(NULLIF(t.status, ''), 'confirmed') = 'confirmed'
             THEN t.amount_cents ELSE 0 END AS income_cents,
        CASE
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != ''
               AND COALESCE(NULLIF(t.status, ''), 'confirmed') = 'confirmed'
             THEN -t.amount_cents
          WHEN t.type = 'expense'
               AND COALESCE(NULLIF(t.status, ''), 'confirmed') = 'confirmed'
             THEN CASE
               WHEN pg.continued = 0 AND t.id != pg.first_id THEN 0
               WHEN pg.continued = 0 AND t.id = pg.first_id
                    THEN pg.group_total_cents
               ELSE t.amount_cents
             END
          ELSE 0
        END AS expense_cents
      FROM transactions t
      LEFT JOIN purchase_groups pg
        ON pg.purchase_group_id = t.purchase_group_id AND pg.user_id = t.user_id
      LEFT JOIN refund_origin ro
        ON ro.original_id = t.refund_of_transaction_id AND ro.user_id = t.user_id
      WHERE t.deleted_at IS NULL OR t.deleted_at = '';

      -- Eventos de caixa: entradas/saídas efetivas (compras no cartão não
      -- saem do caixa na compra; saem no pagamento da fatura). Estorno fora do
      -- cartão devolve dinheiro à conta (entrada), não gera saída (§17.4 caso 5).
      CREATE VIEW v_cash_events AS
      SELECT
        t.id, t.user_id, t.date, t.type, t.amount_cents,
        t.status, t.category_id, t.counterparty_id,
        t.account_id, t.invoice_id, t.transfer_group_id,
        CASE
          WHEN t.status = 'cancelled' THEN 'cancelado'
          WHEN t.type = 'income' THEN 'entrada'
          WHEN t.refund_of_transaction_id IS NOT NULL
               AND t.refund_of_transaction_id != ''
               AND t.invoice_id IS NULL THEN 'entrada_estorno'
          WHEN t.type = 'transfer_out' THEN 'saida_transferencia'
          WHEN t.type = 'transfer_in' THEN 'entrada_transferencia'
          WHEN t.type = 'expense' AND t.invoice_id IS NULL THEN 'saida'
          WHEN t.type = 'expense' AND t.invoice_id IS NOT NULL THEN 'compra_cartao'
          WHEN EXISTS (SELECT 1 FROM invoices i
                       WHERE i.payment_transaction_id = t.id)
               THEN 'pagamento_fatura'
          ELSE 'pendente'
        END AS cash_event,
        CASE WHEN t.type = 'income'
               OR (t.refund_of_transaction_id IS NOT NULL
                   AND t.refund_of_transaction_id != ''
                   AND t.invoice_id IS NULL)
             THEN t.amount_cents ELSE 0 END AS inflow_cents,
        CASE WHEN (t.type = 'expense' AND t.invoice_id IS NULL
                   AND (t.refund_of_transaction_id IS NULL
                        OR t.refund_of_transaction_id = ''))
               OR EXISTS (SELECT 1 FROM invoices i
                          WHERE i.payment_transaction_id = t.id)
             THEN t.amount_cents ELSE 0 END AS outflow_cents
      FROM transactions t
      WHERE t.deleted_at IS NULL OR t.deleted_at = '';

      -- Posição de saldo por conta (soma de entradas/saídas + saldo inicial).
      CREATE VIEW v_account_balance AS
      SELECT
        a.id AS account_id, a.user_id, a.type, a.initial_balance_cents,
        COALESCE(a.initial_balance_cents, 0)
          + COALESCE(SUM(CASE WHEN t.type = 'income' THEN t.amount_cents ELSE 0 END), 0)
          - COALESCE(SUM(CASE WHEN t.type = 'expense'
                               AND (t.refund_of_transaction_id IS NULL
                                    OR t.refund_of_transaction_id = '')
                              THEN t.amount_cents ELSE 0 END), 0)
          + COALESCE(SUM(CASE WHEN t.type = 'expense'
                               AND t.refund_of_transaction_id IS NOT NULL
                               AND t.refund_of_transaction_id != ''
                              THEN t.amount_cents ELSE 0 END), 0)
          + COALESCE(SUM(CASE WHEN t.type = 'transfer_in' THEN t.amount_cents ELSE 0 END), 0)
          - COALESCE(SUM(CASE WHEN t.type = 'transfer_out' THEN t.amount_cents ELSE 0 END), 0)
          AS balance_cents
      FROM accounts a
      LEFT JOIN transactions t ON t.account_id = a.id
        AND (t.deleted_at IS NULL OR t.deleted_at = '')
      GROUP BY a.id, a.user_id, a.type, a.initial_balance_cents;

      -- Cronograma canônico de dívida (§12.3): parcela + contrato + instituição,
      -- com abertura amortização/juros/encargos e `origem` (informado/calculado).
      CREATE VIEW v_debt_installments AS
      SELECT
        c.user_id,
        c.id AS loan_id,
        c.name AS loan_name,
        c.account_id,
        COALESCE(a.name, '') AS institution,
        c.type AS contract_type,
        c.status AS contract_status,
        c.total_amount_cents AS principal_contracted_cents,
        COALESCE(NULLIF(c.tracking_start_date, ''), c.start_date) AS tracking_start,
        i.id AS installment_id,
        i.installment_number,
        i.due_date,
        i.total_amount_cents AS installment_total_cents,
        COALESCE(i.principal_amount_cents, 0) AS principal_cents,
        COALESCE(i.interest_amount_cents, 0) AS interest_cents,
        COALESCE(i.fees_amount_cents, 0) AS fees_cents,
        COALESCE(NULLIF(i.origem, ''), 'informado') AS origem,
        i.status AS installment_status,
        i.transaction_id,
        CASE
          WHEN COALESCE(NULLIF(i.status, ''), 'pending')
                 IN ('paid', 'historical_paid')
            OR (i.transaction_id IS NOT NULL AND i.transaction_id != '')
          THEN 1 ELSE 0
        END AS is_paid,
        CASE
          WHEN COALESCE(NULLIF(i.status, ''), 'pending')
                 IN ('paid', 'historical_paid')
            OR (i.transaction_id IS NOT NULL AND i.transaction_id != '')
          THEN COALESCE(t.date, i.due_date) ELSE NULL
        END AS paid_date
      FROM loan_installments i
      JOIN loan_contracts c ON c.id = i.loan_id
      LEFT JOIN accounts a ON a.id = c.account_id
      LEFT JOIN transactions t ON t.id = i.transaction_id
      WHERE c.deleted_at IS NULL OR c.deleted_at = '';

      -- Obrigações programadas (§5.5/§6.6): faturas, parcelas de empréstimo,
      -- parcelas de compra (reembolso) e transações recorrentes. A data de
      -- vencimento define a competência; o pagamento define o caixa (§17.4
      -- caso 9). Receitas entram somente se cadastradas como recorrentes.
      CREATE VIEW v_scheduled_obligations AS
      SELECT user_id, 'fatura' AS kind, 'Fatura de cartão' AS description,
             total_cents AS amount_cents, due_date, COALESCE(NULLIF(status, ''), 'open') AS status,
             'invoice' AS entity_type, id AS entity_id, 'expense' AS flow
      FROM invoices
      UNION ALL
      SELECT c.user_id, 'parcela_emprestimo', c.name,
             i.total_amount_cents, i.due_date, COALESCE(NULLIF(i.status, ''), 'pending'),
             'loan_installment', i.id, 'expense'
      FROM loan_installments i JOIN loan_contracts c ON c.id = i.loan_id
      WHERE c.deleted_at IS NULL OR c.deleted_at = ''
      UNION ALL
      SELECT p.user_id, 'parcela_compra', p.description,
             pi.amount_cents, pi.due_date, COALESCE(NULLIF(pi.status, ''), 'pending'),
             'purchase_installment', pi.id, 'expense'
      FROM purchase_installments pi JOIN installment_purchases p ON p.id = pi.purchase_id
      WHERE (pi.deleted_at IS NULL OR pi.deleted_at = '')
        AND (p.deleted_at IS NULL OR p.deleted_at = '')
      UNION ALL
      SELECT user_id, 'recorrente', description,
             amount_cents, next_due_date, 'active',
             'recurring_transaction', id, type
      FROM recurring_transactions
      WHERE is_active = 1
        AND (deleted_at IS NULL OR deleted_at = '');

      -- Ocorrências de qualidade (recalculadas a cada reconstrução).
      CREATE VIEW v_quality_occurrences AS
      SELECT 1 AS ok;
    ''')
    conn.commit()


def _run_quality(conn: sqlite3.Connection, today: date | None = None) -> None:
    conn.execute('DROP TABLE IF EXISTS quality_occurrences')
    conn.executescript('''
      CREATE TABLE quality_occurrences (
        id INTEGER PRIMARY KEY,
        user_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        severity TEXT NOT NULL,
        entity_type TEXT,
        entity_id INTEGER,
        message TEXT,
        detected_at TEXT
      );
    ''')
    now = (today or date.today()).isoformat()

    # 1) Lançamento sem categoria (despesa/receita realizada).
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT t.user_id, 'sem_categoria', 'warning', 'transaction', t.id,
             'Lançamento sem categoria', ?
      FROM transactions t
      WHERE t.type IN ('expense', 'income')
        AND (t.category_id IS NULL OR t.category_id = '')
    ''', (now,))

    # 2) Vínculo de fatura ausente em compra no cartão.
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT t.user_id, 'fatura_sem_vinculo', 'warning', 'transaction', t.id,
             'Compra no cartão sem vínculo de fatura', ?
      FROM transactions t
      JOIN accounts a ON a.id = t.account_id
      WHERE a.type = 'credit_card' AND t.type = 'expense'
        AND (t.invoice_id IS NULL OR t.invoice_id = '')
    ''', (now,))

    # 3) Par de transferência incompleto.
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT t.user_id, 'transferencia_incompleta', 'warning',
             'transaction', t.id, 'Transferência sem par correspondente', ?
      FROM transactions t
      WHERE t.type IN ('transfer_out', 'transfer_in')
        AND t.transfer_group_id IS NOT NULL AND t.transfer_group_id != ''
        AND (SELECT COUNT(DISTINCT x.type) FROM transactions x
             WHERE x.transfer_group_id = t.transfer_group_id) < 2
    ''', (now,))

    # 4) Tipo não suportado ("tratamento pendente").
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT t.user_id, 'tipo_nao_suportado', 'error', 'transaction', t.id,
             'Tipo de operação ainda não classificado', ?
      FROM transactions t
      WHERE t.type NOT IN ('expense', 'income', 'transfer_out', 'transfer_in')
    ''', (now,))

    # 5) Data de início de acompanhamento inferida (conta/cartão/contrato).
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT COALESCE(r.user_id, 1), 'data_inicio_inferida', 'info',
             'accounts', r.id,
             'Conta sem início de acompanhamento: inferido do primeiro lançamento', ?
      FROM accounts r
      WHERE r.tracking_start_date IS NULL OR r.tracking_start_date = ''
    ''', (now,))

    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT COALESCE(a.user_id, 1), 'data_inicio_inferida', 'info',
             'credit_card_details', r.account_id,
             'Cartão sem início de acompanhamento: inferido do primeiro lançamento', ?
      FROM credit_card_details r
      JOIN accounts a ON a.id = r.account_id
      WHERE r.tracking_start_date IS NULL OR r.tracking_start_date = ''
    ''', (now,))

    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT COALESCE(r.user_id, 1), 'data_inicio_inferida', 'info',
             'loan_contracts', r.id,
             'Contrato sem início de acompanhamento: inferido do primeiro lançamento', ?
      FROM loan_contracts r
      WHERE r.tracking_start_date IS NULL OR r.tracking_start_date = ''
    ''', (now,))

    # 6) Composição de parcela não informada (total > 0 sem abertura).
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT c.user_id, 'composicao_nao_informada', 'warning',
             'loan_installments', i.id,
             'Parcela sem abertura de amortização/juros/encargos', ?
      FROM loan_installments i
      JOIN loan_contracts c ON c.id = i.loan_id
      WHERE COALESCE(i.total_amount_cents, 0) > 0
        AND COALESCE(i.principal_amount_cents, 0)
          + COALESCE(i.interest_amount_cents, 0)
          + COALESCE(i.fees_amount_cents, 0) = 0
    ''', (now,))

    # 7) Composição estimada (abertura derivada de taxa/sistema).
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT c.user_id, 'composicao_estimada', 'info',
             'loan_installments', i.id,
             'Abertura de amortização/juros/encargos estimada (origem calculado)', ?
      FROM loan_installments i
      JOIN loan_contracts c ON c.id = i.loan_id
      WHERE COALESCE(NULLIF(i.origem, ''), 'informado') = 'calculado'
    ''', (now,))

    # 8) Valor inválido (centavos não positivos) — §19.1 "valores".
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT t.user_id, 'valor_invalido', 'error',
             'transaction', t.id,
             'Lançamento com valor não positivo', ?
      FROM transactions t
      WHERE COALESCE(t.amount_cents, 0) <= 0
    ''', (now,))

    # 9) Fatura vencida sem pagamento — §19.1 "faturas".
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT i.user_id, 'fatura_vencida', 'warning',
             'invoice', i.id,
             'Fatura vencida sem pagamento registrado', ?
      FROM invoices i
      WHERE i.due_date < ?
        AND COALESCE(NULLIF(i.status, ''), 'open') != 'paid'
        AND (i.payment_transaction_id IS NULL OR i.payment_transaction_id = '')
    ''', (now, now))

    # 10) Parcela de empréstimo sem contrato (referência quebrada) — §19.1.
    conn.execute('''
      INSERT INTO quality_occurrences
        (user_id, type, severity, entity_type, entity_id, message, detected_at)
      SELECT COALESCE(c.user_id, 1), 'parcela_sem_contrato', 'error',
             'loan_installments', i.id,
             'Parcela de empréstimo sem contrato correspondente', ?
      FROM loan_installments i
      LEFT JOIN loan_contracts c ON c.id = i.loan_id
      WHERE c.id IS NULL
    ''', (now,))

    conn.commit()


def _alert_users(conn: sqlite3.Connection) -> list[int]:
    """Usuários com dados financeiros, para semear regras e avaliar alertas."""
    rows = conn.execute('''
      SELECT DISTINCT user_id FROM (
        SELECT user_id FROM accounts WHERE user_id IS NOT NULL
        UNION SELECT user_id FROM transactions WHERE user_id IS NOT NULL
        UNION SELECT user_id FROM loan_contracts WHERE user_id IS NOT NULL
        UNION SELECT user_id FROM recurring_transactions WHERE user_id IS NOT NULL
        UNION SELECT user_id FROM budgets WHERE user_id IS NOT NULL
        UNION SELECT user_id FROM invoices WHERE user_id IS NOT NULL
      )
    ''').fetchall()
    return [int(row['user_id']) for row in rows]


# Regras padrão de alerta (§5.6). `threshold_percent` é interpretado por tipo:
# fatura_próxima = dias de antecedência; categoria_acima_orcamento e
# comprometimento_elevado = percentual de disparo.
_DEFAULT_ALERT_RULES = (
    ('saldo_projetado_negativo', 'error', 0, None),
    ('fatura_proxima_vencimento', 'warning', None, 5),
    ('prestacao_vencida', 'error', None, None),
    ('categoria_acima_orcamento', 'warning', None, 80),
    ('comprometimento_elevado', 'warning', None, 30),
)


def _run_alerts(conn: sqlite3.Connection, today: date | None = None) -> None:
    """Avaliador centralizado de alertas (§5.6): regras × métricas canônicas.

    Regras e ocorrências são reconstruídas de forma determinística a cada
    reconstrução da camada analítica (ocorrências reconstruíveis, sem
    duplicação para o mesmo evento).
    """
    import json as _json

    conn.execute('DROP TABLE IF EXISTS alert_rules')
    conn.execute('DROP TABLE IF EXISTS alert_occurrences')
    conn.executescript('''
      CREATE TABLE alert_rules (
        id INTEGER PRIMARY KEY,
        user_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        severity TEXT NOT NULL DEFAULT 'warning',
        threshold_cents INTEGER,
        threshold_percent INTEGER,
        scope TEXT,
        enabled INTEGER NOT NULL DEFAULT 1
      );
      CREATE TABLE alert_occurrences (
        id INTEGER PRIMARY KEY,
        user_id INTEGER NOT NULL,
        rule_type TEXT NOT NULL,
        severity TEXT NOT NULL,
        entity_type TEXT,
        entity_id INTEGER,
        message TEXT,
        evidence TEXT,
        status TEXT NOT NULL DEFAULT 'open',
        detected_at TEXT NOT NULL,
        resolved_at TEXT
      );
    ''')
    now = (today or date.today()).isoformat()
    horizon = ((today or date.today()) + timedelta(days=30)).isoformat()
    occurrences = []
    rule_id = 0

    def _add_occurrence(user_id, rule_type, severity, entity_type, entity_id,
                        message, evidence=None):
        nonlocal rule_id
        rule_id += 1
        occurrences.append((
            rule_id, user_id, rule_type, severity, entity_type, entity_id,
            message, _json.dumps(evidence) if evidence is not None else None,
            now,
        ))

    for user_id in _alert_users(conn):
        # Semear as regras padrão por usuário.
        for rule_type, severity, threshold_cents, threshold_percent in \
                _DEFAULT_ALERT_RULES:
            rule_id += 1
            conn.execute(
                'INSERT INTO alert_rules VALUES (?,?,?,?,?,?,?,?)',
                (rule_id, user_id, rule_type, severity, threshold_cents,
                 threshold_percent, None, 1))

        # 1) Saldo projetado negativo (§6.6).
        forecast = _forecast_for(conn, user_id, now, horizon)
        minimum = forecast['minimum_balance_cents']
        if minimum < 0:
            _add_occurrence(
                user_id, 'saldo_projetado_negativo', 'error', None, None,
                'Saldo projetado negativo no horizonte de 30 dias',
                {'minimum_balance_cents': minimum,
                 'starting_balance_cents': forecast['starting_balance_cents']})

        # 2) Fatura próxima do vencimento (dentro de N dias, não paga).
        days = 5
        _adds = conn.execute('''
          SELECT id, due_date, total_cents, account_id
          FROM invoices
          WHERE user_id = ? AND due_date >= ? AND due_date <= ?
            AND COALESCE(NULLIF(status, ''), 'open') != 'paid'
            AND (payment_transaction_id IS NULL OR payment_transaction_id = '')
        ''', (user_id, now, ((today or date.today()) + timedelta(days=days)).isoformat())
        ).fetchall()
        for row in _adds:
            _add_occurrence(
                user_id, 'fatura_proxima_vencimento', 'warning', 'invoice',
                int(row['id']), 'Fatura próxima do vencimento',
                {'due_date': row['due_date'],
                 'total_cents': row['total_cents']})

        # 3) Prestação vencida (parcela de empréstimo não paga).
        overdue = conn.execute('''
          SELECT i.id, i.due_date, i.total_amount_cents, c.name
          FROM loan_installments i
          JOIN loan_contracts c ON c.id = i.loan_id
          WHERE c.user_id = ? AND i.due_date < ?
            AND COALESCE(NULLIF(i.status, ''), 'pending')
                NOT IN ('paid', 'historical_paid')
            AND (i.transaction_id IS NULL OR i.transaction_id = '')
        ''', (user_id, now)).fetchall()
        for row in overdue:
            _add_occurrence(
                user_id, 'prestacao_vencida', 'error', 'loan_installment',
                int(row['id']), 'Prestação de empréstimo vencida',
                {'due_date': row['due_date'],
                 'amount_cents': row['total_amount_cents'],
                 'loan_name': row['name']})

        # 4) Categoria acima do orçamento (execução ≥ limiar do orçamento).
        budgets = _budget_rows(conn, user_id, now[:7] + '-01', now)
        for budget in budgets:
            threshold = budget['alert_threshold_percent'] or 80
            if budget['execution_percent'] is not None and \
                    budget['execution_percent'] >= threshold:
                _add_occurrence(
                    user_id, 'categoria_acima_orcamento', 'warning', 'budget',
                    int(budget['budget_id']),
                    'Categoria acima do orçamento',
                    {'category_name': budget['category_name'],
                     'execution_percent': budget['execution_percent'],
                     'limit_cents': budget['limit_cents'],
                     'actual_cents': budget['actual_cents']})

        # 5) Comprometimento elevado da renda (> 30%).
        commitment = _commitment_for(conn, user_id, now)
        if commitment is not None and commitment > 30:
            _add_occurrence(
                user_id, 'comprometimento_elevado', 'warning', None, None,
                'Comprometimento da renda com dívidas acima do limiar',
                {'commitment_percent': commitment})

    conn.executemany('''
      INSERT INTO alert_occurrences
        (id, user_id, rule_type, severity, entity_type, entity_id, message,
         evidence, detected_at)
      VALUES (?,?,?,?,?,?,?,?,?)
    ''', occurrences)
    conn.commit()


def _forecast_for(conn: sqlite3.Connection, user_id: int, start: str,
                  end: str) -> dict:
    """Delega ao motor completo de projeções (§6.6), preservando o contrato.

    Usado pelo avaliador de alertas (`saldo_projetado_negativo`). A projeção
    não entra em indicadores históricos (§12.5).
    """
    horizon = (date.fromisoformat(end) - date.fromisoformat(start)).days + 1
    return build_projection(conn, user_id, start, horizon, BASE_SCENARIO)


def _budget_rows(conn: sqlite3.Connection, user_id: int, start: str,
                 end: str) -> list[dict]:
    """Orçado × realizado por categoria (§7.5)."""
    budgets = conn.execute('''
      SELECT b.id AS budget_id, b.category_id, b.amount_limit_cents,
             b.include_subcategories, b.alert_threshold_percent,
             COALESCE(c.name, 'Sem categoria') AS category_name
      FROM budgets b
      LEFT JOIN categories c ON c.id = b.category_id
      WHERE b.user_id = ?
      ORDER BY b.id
    ''', (user_id,)).fetchall()
    result = []
    for budget in budgets:
        ids = [int(budget['category_id'])]
        if budget['include_subcategories']:
            children = conn.execute(
                'SELECT id FROM categories WHERE user_id = ? AND parent_id = ?',
                (user_id, int(budget['category_id']))).fetchall()
            ids += [int(row['id']) for row in children]
        placeholders = ','.join('?' for _ in ids)
        actual = conn.execute(f'''
          SELECT COALESCE(SUM(expense_cents), 0) AS total
          FROM v_economic_events e
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.expense_cents > 0 AND e.category_id IN ({placeholders})
        ''', (user_id, start, end, *ids)).fetchone()['total']
        limit = int(budget['amount_limit_cents'] or 0)
        execution = round(actual * 100.0 / limit, 2) if limit > 0 else None
        result.append({
            'budget_id': int(budget['budget_id']),
            'category_id': int(budget['category_id']),
            'category_name': budget['category_name'],
            'limit_cents': limit, 'actual_cents': actual,
            'difference_cents': limit - actual,
            'execution_percent': execution,
            'alert_threshold_percent': int(budget['alert_threshold_percent'] or 0),
        })
    return result


def _commitment_for(conn: sqlite3.Connection, user_id: int,
                    reference_date: str) -> float | None:
    """Comprometimento da renda no mês de referência (§9.5), para o alerta."""
    month = reference_date[:7]
    installments = conn.execute('''
      SELECT COALESCE(SUM(i.total_amount_cents), 0) AS total
      FROM loan_installments i
      JOIN loan_contracts c ON c.id = i.loan_id
      WHERE c.user_id = ? AND i.due_date LIKE ?
    ''', (user_id, month + '%')).fetchone()['total']
    income = conn.execute('''
      SELECT COALESCE(SUM(income_cents), 0) AS total
      FROM v_economic_events
      WHERE user_id = ? AND date LIKE ?
    ''', (user_id, month + '%')).fetchone()['total']
    if not income:
        return None
    return round(installments * 100.0 / income, 2)


def rebuild_analytics(conn: sqlite3.Connection, tables: dict,
                      today: date | None = None) -> None:
    _materialize(conn, tables)
    _build_views(conn)
    _run_quality(conn, today)
    _run_alerts(conn, today)


def ensure_analytics() -> sqlite3.Connection:
    """Retorna uma conexão com a camada analítica reconstruída se necessário."""
    conn = connect_analytics()
    meta = conn.execute(
        'SELECT revision FROM analytics_meta WHERE singleton=1').fetchone()
    stored = meta['revision'] if meta else -1
    if stored != current_revision():
        state = load_state()
        rebuild_analytics(conn, state['tables'])
        conn.execute(
            'INSERT INTO analytics_meta VALUES (1, ?) '
            'ON CONFLICT(singleton) DO UPDATE SET revision=excluded.revision',
            (state['revision'],))
        conn.commit()
    return conn


# ---- Fase 7: geradores de arquivo (XLSX e PDF) sem dependências externas ----

def _xlsx_col_name(index: int) -> str:
    """Converte um índice de coluna (0-based) para a notação A1 do XLSX."""
    name = ''
    index += 1
    while index:
        index, rem = divmod(index - 1, 26)
        name = chr(65 + rem) + name
    return name


def _table_to_xlsx(headers: list[str], rows: list[list[str]]) -> bytes:
    """Monta um `.xlsx` mínimo (OOXML) com células `inlineStr` (sem libs).

    Células são emitidas como texto (compatível com Excel/LibreOffice/Sheets),
    à semelhança do CSV; valores monetários seguem como inteiros textuais em
    centavos (§14.8). Documentado no relatório da fase.
    """
    import io as _io
    import zipfile as _zip
    from xml.sax.saxutils import escape as _xml_escape

    def _cell(col: int, row: int, value: str) -> str:
        ref = f'{_xlsx_col_name(col)}{row}'
        escaped = _xml_escape(value)
        return (f'<c r="{ref}" t="inlineStr"><is><t xml:space="preserve">'
                f'{escaped}</t></is></c>')

    sheet_rows = []
    for r, row in enumerate([headers, *rows], start=1):
        cells = ''.join(_cell(c, r, str(v)) for c, v in enumerate(row))
        sheet_rows.append(f'<row r="{r}">{cells}</row>')
    sheet_xml = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<worksheet xmlns="http://schemas.openxmlformats.org/'
        'spreadsheetml/2006/main"><sheetData>'
        + ''.join(sheet_rows)
        + '</sheetData></worksheet>'
    )
    content_types = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>'
    )
    root_rels = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>'
    )
    workbook = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="transactions" sheetId="1" r:id="rId1"/></sheets></workbook>'
    )
    workbook_rels = (
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>'
    )
    buf = _io.BytesIO()
    with _zip.ZipFile(buf, 'w', _zip.ZIP_DEFLATED) as zf:
        zf.writestr('[Content_Types].xml', content_types)
        zf.writestr('_rels/.rels', root_rels)
        zf.writestr('xl/workbook.xml', workbook)
        zf.writestr('xl/_rels/workbook.xml.rels', workbook_rels)
        zf.writestr('xl/worksheets/sheet1.xml', sheet_xml)
    return buf.getvalue()


def _pdf_sanitize(value: str) -> str:
    """Limita a célula a caracteres Latin-1 e remove quebras de linha."""
    text = '' if value is None else str(value)
    text = text.replace('\r', ' ').replace('\n', ' ').replace('\t', ' ')
    return text.encode('latin-1', errors='replace').decode('latin-1')


def _pdf_escape(value: str) -> str:
    return (value.replace('\\', '\\\\')
            .replace('(', '\\(')
            .replace(')', '\\)'))


def _table_to_pdf(title: str, headers: list[str],
                  rows: list[list[str]]) -> bytes:
    """Monta um PDF mínimo (A4 paisagem, Helvetica/WinAnsi) com a tabela.

    Sem dependências externas. Texto é emitido em Latin-1 (cobre os acentos do
    português); células são truncadas à largura da coluna (documentado no
    relatório da fase).
    """
    import io as _io

    page_w, page_h = 842.0, 595.0
    margin = 40.0
    title_size = 12.0
    header_size = 8.0
    body_size = 7.0
    line_h = 11.0
    usable_w = page_w - 2 * margin

    ncols = len(headers)
    # Larguras proporcionais ao maior conteúdo de cada coluna (com teto).
    maxlen = [len(_pdf_sanitize(h)) for h in headers]
    for row in rows:
        for i, value in enumerate(row):
            maxlen[i] = max(maxlen[i], len(_pdf_sanitize(str(value))))
    maxlen = [min(x, 42) for x in maxlen]
    total_weight = sum(maxlen) or 1
    col_w = [usable_w * (ml / total_weight) for ml in maxlen]
    col_chars = [max(4, int(w / (body_size * 0.5))) for w in col_w]

    def _cell_text(value: str, col: int) -> str:
        text = _pdf_sanitize(str(value))
        return text[:col_chars[col]]

    def _draw_text(x, y, size, text):
        return f'BT /F1 {size:.1f} Tf {x:.2f} {y:.2f} Td ({_pdf_escape(text)}) Tj ET'

    top = page_h - margin
    content_lines: list[str] = []
    content_lines.append(_draw_text(margin, top, title_size,
                                    _pdf_sanitize(title)))

    y = top - 24.0
    # Cabeçalho.
    x = margin
    for c, header in enumerate(headers):
        content_lines.append(_draw_text(x, y, header_size,
                                        _cell_text(header, c)))
        x += col_w[c]
    y -= line_h + 4.0

    # Linhas (sem paginação: página única; se exceder, o conteúdo é cortado
    # pelo recorte visual — a exportação de tabela é um snapshot de consulta).
    for row in rows:
        x = margin
        for c, value in enumerate(row):
            content_lines.append(_draw_text(x, y, body_size,
                                            _cell_text(str(value), c)))
            x += col_w[c]
        y -= line_h

    stream = '\n'.join(content_lines).encode('latin-1', errors='replace')

    objects = [
        b'<< /Type /Catalog /Pages 2 0 R >>',
        b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
        (f'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {page_w:.0f} '
         f'{page_h:.0f}] /Resources << /Font << /F1 4 0 R >> >> '
         '/Contents 5 0 R >>').encode('ascii'),
        b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
        b'/Encoding /WinAnsiEncoding >>',
        b'<< /Length ' + str(len(stream)).encode('ascii') + b' >>\n'
        b'stream\n' + stream + b'\nendstream',
    ]

    out = _io.BytesIO()
    out.write(b'%PDF-1.4\n')
    offsets = []
    for index, obj in enumerate(objects, start=1):
        offsets.append(out.tell())
        out.write(f'{index} 0 obj\n'.encode('ascii'))
        out.write(obj)
        out.write(b'\nendobj\n')
    xref_pos = out.tell()
    out.write(f'xref\n0 {len(objects) + 1}\n'.encode('ascii'))
    out.write(b'0000000000 65535 f \n')
    for offset in offsets:
        out.write(f'{offset:010d} 00000 n \n'.encode('ascii'))
    out.write(
        f'trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\n'
        f'startxref\n{xref_pos}\n%%EOF\n'.encode('ascii'))
    return out.getvalue()


class AnalyticsRepository:
    """Repositório de métricas com isolamento estrutural por `user_id`.

    O usuário é recebido na construção e nenhum método público aceita `user_id`
    (§18.6).
    """

    def __init__(self, user_id: int, conn: sqlite3.Connection):
        self._user_id = user_id
        self._conn = conn

    def economic_totals(self, start: str, end: str) -> dict:
        row = self._conn.execute('''
          SELECT COALESCE(SUM(income_cents), 0) AS income,
                 COALESCE(SUM(expense_cents), 0) AS expense
          FROM v_economic_events
          WHERE user_id = ? AND date >= ? AND date <= ?
        ''', (self._user_id, start, end)).fetchone()
        return {'income_cents': row['income'], 'expense_cents': row['expense']}

    def cash_totals(self, start: str, end: str) -> dict:
        row = self._conn.execute('''
          SELECT COALESCE(SUM(inflow_cents), 0) AS inflow,
                 COALESCE(SUM(outflow_cents), 0) AS outflow
          FROM v_cash_events
          WHERE user_id = ? AND date >= ? AND date <= ?
        ''', (self._user_id, start, end)).fetchone()
        return {'inflow_cents': row['inflow'], 'outflow_cents': row['outflow']}

    def available_balance_cents(self) -> int:
        row = self._conn.execute('''
          SELECT COALESCE(SUM(balance_cents), 0) AS total
          FROM v_account_balance
          WHERE user_id = ? AND type IN ('checking', 'cash')
        ''', (self._user_id,)).fetchone()
        return row['total']

    # ---- Fase 1: métricas do dashboard ----

    def _account_coverage(self):
        """Cobertura por conta: `tracking_start_date` ou primeiro lançamento."""
        return self._conn.execute('''
          SELECT a.id, a.name, a.type,
                 NULLIF(a.tracking_start_date, '') AS tracking_start,
                 MIN(t.date) AS first_tx
          FROM accounts a
          LEFT JOIN transactions t
            ON t.account_id = a.id AND t.user_id = ?
            AND (t.deleted_at IS NULL OR t.deleted_at = '')
          WHERE a.user_id = ?
          GROUP BY a.id, a.name, a.type, a.tracking_start_date
          ORDER BY a.id
        ''', (self._user_id, self._user_id)).fetchall()

    @staticmethod
    def _coverage_state(entities, start, end, has_data):
        """Classifica a cobertura de um período conforme §12.7.

        Estados: `sem_informacao` (período anterior à cobertura), `parcial`
        (algumas entidades sem cobertura no período), `zero_confirmado`
        (coberto e sem lançamentos) e `com_dados` (coberto e com dados).
        """
        if not entities:
            return {'state': 'sem_informacao', 'since': None,
                    'accounts_without_coverage': []}
        covered = []
        without = []
        for entity in entities:
            since = entity['tracking_start'] or entity['first_tx']
            if since is None:
                without.append(entity['name'])
            else:
                covered.append((entity['name'], since))
        if not covered:
            return {'state': 'sem_informacao', 'since': None,
                    'accounts_without_coverage': without}
        since = min(item[1] for item in covered)
        if end < since:
            return {'state': 'sem_informacao', 'since': since,
                    'accounts_without_coverage': without}
        partial = [name for name, start_date in covered if start_date > start]
        partial += without
        if partial:
            return {'state': 'parcial', 'since': since,
                    'accounts_without_coverage': partial}
        state = 'zero_confirmado' if not has_data else 'com_dados'
        return {'state': state, 'since': since,
                'accounts_without_coverage': []}

    @staticmethod
    def _rate(label, result_cents, denominator_cents):
        percent = None
        if denominator_cents is not None and denominator_cents > 0:
            percent = round(result_cents * 100.0 / denominator_cents, 2)
        return {'label': label, 'percent': percent,
                'numerator_cents': result_cents,
                'denominator_cents': denominator_cents}

    def available_balance(self):
        """Posição: saldo disponível (contas monetárias) + cobertura (§5.2)."""
        accounts = self._conn.execute(
            "SELECT id, name FROM accounts "
            "WHERE user_id = ? AND type IN ('checking', 'cash') ORDER BY id",
            (self._user_id,)).fetchall()
        if not accounts:
            return {'balance_cents': 0, 'account_count': 0,
                    'reference_date': date.today().isoformat(),
                    'coverage': {'state': 'sem_informacao', 'since': None,
                                 'accounts_without_coverage': []}}
        monetary_ids = {row['id'] for row in accounts}
        entities = [e for e in self._account_coverage()
                    if e['id'] in monetary_ids]
        without = [e['name'] for e in entities
                   if e['tracking_start'] is None and e['first_tx'] is None]
        dates = [e['tracking_start'] or e['first_tx'] for e in entities
                 if e['tracking_start'] or e['first_tx']]
        since = min(dates) if dates else None
        if without:
            coverage = {'state': 'parcial', 'since': since,
                        'accounts_without_coverage': without}
        else:
            coverage = {'state': 'com_dados', 'since': since,
                        'accounts_without_coverage': []}
        return {'balance_cents': self.available_balance_cents(),
                'account_count': len(accounts),
                'reference_date': date.today().isoformat(),
                'coverage': coverage}

    @staticmethod
    def _balance_at(account_id, init, deltas, up_to):
        balance = init
        for date_value, delta in deltas.get(account_id, []):
            if date_value <= up_to:
                balance += delta
        return balance

    def transactions(self, start, end, type_filter=None, category_id=None,
                     account_ids=None, counterparty_ids=None, tag_ids=None,
                     transaction_types=None, transaction_statuses=None):
        """Lançamentos do período (drill-down §11.1), com informações de origem.

        Por padrão retorna apenas lançamentos realizados (`confirmed`); o filtro
        `transaction_statuses` permite incluir outras situações (§4.4).
        """
        types = transaction_types
        if types is None and type_filter:
            types = [type_filter]
        statuses = transaction_statuses
        if statuses is None:
            statuses = ['confirmed']
        clauses, fparams = self._event_filters(
            't', account_ids,
            [category_id] if category_id is not None else None,
            counterparty_ids, tag_ids, types, statuses)
        params = [self._user_id, start, end, *fparams]
        sql = '''
          SELECT t.id, t.date, t.description, t.amount_cents, t.type,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 COALESCE(a.name, '') AS account_name,
                 COALESCE(t.counterparty_name, '') AS counterparty_name,
                 t.invoice_id AS invoice_id,
                 COALESCE(NULLIF(t.status, ''), 'confirmed') AS status,
                 COALESCE(t.payment_method, '') AS payment_method,
                 COALESCE(t.source_origin, 'manual') AS source_origin
          FROM transactions t
          LEFT JOIN categories c ON c.id = t.category_id
          LEFT JOIN accounts a ON a.id = t.account_id
          WHERE t.user_id = ? AND t.date BETWEEN ? AND ?
            AND (t.deleted_at IS NULL OR t.deleted_at = '')
        '''
        sql += clauses + ' ORDER BY t.date DESC, t.id DESC'
        return [dict(row) for row in self._conn.execute(sql, params).fetchall()]

    def quality_summary(self):
        """Alertas de qualidade material (erros/avisos) para o dashboard."""
        rows = self._conn.execute('''
          SELECT severity, type, COUNT(*) AS count
          FROM quality_occurrences
          WHERE user_id = ?
          GROUP BY severity, type
          ORDER BY severity, count DESC
        ''', (self._user_id,)).fetchall()
        by_severity = {'error': 0, 'warning': 0, 'info': 0}
        top_types = []
        for row in rows:
            severity = row['severity']
            count = row['count']
            if severity in by_severity:
                by_severity[severity] += count
            if severity in ('error', 'warning'):
                top_types.append({'type': row['type'], 'severity': severity,
                                  'count': count})
        return {'total': sum(by_severity.values()),
                'material': by_severity['error'] + by_severity['warning'],
                'by_severity': by_severity, 'top_types': top_types}

    def quality_occurrences(self) -> list[sqlite3.Row]:
        return self._conn.execute(
            'SELECT * FROM quality_occurrences WHERE user_id = ? ORDER BY id',
            (self._user_id,)).fetchall()

    # ---- Fase 2: filtros, granularidade, comparação e saldo por conta ----

    @staticmethod
    def _event_filters(alias, account_ids=None, category_ids=None,
                       counterparty_ids=None, tag_ids=None,
                       transaction_types=None, transaction_statuses=None):
        """Constrói cláusulas de filtro sobre uma view/relação de eventos.

        Retorna `(sql, params)`, onde `sql` é uma sequência de `` AND ...``
        (para usar dentro de um ``JOIN ... ON`` ou de um ``WHERE``) e `params`
        são os argumentos correspondentes. Categorias vazias (`''`/`None`)
        significam "sem categoria" (§5.4/§19.2).
        """
        clauses: list[str] = []
        params: list = []

        def _in(column, values):
            if values is not None and values:
                clauses.append(
                    f'{alias}.{column} IN ({",".join("?" * len(values))})')
                params.extend(values)

        _in('account_id', account_ids)
        _in('counterparty_id', counterparty_ids)
        _in('type', transaction_types)
        if category_ids is not None and category_ids:
            real = [c for c in category_ids if c not in (None, '')]
            has_uncategorized = any(c in (None, '') for c in category_ids)
            parts = []
            if real:
                parts.append(f'{alias}.category_id IN ({",".join("?" * len(real))})')
                params.extend(real)
            if has_uncategorized:
                parts.append(
                    f"({alias}.category_id IS NULL OR {alias}.category_id = '')")
            if parts:
                clauses.append('(' + ' OR '.join(parts) + ')')
        if tag_ids is not None and tag_ids:
            clauses.append(
                'EXISTS (SELECT 1 FROM transaction_tags tt '
                f'WHERE tt.transaction_id = {alias}.id AND '
                f'tt.tag_id IN ({",".join("?" * len(tag_ids))}))')
            params.extend(tag_ids)
        if transaction_statuses is not None and transaction_statuses:
            clauses.append(
                f"COALESCE(NULLIF({alias}.status, ''), 'confirmed') IN "
                f'({",".join("?" * len(transaction_statuses))})')
            params.extend(transaction_statuses)
        return ''.join(f' AND {c}' for c in clauses), params

    @staticmethod
    def _bucket_exprs(granularity, alias):
        """Expressões de agrupamento/ordenação por granularidade (§4.2, §18.5)."""
        if granularity == 'day':
            return f'{alias}.date', f'{alias}.date', f'{alias}.date'
        if granularity == 'week':
            return (f'{alias}.year_week', f'{alias}.year_week',
                    f'MIN({alias}.date)')
        if granularity == 'month':
            return ("printf('%04d-%02d', cd.year, cd.month)", 'cd.year, cd.month',
                    'MIN(cd.date)')
        if granularity == 'quarter':
            return ("printf('%04d-Q%d', cd.year, cd.quarter)", 'cd.year, cd.quarter',
                    'MIN(cd.date)')
        if granularity == 'year':
            return ("printf('%04d', cd.year)", 'cd.year', 'MIN(cd.date)')
        raise ValueError(f'Granularidade inválida: {granularity}')

    def _calendar_buckets(self, start, end, granularity):
        """Datas de início/fim por intervalo de calendário (§4.2)."""
        key, group, order = self._bucket_exprs(granularity, 'cd')
        rows = self._conn.execute(f'''
          SELECT {key} AS bucket_key, MIN(cd.date) AS bucket_start,
                 MAX(cd.date) AS bucket_end
          FROM calendar_dim cd
          WHERE cd.date BETWEEN ? AND ?
          GROUP BY {group}
          ORDER BY {order}
        ''', (start, end)).fetchall()
        return rows

    @staticmethod
    def _shift_year(value: date, delta: int) -> date:
        try:
            return value.replace(year=value.year + delta)
        except ValueError:
            return value.replace(year=value.year + delta, day=28)

    @staticmethod
    def _comparison_range(start: date, end: date, mode):
        """Faixa de comparação conforme §4.3 (período anterior equivalente ou
        mesmo período do ano anterior)."""
        if mode == 'previous_period':
            length = (end - start).days + 1
            return start - timedelta(days=length), end - timedelta(days=length)
        if mode == 'previous_year':
            return (AnalyticsRepository._shift_year(start, -1),
                    AnalyticsRepository._shift_year(end, -1))
        return None

    def _comparison_state(self, entities, comp_start, comp_end, has_data):
        """Mapeia a cobertura da faixa de comparação para §4.3/§12.7."""
        state = self._coverage_state(
            entities, comp_start, comp_end, has_data)['state']
        if state == 'sem_informacao':
            return 'indisponivel'
        if state == 'parcial':
            return 'parcial'
        return 'ok'

    def _flow_totals(self, view, income_col, expense_col, start, end,
                     account_ids, category_ids, counterparty_ids, tag_ids,
                     transaction_types, transaction_statuses):
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        row = self._conn.execute(f'''
          SELECT COALESCE(SUM(e.{income_col}), 0) AS income,
                 COALESCE(SUM(e.{expense_col}), 0) AS expense
          FROM {view} e
          WHERE e.user_id = ? AND e.date >= ? AND e.date <= ?{clauses}
        ''', (self._user_id, start, end, *fparams)).fetchone()
        return {'income_cents': row['income'], 'expense_cents': row['expense']}

    def flow_summary(self, regime, start, end, comparison='none',
                     account_ids=None, category_ids=None, counterparty_ids=None,
                     tag_ids=None, transaction_types=None,
                     transaction_statuses=None):
        """Fluxos do período (receitas/despesas/resultado) + taxa do regime."""
        if regime == 'caixa':
            view, income_col, expense_col = (
                'v_cash_events', 'inflow_cents', 'outflow_cents')
            label = 'Taxa de superávit de caixa'
        else:
            view, income_col, expense_col = (
                'v_economic_events', 'income_cents', 'expense_cents')
            label = 'Taxa de resultado econômico'
        totals = self._flow_totals(
            view, income_col, expense_col, start, end, account_ids,
            category_ids, counterparty_ids, tag_ids, transaction_types,
            transaction_statuses)
        income = totals['income_cents']
        expense = totals['expense_cents']
        result = income - expense
        entities = self._account_coverage()
        coverage = self._coverage_state(
            entities, start, end, income != 0 or expense != 0)
        result_payload = {'regime': regime, 'income_cents': income,
                          'expense_cents': expense, 'result_cents': result,
                          'rate': self._rate(label, result, income),
                          'coverage': coverage, 'comparison': None}
        if comparison != 'none':
            result_payload['comparison'] = self._flow_comparison(
                regime, view, income_col, expense_col, start, end, comparison,
                entities, account_ids, category_ids, counterparty_ids,
                tag_ids, transaction_types, transaction_statuses)
        return result_payload

    def _flow_comparison(self, regime, view, income_col, expense_col, start, end,
                         mode, entities, account_ids, category_ids,
                         counterparty_ids, tag_ids, transaction_types,
                         transaction_statuses):
        comp_range = self._comparison_range(
            date.fromisoformat(start), date.fromisoformat(end), mode)
        comp_start, comp_end = comp_range[0].isoformat(), comp_range[1].isoformat()
        totals = self._flow_totals(
            view, income_col, expense_col, comp_start, comp_end, account_ids,
            category_ids, counterparty_ids, tag_ids, transaction_types,
            transaction_statuses)
        has_data = totals['income_cents'] != 0 or totals['expense_cents'] != 0
        state = self._comparison_state(entities, comp_start, comp_end, has_data)

        def variation(current, previous):
            if previous is None or previous == 0:
                return None
            return round((current - previous) * 100.0 / previous, 2)

        current = self._flow_totals(
            view, income_col, expense_col, start, end, account_ids,
            category_ids, counterparty_ids, tag_ids, transaction_types,
            transaction_statuses)
        return {
            'mode': mode, 'state': state, 'start': comp_start, 'end': comp_end,
            'income_cents': totals['income_cents'],
            'expense_cents': totals['expense_cents'],
            'result_cents': totals['income_cents'] - totals['expense_cents'],
            'income_variation_percent': variation(
                current['income_cents'], totals['income_cents']),
            'expense_variation_percent': variation(
                current['expense_cents'], totals['expense_cents']),
        }

    def flow_series(self, regime, start, end, granularity='month',
                    comparison='none', account_ids=None, category_ids=None,
                    counterparty_ids=None, tag_ids=None,
                    transaction_types=None, transaction_statuses=None):
        """§6.2 — Receitas × despesas × resultado, por granularidade, com
        comparação temporal (§4.2, §4.3)."""
        if regime == 'caixa':
            view, income_col, expense_col = (
                'v_cash_events', 'inflow_cents', 'outflow_cents')
        else:
            view, income_col, expense_col = (
                'v_economic_events', 'income_cents', 'expense_cents')
        series = self._flow_series_buckets(
            view, income_col, expense_col, start, end, granularity, account_ids,
            category_ids, counterparty_ids, tag_ids, transaction_types,
            transaction_statuses)
        payload = {'granularity': granularity, 'series': series,
                   'comparison': None}
        if comparison != 'none':
            payload['comparison'] = self._flow_series_comparison(
                view, income_col, expense_col, start, end, granularity,
                comparison, account_ids, category_ids, counterparty_ids,
                tag_ids, transaction_types, transaction_statuses)
        return payload

    def _flow_series_buckets(self, view, income_col, expense_col, start, end,
                             granularity, account_ids, category_ids,
                             counterparty_ids, tag_ids, transaction_types,
                             transaction_statuses):
        key, group, order = self._bucket_exprs(granularity, 'cd')
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        rows = self._conn.execute(f'''
          SELECT {key} AS period, MIN(cd.date) AS bucket_start,
                 MAX(cd.date) AS bucket_end,
                 COALESCE(SUM(e.{income_col}), 0) AS income_cents,
                 COALESCE(SUM(e.{expense_col}), 0) AS expense_cents
          FROM calendar_dim cd
          LEFT JOIN {view} e
            ON e.date = cd.date AND e.user_id = ?{clauses}
          WHERE cd.date BETWEEN ? AND ?
          GROUP BY {group}
          ORDER BY {order}
        ''', (self._user_id, *fparams, start, end)).fetchall()
        entities = self._account_coverage()
        buckets = []
        for row in rows:
            income = row['income_cents']
            expense = row['expense_cents']
            buckets.append({
                'period': row['period'],
                'bucket_start': row['bucket_start'],
                'bucket_end': row['bucket_end'],
                'income_cents': income,
                'expense_cents': expense,
                'result_cents': income - expense,
                'coverage': self._coverage_state(
                    entities, row['bucket_start'], row['bucket_end'],
                    income != 0 or expense != 0),
            })
        return buckets

    def _flow_series_comparison(self, view, income_col, expense_col, start, end,
                                granularity, mode, account_ids, category_ids,
                                counterparty_ids, tag_ids, transaction_types,
                                transaction_statuses):
        comp_range = self._comparison_range(
            date.fromisoformat(start), date.fromisoformat(end), mode)
        comp_start, comp_end = comp_range[0].isoformat(), comp_range[1].isoformat()
        series = self._flow_series_buckets(
            view, income_col, expense_col, comp_start, comp_end, granularity,
            account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        has_data = any(b['income_cents'] != 0 or b['expense_cents'] != 0
                       for b in series)
        state = self._comparison_state(
            self._account_coverage(), comp_start, comp_end, has_data)
        return {'mode': mode, 'state': state, 'start': comp_start,
                'end': comp_end, 'series': series}

    def flow_evolution(self, regime, start, end, granularity='month',
                       account_ids=None, category_ids=None,
                       counterparty_ids=None, tag_ids=None,
                       transaction_types=None, transaction_statuses=None):
        """Evolução de receitas × despesas por granularidade (§5.3/§6.2).

        Mantém a assinatura da Fase 1 (lista de buckets) para compatibilidade;
        a granularidade é opcional e o padrão permanece mensal.
        """
        if regime == 'caixa':
            view, income_col, expense_col = (
                'v_cash_events', 'inflow_cents', 'outflow_cents')
        else:
            view, income_col, expense_col = (
                'v_economic_events', 'income_cents', 'expense_cents')
        return self._flow_series_buckets(
            view, income_col, expense_col, start, end, granularity, account_ids,
            category_ids, counterparty_ids, tag_ids, transaction_types,
            transaction_statuses)

    def _balance_deltas(self, account_ids):
        sql = ('SELECT id, name, COALESCE(initial_balance_cents, 0) AS init '
               "FROM accounts WHERE user_id = ? AND type IN ('checking', 'cash')")
        params = [self._user_id]
        if account_ids:
            sql += ' AND id IN (%s)' % ','.join('?' * len(account_ids))
            params.extend(account_ids)
        sql += ' ORDER BY id'
        accounts = self._conn.execute(sql, params).fetchall()
        deltas = {}
        if accounts:
            ids = [row['id'] for row in accounts]
            placeholders = ','.join('?' for _ in ids)
            rows = self._conn.execute(f'''
              SELECT account_id, date,
                     SUM(CASE WHEN type = 'income' THEN amount_cents
                              WHEN type = 'transfer_in' THEN amount_cents
                              WHEN type = 'expense' THEN -amount_cents
                              WHEN type = 'transfer_out' THEN -amount_cents
                              ELSE 0 END) AS delta
              FROM transactions
              WHERE user_id = ? AND account_id IN ({placeholders})
                AND (deleted_at IS NULL OR deleted_at = '')
              GROUP BY account_id, date
              ORDER BY account_id, date
            ''', (self._user_id, *ids)).fetchall()
            for row in rows:
                deltas.setdefault(row['account_id'], []).append(
                    (row['date'], row['delta']))
        return accounts, deltas

    def balance_series(self, start, end, granularity='month', account_ids=None,
                       comparison='none'):
        """§6.3 — Saldo consolidado e por conta no fechamento de cada período."""
        accounts, deltas = self._balance_deltas(account_ids)
        buckets = self._calendar_buckets(start, end, granularity)
        entities = [e for e in self._account_coverage()
                    if e['type'] in ('checking', 'cash')]
        if account_ids:
            wanted = set(account_ids)
            entities = [e for e in entities if e['id'] in wanted]
        series = []
        for bucket in buckets:
            bucket_end = bucket['bucket_end']
            coverage = self._coverage_state(
                entities, bucket['bucket_start'], bucket_end, has_data=True)
            if coverage['state'] == 'sem_informacao':
                consolidated = None
                per_account = None
            else:
                consolidated = sum(
                    self._balance_at(account['id'], account['init'], deltas,
                                     bucket_end)
                    for account in accounts)
                per_account = [{
                    'id': account['id'], 'name': account['name'],
                    'balance_cents': self._balance_at(
                        account['id'], account['init'], deltas, bucket_end),
                } for account in accounts]
            series.append({'period': bucket['bucket_key'],
                           'bucket_end': bucket_end,
                           'balance_cents': consolidated,
                           'coverage': coverage,
                           'accounts': per_account or []})
        payload = {'granularity': granularity, 'accounts': [
            {'id': account['id'], 'name': account['name']}
            for account in accounts], 'series': series, 'comparison': None}
        if comparison != 'none':
            payload['comparison'] = self._balance_comparison(
                start, end, granularity, comparison, accounts, deltas, entities)
        return payload

    def _balance_comparison(self, start, end, granularity, mode, accounts,
                            deltas, entities):
        comp_range = self._comparison_range(
            date.fromisoformat(start), date.fromisoformat(end), mode)
        comp_start, comp_end = comp_range[0].isoformat(), comp_range[1].isoformat()
        buckets = self._calendar_buckets(comp_start, comp_end, granularity)
        series = []
        for bucket in buckets:
            bucket_end = bucket['bucket_end']
            coverage = self._coverage_state(
                entities, bucket['bucket_start'], bucket_end, has_data=True)
            balance = None
            if coverage['state'] != 'sem_informacao':
                balance = sum(
                    self._balance_at(account['id'], account['init'], deltas,
                                     bucket_end)
                    for account in accounts)
            series.append({'period': bucket['bucket_key'],
                           'bucket_end': bucket_end,
                           'balance_cents': balance, 'coverage': coverage})
        has_data = any(b['balance_cents'] is not None for b in series)
        state = self._comparison_state(entities, comp_start, comp_end, has_data)
        return {'mode': mode, 'state': state, 'start': comp_start,
                'end': comp_end, 'series': series}

    def balance_evolution(self, start, end, account_ids=None):
        """Saldo consolidado no fechamento de cada mês (compatível com Fase 1)."""
        accounts, deltas = self._balance_deltas(account_ids)
        months = self._conn.execute('''
          SELECT MIN(date) AS month_start, MAX(date) AS month_end
          FROM calendar_dim
          WHERE date BETWEEN ? AND ?
          GROUP BY year, month
          ORDER BY year, month
        ''', (start, end)).fetchall()
        entities = [e for e in self._account_coverage()
                    if e['type'] in ('checking', 'cash')]
        if account_ids:
            wanted = set(account_ids)
            entities = [e for e in entities if e['id'] in wanted]
        buckets = []
        for month in months:
            month_end = month['month_end']
            coverage = self._coverage_state(
                entities, month['month_start'], month_end, has_data=True)
            balance = None
            if coverage['state'] != 'sem_informacao':
                balance = sum(
                    self._balance_at(account['id'], account['init'], deltas,
                                     month_end)
                    for account in accounts)
            buckets.append({'period': month_end[:7], 'month_end': month_end,
                            'balance_cents': balance, 'coverage': coverage})
        return buckets

    def expense_by_category(self, start, end, account_ids=None,
                            category_ids=None, counterparty_ids=None,
                            tag_ids=None, transaction_types=None,
                            transaction_statuses=None):
        """Distribuição de despesas por categoria (regime econômico, §5.4)."""
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        rows = self._conn.execute(f'''
          SELECT e.category_id,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 SUM(e.expense_cents) AS total_cents,
                 COUNT(*) AS transaction_count
          FROM v_economic_events e
          LEFT JOIN categories c ON c.id = e.category_id
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.expense_cents != 0{clauses}
          GROUP BY e.category_id, c.name
          ORDER BY total_cents DESC
        ''', (self._user_id, start, end, *fparams)).fetchall()
        total = sum(row['total_cents'] for row in rows)
        return [{
            'category_id': row['category_id'],
            'category_name': row['category_name'],
            'total_cents': row['total_cents'],
            'percent': round(row['total_cents'] * 100.0 / total, 2)
            if total else 0.0,
            'transaction_count': row['transaction_count'],
        } for row in rows]

    def filter_options(self):
        """Opções de filtro do usuário (seletores da interface, §4.4)."""
        def rows(sql, params):
            return [dict(row) for row in self._conn.execute(sql, params).fetchall()]

        accounts = rows(
            'SELECT id, name, type FROM accounts '
            "WHERE user_id = ? AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY name', (self._user_id,))
        categories = rows(
            'SELECT id, name, parent_id, type FROM categories '
            "WHERE user_id = ? AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY name', (self._user_id,))
        counterparties = rows(
            'SELECT id, name FROM counterparties '
            "WHERE user_id = ? AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY name', (self._user_id,))
        tags = rows(
            'SELECT id, name FROM tags WHERE user_id = ? ORDER BY name',
            (self._user_id,))
        types = [row['type'] for row in self._conn.execute(
            'SELECT DISTINCT type FROM transactions '
            "WHERE user_id = ? AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY type', (self._user_id,)).fetchall()]
        statuses = [row['status'] for row in self._conn.execute(
            "SELECT DISTINCT COALESCE(NULLIF(status, ''), 'confirmed') AS status "
            'FROM transactions '
            "WHERE user_id = ? AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY status', (self._user_id,)).fetchall()]
        return {
            'accounts': accounts,
            'cards': [a for a in accounts if a['type'] == 'credit_card'],
            'categories': categories,
            'counterparties': counterparties,
            'tags': tags,
            'transaction_types': types,
            'transaction_statuses': statuses,
        }

    # ---- Fase 3: dívidas e cartões ----

    def _debt_installments(self):
        """Todas as parcelas (canônicas) do usuário, em ordem de vencimento."""
        return [dict(row) for row in self._conn.execute(
            'SELECT * FROM v_debt_installments WHERE user_id = ? '
            'ORDER BY due_date, installment_number',
            (self._user_id,)).fetchall()]

    def _debt_contracts(self):
        return [dict(row) for row in self._conn.execute(
            'SELECT id, name, account_id, type, status, '
            'total_amount_cents, total_installments, '
            'tracking_start_date, start_date '
            'FROM loan_contracts WHERE user_id = ? '
            "AND (deleted_at IS NULL OR deleted_at = '') ORDER BY id",
            (self._user_id,)).fetchall()]

    def _debt_entities(self):
        """Entidades (contratos) para classificação de cobertura (§12.7)."""
        return [{
            'name': c['name'],
            'tracking_start': c['tracking_start_date'] or c['start_date'],
        } for c in self._debt_contracts()]

    def _economic_income_buckets(self, start, end, granularity='month'):
        """Receita econômica (competência) por intervalo de calendário."""
        key, group, order = self._bucket_exprs(granularity, 'cd')
        rows = self._conn.execute(f'''
          SELECT {key} AS period, MIN(cd.date) AS bucket_start,
                 MAX(cd.date) AS bucket_end,
                 COALESCE(SUM(e.income_cents), 0) AS income_cents
          FROM calendar_dim cd
          LEFT JOIN v_economic_events e
            ON e.date = cd.date AND e.user_id = ?
          WHERE cd.date BETWEEN ? AND ?
          GROUP BY {group}
          ORDER BY {order}
        ''', (self._user_id, start, end)).fetchall()
        return {row['period']: row['income_cents'] for row in rows}

    def debt_summary(self, reference_date):
        """Indicadores da aba Dívidas e Cartões (§9.1)."""
        installments = self._debt_installments()
        contracts = self._debt_contracts()
        outstanding = sum(i['installment_total_cents'] for i in installments
                          if not i['is_paid'])
        month = reference_date[:7]
        month_inst = [i for i in installments if i['due_date'][:7] == month]
        paid = [i for i in installments if i['is_paid']]
        principal_paid = sum(i['principal_cents'] for i in paid)
        contracted = sum(int(c['total_amount_cents'] or 0) for c in contracts)
        principal_balance = None
        breakdown_available = all(
            i['principal_cents'] + i['interest_cents'] + i['fees_cents'] > 0
            for i in installments)
        if breakdown_available:
            principal_balance = contracted - principal_paid
        month_installments = sum(i['installment_total_cents'] for i in month_inst)
        if breakdown_available:
            month_interest = sum(i['interest_cents'] for i in month_inst)
            month_amortization = sum(i['principal_cents'] for i in month_inst)
            month_fees = sum(i['fees_cents'] for i in month_inst)
        else:
            # §12.6: valores desconhecidos não são tratados como zero.
            month_interest = month_amortization = month_fees = None
        income = self._conn.execute(
            'SELECT COALESCE(SUM(income_cents), 0) AS total '
            'FROM v_economic_events WHERE user_id = ? AND date LIKE ?',
            (self._user_id, month + '%')).fetchone()['total']
        commitment = self._rate('Comprometimento da renda',
                                month_installments, income)
        upcoming = self._conn.execute(
            'SELECT COUNT(*) AS n FROM invoices '
            'WHERE user_id = ? AND due_date >= ? AND status != ?',
            (self._user_id, reference_date, 'paid')).fetchone()['n']
        return {
            'reference_date': reference_date,
            'outstanding_balance_cents': outstanding,
            'principal_balance_cents': principal_balance,
            'breakdown_available': breakdown_available,
            'month_installments_cents': month_installments,
            'month_interest_cents': month_interest,
            'month_amortization_cents': month_amortization,
            'month_fees_cents': month_fees,
            'active_contracts': sum(
                1 for c in contracts if c['status'] == 'active'),
            'upcoming_invoices': upcoming,
            'income_commitment': commitment,
            'coverage': self._coverage_state(
                self._debt_entities(), reference_date[:8] + '01',
                reference_date, has_data=bool(installments)),
        }

    def debt_evolution(self, start, end, granularity='month', loan_ids=None):
        """§9.2 — Evolução do saldo devedor: posição prevista × realizada."""
        installments = self._debt_installments()
        if loan_ids:
            wanted = set(loan_ids)
            installments = [i for i in installments if i['loan_id'] in wanted]
        buckets = self._calendar_buckets(start, end, granularity)
        contracts = self._debt_contracts()
        if loan_ids:
            wanted = set(loan_ids)
            contracts = [c for c in contracts if c['id'] in wanted]
        series = []
        for bucket in buckets:
            bucket_end = bucket['bucket_end']
            scheduled = sum(i['installment_total_cents'] for i in installments
                            if i['due_date'] > bucket_end)
            realized = sum(i['installment_total_cents'] for i in installments
                           if not (i['is_paid'] and i['paid_date']
                                   and i['paid_date'] <= bucket_end))
            by_contract = []
            for contract in contracts:
                cid = contract['id']
                c_inst = [i for i in installments if i['loan_id'] == cid]
                by_contract.append({
                    'loan_id': cid, 'name': contract['name'],
                    'balance_cents': sum(
                        i['installment_total_cents'] for i in c_inst
                        if not (i['is_paid'] and i['paid_date']
                                and i['paid_date'] <= bucket_end)),
                    'scheduled_balance_cents': sum(
                        i['installment_total_cents'] for i in c_inst
                        if i['due_date'] > bucket_end),
                })
            series.append({
                'period': bucket['bucket_key'],
                'bucket_end': bucket_end,
                'balance_cents': realized,
                'scheduled_balance_cents': scheduled,
                'coverage': self._coverage_state(
                    self._debt_entities(), bucket['bucket_start'], bucket_end,
                    has_data=any(i['due_date'] <= bucket_end
                                 for i in installments)),
                'by_contract': by_contract,
            })
        return {'granularity': granularity,
                'contracts': [{'id': c['id'], 'name': c['name'],
                               'institution': ''} for c in contracts],
                'series': series, 'comparison': None}

    def debt_composition(self, start, end, granularity='month', loan_ids=None):
        """§9.3 — Composição das prestações (amortização/juros/encargos)."""
        installments = self._debt_installments()
        if loan_ids:
            wanted = set(loan_ids)
            installments = [i for i in installments if i['loan_id'] in wanted]
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            bucket_inst = [i for i in installments
                           if bucket['bucket_start'] <= i['due_date']
                           <= bucket['bucket_end']]
            amortization = sum(i['principal_cents'] for i in bucket_inst)
            interest = sum(i['interest_cents'] for i in bucket_inst)
            fees = sum(i['fees_cents'] for i in bucket_inst)
            total = sum(i['installment_total_cents'] for i in bucket_inst)
            series.append({
                'period': bucket['bucket_key'],
                'bucket_start': bucket['bucket_start'],
                'bucket_end': bucket['bucket_end'],
                'amortization_cents': amortization,
                'interest_cents': interest,
                'fees_cents': fees,
                'total_cents': total,
                'origem': self._composition_origem(bucket_inst),
                'interest_percent': round(interest * 100.0 / total, 2)
                if total else 0.0,
            })
        return {'granularity': granularity, 'series': series}

    @staticmethod
    def _composition_origem(bucket_inst):
        """Origem agregada de um intervalo (§9.3/§12.3)."""
        if not bucket_inst:
            return 'informado'
        if all(i['principal_cents'] + i['interest_cents'] + i['fees_cents'] == 0
               for i in bucket_inst):
            return 'nao_informado'
        origens = {i['origem'] for i in bucket_inst}
        if origens == {'informado'}:
            return 'informado'
        if origens == {'calculado'}:
            return 'calculado'
        return 'misto'

    def debt_future_schedule(self, reference_date, months=12, loan_ids=None):
        """§9.4 — Compromissos futuros (parcelas pendentes por mês)."""
        installments = [i for i in self._debt_installments() if not i['is_paid']]
        if loan_ids:
            wanted = set(loan_ids)
            installments = [i for i in installments if i['loan_id'] in wanted]
        end = date.fromisoformat(reference_date) + timedelta(days=months * 31)
        end = end.isoformat()
        buckets = self._calendar_buckets(reference_date, end, 'month')
        series = []
        for bucket in buckets:
            total = sum(i['installment_total_cents'] for i in installments
                        if bucket['bucket_start'] <= i['due_date']
                        <= bucket['bucket_end'])
            series.append({'period': bucket['bucket_key'],
                           'bucket_start': bucket['bucket_start'],
                           'installments_cents': total})
        return {'granularity': 'month', 'series': series}

    def debt_income_commitment(self, start, end, granularity='month'):
        """§9.5 — Comprometimento mensal da renda."""
        installments = self._debt_installments()
        income = self._economic_income_buckets(start, end, granularity)
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            total = sum(i['installment_total_cents'] for i in installments
                        if bucket['bucket_start'] <= i['due_date']
                        <= bucket['bucket_end'])
            reference = income.get(bucket['bucket_key'], 0)
            percent = None
            if reference > 0:
                percent = round(total * 100.0 / reference, 2)
            series.append({'period': bucket['bucket_key'],
                           'installments_cents': total,
                           'reference_income_cents': reference,
                           'commitment_percent': percent})
        return {'granularity': granularity, 'series': series}

    def financial_costs(self, start, end, granularity='month', loan_ids=None):
        """Custos financeiros realizados (juros + encargos) e relativos à renda."""
        paid = [i for i in self._debt_installments() if i['is_paid']
                and i['paid_date'] and start <= i['paid_date'] <= end]
        if loan_ids:
            wanted = set(loan_ids)
            paid = [i for i in paid if i['loan_id'] in wanted]
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            bucket_paid = [i for i in paid
                           if bucket['bucket_start'] <= i['paid_date']
                           <= bucket['bucket_end']]
            series.append({
                'period': bucket['bucket_key'],
                'interest_cents': sum(i['interest_cents'] for i in bucket_paid),
                'fees_cents': sum(i['fees_cents'] for i in bucket_paid),
                'total_cents': sum(i['interest_cents'] + i['fees_cents']
                                   for i in bucket_paid),
            })
        total_interest = sum(i['interest_cents'] for i in paid)
        total_fees = sum(i['fees_cents'] for i in paid)
        income = sum(self._economic_income_buckets(
            start, end, granularity).values())
        return {
            'granularity': granularity,
            'series': series,
            'total': {'interest_cents': total_interest,
                      'fees_cents': total_fees,
                      'total_cents': total_interest + total_fees},
            'relative_to_income': self._rate(
                'Custos financeiros / renda', total_interest + total_fees, income),
        }

    def loan_contracts(self):
        """Lista de contratos (drill-down §11.1) com saldo devedor."""
        installments = self._debt_installments()
        result = []
        for contract in self._debt_contracts():
            c_inst = [i for i in installments if i['loan_id'] == contract['id']]
            outstanding = sum(i['installment_total_cents'] for i in c_inst
                              if not i['is_paid'])
            principal_balance = None
            if c_inst and all(i['principal_cents'] + i['interest_cents']
                              + i['fees_cents'] > 0 for i in c_inst):
                principal_balance = int(contract['total_amount_cents'] or 0) - sum(
                    i['principal_cents'] for i in c_inst if i['is_paid'])
            result.append({
                'id': contract['id'], 'name': contract['name'],
                'account_id': contract['account_id'],
                'type': contract['type'], 'status': contract['status'],
                'total_amount_cents': int(contract['total_amount_cents'] or 0),
                'total_installments': contract['total_installments'],
                'outstanding_balance_cents': outstanding,
                'principal_balance_cents': principal_balance,
                'paid_installments': sum(1 for i in c_inst if i['is_paid']),
            })
        return result

    def loan_installments(self, loan_id):
        """Parcelas de um contrato (drill-down) com origem e pagamento."""
        rows = self._conn.execute(
            'SELECT * FROM v_debt_installments WHERE user_id = ? AND loan_id = ? '
            'ORDER BY installment_number',
            (self._user_id, int(loan_id))).fetchall()
        return [dict(row) for row in rows]

    def _invoice_rows(self):
        return [dict(row) for row in self._conn.execute(
            'SELECT i.*, a.name AS card_name FROM invoices i '
            'LEFT JOIN accounts a ON a.id = i.account_id '
            'WHERE i.user_id = ? ORDER BY i.closing_date, i.id',
            (self._user_id,)).fetchall()]

    def _invoice_purchases(self, invoice_id):
        row = self._conn.execute(
            'SELECT COALESCE(SUM(amount_cents), 0) AS total FROM transactions '
            'WHERE user_id = ? AND invoice_id = ? AND type = ? '
            "AND (deleted_at IS NULL OR deleted_at = '') "
            "AND (refund_of_transaction_id IS NULL OR refund_of_transaction_id = '')",
            (self._user_id, int(invoice_id), 'expense')).fetchone()
        return row['total']

    def _invoice_payment(self, payment_transaction_id):
        if not payment_transaction_id:
            return 0
        row = self._conn.execute(
            'SELECT COALESCE(amount_cents, 0) AS amount FROM transactions '
            'WHERE id = ? AND user_id = ?',
            (int(payment_transaction_id), self._user_id)).fetchone()
        return row['amount'] if row else 0

    def _invoice_ledger(self, account_id):
        """Composição encadeada das faturas de um cartão (§9.7, §17.4 casos 2/3)."""
        invoices = [i for i in self._invoice_rows()
                    if i['account_id'] == int(account_id)]
        ledger = []
        carry_balance = 0
        carry_credit = 0
        for invoice in invoices:
            purchases = self._invoice_purchases(invoice['id'])
            payments = self._invoice_payment(invoice['payment_transaction_id'])
            total = int(invoice['total_cents'] or 0)
            effective_due = carry_balance + total - carry_credit
            carried = max(0, effective_due - payments)
            credit = max(0, payments - effective_due)
            entry = {
                'invoice_id': invoice['id'],
                'reference_month': invoice['reference_month'],
                'closing_date': invoice['closing_date'],
                'due_date': invoice['due_date'],
                'account_id': invoice['account_id'],
                'card_name': invoice['card_name'],
                'status': invoice['status'],
                'previous_balance_cents': carry_balance,
                'previous_credit_cents': carry_credit,
                'purchases_cents': purchases,
                'charges_cents': 0,
                'payments_cents': payments,
                'total_cents': total,
                'carried_to_next_cents': carried,
                'credit_to_next_cents': credit,
                'balance_cents': effective_due,
            }
            ledger.append(entry)
            carry_balance = carried
            carry_credit = credit
        return ledger

    def invoice_composition(self, invoice_id):
        """§9.7 — Composição de uma fatura (compras, encargos, crédito,
        pagamento e transporte de saldo), reconciliando o fechamento."""
        target = self._conn.execute(
            'SELECT * FROM invoices WHERE user_id = ? AND id = ?',
            (self._user_id, int(invoice_id))).fetchone()
        if target is None:
            return None
        for entry in self._invoice_ledger(target['account_id']):
            if entry['invoice_id'] == int(invoice_id):
                return entry
        return None

    def invoices(self):
        """Lista de faturas (drill-down §11.1) para abrir a composição."""
        return [{
            'invoice_id': i['id'],
            'reference_month': i['reference_month'],
            'card_name': i['card_name'],
            'closing_date': i['closing_date'],
            'due_date': i['due_date'],
            'total_cents': int(i['total_cents'] or 0),
            'status': i['status'],
        } for i in self._invoice_rows()]

    def invoice_evolution(self, start, end, granularity='month'):
        """§9.6 — Evolução das faturas (compras × pagamentos × saldo)."""
        invoices = [i for i in self._invoice_rows()
                    if start[:7] <= i['reference_month'] <= end[:7]]
        cards = [dict(row) for row in self._conn.execute(
            "SELECT id, name FROM accounts WHERE user_id = ? "
            "AND type = 'credit_card' "
            "AND (deleted_at IS NULL OR deleted_at = '') ORDER BY id",
            (self._user_id,)).fetchall()]
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            period = bucket['bucket_key']
            if granularity == 'month':
                month_invoices = [i for i in invoices
                                  if i['reference_month'] == period]
            else:
                month_invoices = [i for i in invoices
                                  if bucket['bucket_start'] <= i['closing_date']
                                  <= bucket['bucket_end']]
            purchases = sum(self._invoice_purchases(i['id'])
                            for i in month_invoices)
            payments = sum(self._invoice_payment(i['payment_transaction_id'])
                           for i in month_invoices)
            balance = sum(int(i['total_cents'] or 0) for i in month_invoices)
            series.append({'period': period, 'purchases_cents': purchases,
                           'payments_cents': payments, 'balance_cents': balance})
        return {'granularity': granularity,
                'cards': [{'id': c['id'], 'name': c['name']} for c in cards],
                'series': series}

    # ---- Fase 4: despesas, receitas por origem, projeção e alertas ----

    def expense_composition(self, start, end, granularity='month',
                            account_ids=None, category_ids=None,
                            counterparty_ids=None, tag_ids=None,
                            transaction_types=None, transaction_statuses=None):
        """§7.2–§7.4 — Despesas por categoria (ranking), evolução por categoria
        e composição mensal (absoluto/100%) em um único contrato: `categories`
        (agregado do período, ordenado por total) e `series` (por intervalo,
        com `items` por categoria e `total_cents` como denominador do %)."""
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        cat_rows = self._conn.execute(f'''
          SELECT e.category_id,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 SUM(e.expense_cents) AS total_cents, COUNT(*) AS transaction_count
          FROM v_economic_events e
          LEFT JOIN categories c ON c.id = e.category_id
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.expense_cents != 0{clauses}
          GROUP BY e.category_id, c.name
          ORDER BY total_cents DESC
        ''', (self._user_id, start, end, *fparams)).fetchall()
        categories = [{
            'category_id': row['category_id'],
            'category_name': row['category_name'],
            'total_cents': row['total_cents'],
            'transaction_count': row['transaction_count'],
        } for row in cat_rows]
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            rows = self._conn.execute(f'''
              SELECT e.category_id,
                     COALESCE(c.name, 'Sem categoria') AS category_name,
                     COALESCE(SUM(e.expense_cents), 0) AS total_cents
              FROM v_economic_events e
              LEFT JOIN categories c ON c.id = e.category_id
              WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
                AND e.expense_cents > 0{clauses}
              GROUP BY e.category_id, c.name
              ORDER BY total_cents DESC
            ''', (self._user_id, bucket['bucket_start'], bucket['bucket_end'],
                  *fparams)).fetchall()
            total = sum(row['total_cents'] for row in rows)
            items = [{
                'category_id': row['category_id'],
                'category_name': row['category_name'],
                'total_cents': row['total_cents'],
                'percent': round(row['total_cents'] * 100.0 / total, 2)
                if total else 0.0,
            } for row in rows]
            series.append({
                'period': bucket['bucket_key'],
                'bucket_start': bucket['bucket_start'],
                'bucket_end': bucket['bucket_end'],
                'total_cents': total, 'items': items,
            })
        return {'granularity': granularity, 'categories': categories,
                'series': series}

    def income_composition(self, start, end, granularity='month',
                           account_ids=None, category_ids=None,
                           counterparty_ids=None, tag_ids=None,
                           transaction_types=None, transaction_statuses=None):
        """§6.4 — Composição das receitas por origem (categoria de receita)."""
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        cat_rows = self._conn.execute(f'''
          SELECT e.category_id,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 SUM(e.income_cents) AS total_cents
          FROM v_economic_events e
          LEFT JOIN categories c ON c.id = e.category_id
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.income_cents > 0{clauses}
          GROUP BY e.category_id, c.name
          ORDER BY total_cents DESC
        ''', (self._user_id, start, end, *fparams)).fetchall()
        categories = [{
            'category_id': row['category_id'],
            'category_name': row['category_name'],
            'total_cents': row['total_cents'],
        } for row in cat_rows]
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            rows = self._conn.execute(f'''
              SELECT e.category_id,
                     COALESCE(c.name, 'Sem categoria') AS category_name,
                     COALESCE(SUM(e.income_cents), 0) AS total_cents
              FROM v_economic_events e
              LEFT JOIN categories c ON c.id = e.category_id
              WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
                AND e.income_cents > 0{clauses}
              GROUP BY e.category_id, c.name
              ORDER BY total_cents DESC
            ''', (self._user_id, bucket['bucket_start'], bucket['bucket_end'],
                  *fparams)).fetchall()
            total = sum(row['total_cents'] for row in rows)
            items = [{
                'category_id': row['category_id'],
                'category_name': row['category_name'],
                'total_cents': row['total_cents'],
                'percent': round(row['total_cents'] * 100.0 / total, 2)
                if total else 0.0,
            } for row in rows]
            series.append({
                'period': bucket['bucket_key'],
                'bucket_start': bucket['bucket_start'],
                'bucket_end': bucket['bucket_end'],
                'total_cents': total, 'items': items,
            })
        return {'granularity': granularity, 'categories': categories,
                'series': series}

    def expense_by_nature(self, start, end, granularity='month',
                          account_ids=None, category_ids=None,
                          counterparty_ids=None, tag_ids=None,
                          transaction_types=None, transaction_statuses=None):
        """§6.5 — Despesas fixas × variáveis.

        Parâmetro inicial: despesa "fixa" = lançamento gerado por uma
        recorrência cadastrada (`recurring_id`); "variável" = demais. A
        classificação não depende da frequência textual, mas do vínculo
        explícito com a recorrência (§6.5).
        """
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        buckets = self._calendar_buckets(start, end, granularity)
        series = []
        for bucket in buckets:
            row = self._conn.execute(f'''
              SELECT
                COALESCE(SUM(CASE WHEN e.recurring_id IS NOT NULL
                       AND e.recurring_id != 0 THEN e.expense_cents ELSE 0 END), 0)
                       AS fixed_cents,
                COALESCE(SUM(CASE WHEN e.recurring_id IS NULL
                       OR e.recurring_id = 0 THEN e.expense_cents ELSE 0 END), 0)
                       AS variable_cents
              FROM v_economic_events e
              WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
                AND e.expense_cents > 0{clauses}
            ''', (self._user_id, bucket['bucket_start'], bucket['bucket_end'],
                  *fparams)).fetchone()
            series.append({
                'period': bucket['bucket_key'],
                'bucket_start': bucket['bucket_start'],
                'bucket_end': bucket['bucket_end'],
                'fixed_cents': row['fixed_cents'],
                'variable_cents': row['variable_cents'],
            })
        return {'granularity': granularity, 'series': series}

    def expense_by_counterparty(self, start, end, limit=10, account_ids=None,
                                category_ids=None, counterparty_ids=None,
                                tag_ids=None, transaction_types=None,
                                transaction_statuses=None):
        """§7.6 — Ranking de estabelecimentos (total, nº de compras, ticket)."""
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        rows = self._conn.execute(f'''
          SELECT COALESCE(NULLIF(e.counterparty_name, ''),
                          COALESCE(cp.name, 'Sem estabelecimento'))
                   AS counterparty_name,
                 SUM(e.expense_cents) AS total_cents,
                 COUNT(*) AS transaction_count
          FROM v_economic_events e
          LEFT JOIN counterparties cp ON cp.id = e.counterparty_id
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.expense_cents > 0{clauses}
          GROUP BY counterparty_name
          ORDER BY total_cents DESC
          LIMIT ?
        ''', (self._user_id, start, end, *fparams, int(limit))).fetchall()
        return [{
            'counterparty_name': row['counterparty_name'],
            'total_cents': row['total_cents'],
            'transaction_count': row['transaction_count'],
            'avg_ticket_cents': round(row['total_cents'] / row['transaction_count'])
            if row['transaction_count'] else 0,
        } for row in rows]

    def budget_vs_actual(self, start, end):
        """§7.5 — Orçado × realizado por categoria (diferença e execução %)."""
        return _budget_rows(self._conn, self._user_id, start, end)

    def upcoming_due(self, reference_date, days=30):
        """§5.5 — Próximos vencimentos (faturas, parcelas, recorrentes)."""
        end = (date.fromisoformat(reference_date) + timedelta(days=int(days))
               ).isoformat()
        rows = self._conn.execute('''
          SELECT kind, description, amount_cents, due_date, status,
                 entity_type, entity_id
          FROM v_scheduled_obligations
          WHERE user_id = ? AND due_date BETWEEN ? AND ?
            AND status NOT IN ('paid', 'historical_paid')
          ORDER BY due_date, amount_cents DESC
        ''', (self._user_id, reference_date, end)).fetchall()
        return [{
            'type': row['kind'], 'description': row['description'],
            'amount_cents': int(row['amount_cents'] or 0),
            'due_date': row['due_date'], 'status': row['status'],
            'entity_type': row['entity_type'],
            'entity_id': row['entity_id'],
        } for row in rows]

    def cash_flow_forecast(self, reference_date, days=30, scenario=None):
        """§6.6 — Motor completo de projeções (contrato `CashFlowForecast`)."""
        return build_projection(self._conn, self._user_id, reference_date,
                                int(days), scenario or BASE_SCENARIO)

    def backtest_forecast(self, cutoff_date, days=30, scenario=None):
        """§6.6 — Backtesting da projeção em corte passado × realizado."""
        return _backtest_projection(self._conn, self._user_id, cutoff_date,
                                    int(days), scenario or BASE_SCENARIO)

    def alerts(self):
        """§5.6 — Ocorrências de alerta detectadas pelo avaliador central."""
        return [dict(row) for row in self._conn.execute(
            'SELECT * FROM alert_occurrences WHERE user_id = ? '
            'ORDER BY severity DESC, id', (self._user_id,)).fetchall()]

    def alert_rules(self):
        """§5.6 — Regras de alerta (padrão por usuário)."""
        return [dict(row) for row in self._conn.execute(
            'SELECT * FROM alert_rules WHERE user_id = ? ORDER BY id',
            (self._user_id,)).fetchall()]

    def quality_occurrences_detail(self):
        """Central de pendências (§19.1): ocorrências com estado e evidência."""
        return [dict(row) for row in self._conn.execute(
            'SELECT * FROM quality_occurrences WHERE user_id = ? ORDER BY id',
            (self._user_id,)).fetchall()]

    def export_transactions_csv(self, start, end, account_ids=None,
                                category_ids=None, counterparty_ids=None,
                                tag_ids=None, transaction_types=None,
                                transaction_statuses=None):
        """§20 — Exportação CSV de consultas/tabelas estáveis (com `user_id`)."""
        import csv as _csv
        import io as _io

        clauses, fparams = self._event_filters(
            't', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types,
            transaction_statuses if transaction_statuses else ['confirmed'])
        rows = self._conn.execute(f'''
          SELECT t.id, t.date, t.description, t.amount_cents, t.type,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 COALESCE(a.name, '') AS account_name,
                 COALESCE(t.counterparty_name, '') AS counterparty_name,
                 t.invoice_id,
                 COALESCE(NULLIF(t.status, ''), 'confirmed') AS status,
                 COALESCE(t.payment_method, '') AS payment_method,
                 COALESCE(t.source_origin, 'manual') AS source_origin
          FROM transactions t
          LEFT JOIN categories c ON c.id = t.category_id
          LEFT JOIN accounts a ON a.id = t.account_id
          WHERE t.user_id = ? AND t.date BETWEEN ? AND ?
            AND (t.deleted_at IS NULL OR t.deleted_at = ''){clauses}
          ORDER BY t.date, t.id
        ''', (self._user_id, start, end, *fparams)).fetchall()
        buffer = _io.StringIO()
        writer = _csv.writer(buffer)
        writer.writerow(['id', 'date', 'description', 'amount_cents', 'type',
                         'category_name', 'account_name', 'counterparty_name',
                         'invoice_id', 'status', 'payment_method',
                         'source_origin', 'user_id'])
        for row in rows:
            writer.writerow([
                row['id'], row['date'], row['description'], row['amount_cents'],
                row['type'], row['category_name'], row['account_name'],
                row['counterparty_name'], row['invoice_id'] or '',
                row['status'], row['payment_method'], row['source_origin'],
                self._user_id,
            ])
        return buffer.getvalue()

    # ---- Fase 6: patrimônio e reserva de emergência ----

    def _asset_valuations(self):
        """Avaliações datadas do usuário (não soft-deletadas), por data."""
        return [dict(row) for row in self._conn.execute(
            "SELECT * FROM asset_valuation WHERE user_id = ? "
            "AND (deleted_at IS NULL OR deleted_at = '') "
            'ORDER BY reference_date, id', (self._user_id,)).fetchall()]

    def _precompute_positions(self):
        """Pré-computa os insumos de posição para reuso entre buckets (§18.3).

        Evita re-escanejar transações/cronogramas a cada fechamento: as
        consultas acumuladas são executadas uma única vez e as posições de cada
        período são derivadas em memória (§18.3 "consultas acumuladas indexadas").
        """
        accounts, deltas = self._balance_deltas(None)
        return {
            'accounts': accounts,
            'deltas': deltas,
            'valuations': self._asset_valuations(),
            'installments': self._debt_installments(),
            'cards': [r['id'] for r in self._conn.execute(
                "SELECT id FROM accounts WHERE user_id = ? AND type = 'credit_card' "
                "AND (deleted_at IS NULL OR deleted_at = '')",
                (self._user_id,)).fetchall()],
            'invoices': self._invoice_rows(),
            'purchases': self._purchase_rows(),
            'investment_accounts': [dict(r) for r in self._conn.execute(
                "SELECT id, initial_balance_cents FROM accounts WHERE user_id = ? "
                "AND type = 'investment' "
                "AND (deleted_at IS NULL OR deleted_at = '')",
                (self._user_id,)).fetchall()],
        }

    def _purchase_rows(self):
        """Parcelas de compra (reembolso) com flag de pagamento e data."""
        return [dict(r) for r in self._conn.execute('''
          SELECT pi.amount_cents,
                 CASE WHEN COALESCE(NULLIF(pi.status, ''), 'pending')
                            IN ('paid', 'historical_paid')
                        OR (pi.transaction_id IS NOT NULL
                            AND pi.transaction_id != '')
                      THEN 1 ELSE 0 END AS is_paid,
                 CASE WHEN COALESCE(NULLIF(pi.status, ''), 'pending')
                            IN ('paid', 'historical_paid')
                        OR (pi.transaction_id IS NOT NULL
                            AND pi.transaction_id != '')
                      THEN COALESCE(t.date, pi.due_date) ELSE NULL END AS paid_date
          FROM purchase_installments pi
          JOIN installment_purchases p ON p.id = pi.purchase_id
          LEFT JOIN transactions t ON t.id = pi.transaction_id
          WHERE p.user_id = ?
            AND (pi.deleted_at IS NULL OR pi.deleted_at = '')
            AND (p.deleted_at IS NULL OR p.deleted_at = '')
        ''', (self._user_id,)).fetchall()]

    def _latest_valuations_by_asset(self, up_to, valuations=None):
        """Avaliação mais recente (≤ `up_to`) por identidade de ativo.

        A identidade é `(account_id)` para investimentos que são contas e
        `(asset_type, name)` para ativos não monetários (§8, §18.3).
        """
        if valuations is None:
            valuations = self._asset_valuations()
        latest = {}
        for v in valuations:
            ref = v['reference_date']
            if not ref or ref > up_to:
                continue
            if v['account_id'] not in (None, ''):
                key = ('account', int(v['account_id']))
            else:
                key = ('named', v['asset_type'], v['name'])
            if key not in latest or ref > latest[key]['reference_date']:
                latest[key] = v
        return latest

    def _asset_values(self, up_to, pre=None):
        """Posição de ativos na data `up_to` (fotografia, §8.3)."""
        if pre is None:
            pre = self._precompute_positions()
        accounts, deltas = pre['accounts'], pre['deltas']
        cash_accounts = sum(
            self._balance_at(a['id'], a['init'], deltas, up_to)
            for a in accounts)
        latest = self._latest_valuations_by_asset(up_to, pre['valuations'])

        investments = 0
        for row in pre['investment_accounts']:
            key = ('account', row['id'])
            if key in latest:
                investments += int(latest[key]['value_cents'] or 0)
            else:
                investments += int(row['initial_balance_cents'] or 0)
        for key, v in latest.items():
            if key[0] == 'named' and v['asset_type'] == 'investment':
                investments += int(v['value_cents'] or 0)

        def _sum_named(asset_type):
            return sum(int(v['value_cents'] or 0) for key, v in latest.items()
                       if key[0] == 'named' and v['asset_type'] == asset_type)

        return {
            'cash_and_accounts': cash_accounts,
            'investments': investments,
            'vehicles': _sum_named('vehicle'),
            'real_estate': _sum_named('real_estate'),
            'other': _sum_named('other'),
        }

    def _card_outstanding(self, up_to, pre=None):
        """Saldo em aberto de cartões na data `up_to` (posição, §8.4)."""
        if pre is None:
            pre = self._precompute_positions()
        total = 0
        for card_id in pre['cards']:
            invoices = [i for i in pre['invoices']
                        if i['account_id'] == card_id
                        and i['closing_date'] and i['closing_date'] <= up_to]
            carry_balance = 0
            carry_credit = 0
            for inv in invoices:
                effective_due = carry_balance + int(inv['total_cents'] or 0) \
                    - carry_credit
                payment = self._invoice_payment_at(
                    inv['payment_transaction_id'], up_to)
                carry_balance = max(0, effective_due - payment)
                carry_credit = max(0, payment - effective_due)
            total += carry_balance
        return total

    def _invoice_payment_at(self, payment_transaction_id, up_to):
        """Pagamento efetivo da fatura aplicado até a data `up_to`."""
        if not payment_transaction_id:
            return 0
        row = self._conn.execute(
            'SELECT COALESCE(amount_cents, 0) AS amount, date FROM transactions '
            'WHERE id = ? AND user_id = ?',
            (int(payment_transaction_id), self._user_id)).fetchone()
        if not row or not row['date'] or row['date'] > up_to:
            return 0
        return int(row['amount'] or 0)

    def _purchase_outstanding(self, up_to, pre=None):
        """Obrigações de compras parceladas (reembolso) na data `up_to`."""
        if pre is None:
            pre = self._precompute_positions()
        total = 0
        for r in pre['purchases']:
            if not (r['is_paid'] and r['paid_date'] and r['paid_date'] <= up_to):
                total += int(r['amount_cents'] or 0)
        return total

    def _liability_values(self, up_to, pre=None):
        """Posição de passivos na data `up_to` (fotografia, §8.4)."""
        if pre is None:
            pre = self._precompute_positions()
        loans = sum(i['installment_total_cents'] for i in pre['installments']
                    if not (i['is_paid'] and i['paid_date']
                            and i['paid_date'] <= up_to))
        return {
            'loans': loans,
            'cards': self._card_outstanding(up_to, pre),
            'other': self._purchase_outstanding(up_to, pre),
        }

    def _net_worth_at(self, up_to, pre=None):
        if pre is None:
            pre = self._precompute_positions()
        assets = sum(self._asset_values(up_to, pre).values())
        liabilities = sum(self._liability_values(up_to, pre).values())
        return assets, liabilities

    def _net_worth_entities(self):
        """Entidades para classificação de cobertura do patrimônio (§12.7)."""
        entities = []
        for e in self._account_coverage():
            if e['type'] in ('checking', 'cash', 'investment'):
                entities.append({'name': e['name'],
                                 'tracking_start': e['tracking_start'],
                                 'first_tx': e['first_tx']})
        for c in self._debt_contracts():
            entities.append({'name': c['name'],
                             'tracking_start':
                                 c['tracking_start_date'] or c['start_date'],
                             'first_tx': None})
        for v in self._asset_valuations():
            entities.append({'name': v['name'],
                             'tracking_start': v['reference_date'],
                             'first_tx': None})
        return entities

    def net_worth_summary(self, reference_date):
        """§8.1 — Indicadores de patrimônio (ativos, passivos, PL e variação)."""
        pre = self._precompute_positions()
        assets, liabilities = self._net_worth_at(reference_date, pre)
        net = assets - liabilities
        variation = None
        prev_end = self._previous_month_end(reference_date)
        if prev_end:
            prev_assets, prev_liab = self._net_worth_at(prev_end, pre)
            variation = net - (prev_assets - prev_liab)
        ratio = (round(liabilities * 100.0 / assets, 2)
                 if assets > 0 else None)
        return {
            'reference_date': reference_date,
            'total_assets_cents': assets,
            'total_liabilities_cents': liabilities,
            'net_worth_cents': net,
            'net_worth_variation_cents': variation,
            'liabilities_to_assets_percent': ratio,
        }

    @staticmethod
    def _previous_month_end(reference_date):
        d = date.fromisoformat(reference_date)
        return (d.replace(day=1) - timedelta(days=1)).isoformat()

    def net_worth_evolution(self, start, end, granularity='month'):
        """§8.2 — Evolução patrimonial: posição no fechamento de cada período."""
        buckets = self._calendar_buckets(start, end, granularity)
        entities = self._net_worth_entities()
        pre = self._precompute_positions()
        series = []
        for bucket in buckets:
            bucket_end = bucket['bucket_end']
            coverage = self._coverage_state(
                entities, bucket['bucket_start'], bucket_end, has_data=True)
            if coverage['state'] == 'sem_informacao':
                assets = liabilities = net = None
            else:
                assets, liabilities = self._net_worth_at(bucket_end, pre)
                net = assets - liabilities
            series.append({'period': bucket['bucket_key'],
                           'bucket_end': bucket_end,
                           'assets_cents': assets,
                           'liabilities_cents': liabilities,
                           'net_worth_cents': net,
                           'coverage': coverage})
        return {'granularity': granularity, 'series': series}

    def net_worth_variation(self, start, end, granularity='month'):
        """§8.5 — Variação mensal do patrimônio líquido (diferença de fechamentos)."""
        buckets = self._calendar_buckets(start, end, granularity)
        pre = self._precompute_positions()
        series = []
        prev_net = None
        for bucket in buckets:
            assets, liabilities = self._net_worth_at(bucket['bucket_end'], pre)
            net = assets - liabilities
            variation = (net - prev_net) if prev_net is not None else None
            series.append({'period': bucket['bucket_key'],
                           'bucket_end': bucket['bucket_end'],
                           'variation_cents': variation})
            prev_net = net
        return {'granularity': granularity, 'series': series}

    def _present_asset_classes(self):
        present = set()
        uid = self._user_id
        if self._conn.execute(
            "SELECT 1 FROM accounts WHERE user_id = ? AND type IN ('checking','cash') "
            "AND (deleted_at IS NULL OR deleted_at = '') LIMIT 1",
                (uid,)).fetchone():
            present.add('cash_and_accounts')
        has_investment = self._conn.execute(
            "SELECT 1 FROM accounts WHERE user_id = ? AND type = 'investment' "
            "AND (deleted_at IS NULL OR deleted_at = '') LIMIT 1",
            (uid,)).fetchone() is not None
        has_investment = has_investment or self._conn.execute(
            "SELECT 1 FROM asset_valuation WHERE user_id = ? "
            "AND asset_type = 'investment' "
            "AND (deleted_at IS NULL OR deleted_at = '') LIMIT 1",
            (uid,)).fetchone() is not None
        if has_investment:
            present.add('investments')
        for cls, asset_type in (('vehicles', 'vehicle'),
                                ('real_estate', 'real_estate'),
                                ('other', 'other')):
            if self._conn.execute(
                "SELECT 1 FROM asset_valuation WHERE user_id = ? "
                "AND asset_type = ? AND (deleted_at IS NULL OR deleted_at = '') "
                'LIMIT 1', (uid, asset_type)).fetchone():
                present.add(cls)
        return present

    def asset_composition(self, reference_date):
        """§8.3 — Composição dos ativos (posição atual; só classes com dados)."""
        values = self._asset_values(reference_date)
        present = self._present_asset_classes()
        classes = [
            ('cash_and_accounts', 'Dinheiro e contas'),
            ('investments', 'Investimentos'),
            ('vehicles', 'Veículos'),
            ('real_estate', 'Imóveis'),
            ('other', 'Outros ativos'),
        ]
        return [{'class': cls, 'label': label, 'value_cents': values[cls]}
                for cls, label in classes if cls in present]

    def liability_composition(self, reference_date):
        """§8.4 — Composição dos passivos (posição atual; sem dupla contagem)."""
        values = self._liability_values(reference_date)
        result = []
        if self._debt_contracts():
            result.append({'class': 'loans',
                           'label': 'Empréstimos e financiamentos',
                           'value_cents': values['loans']})
        if self._conn.execute(
            "SELECT 1 FROM accounts WHERE user_id = ? AND type = 'credit_card' "
            "AND (deleted_at IS NULL OR deleted_at = '') LIMIT 1",
                (self._user_id,)).fetchone() is not None \
                or self._invoice_rows():
            result.append({'class': 'cards', 'label': 'Cartões de crédito',
                           'value_cents': values['cards']})
        if self._conn.execute(
            'SELECT 1 FROM purchase_installments pi '
            'JOIN installment_purchases p ON p.id = pi.purchase_id '
            'WHERE p.user_id = ? AND (pi.deleted_at IS NULL OR pi.deleted_at = "") '
            'AND (p.deleted_at IS NULL OR p.deleted_at = "") LIMIT 1',
                (self._user_id,)).fetchone() is not None:
            result.append({'class': 'other', 'label': 'Outras obrigações',
                           'value_cents': values['other']})
        return result

    def _liquid_assets_cents(self, up_to):
        """Ativos líquidos elegíveis (§17.4 caso 11a)."""
        accounts, deltas = self._balance_deltas(None)
        total = sum(self._balance_at(a['id'], a['init'], deltas, up_to)
                    for a in accounts)
        latest = self._latest_valuations_by_asset(up_to)
        for row in self._conn.execute(
            "SELECT id, initial_balance_cents FROM accounts WHERE user_id = ? "
            "AND type = 'investment' "
            "AND (deleted_at IS NULL OR deleted_at = '')",
                (self._user_id,)).fetchall():
            key = ('account', row['id'])
            if key in latest:
                total += int(latest[key]['value_cents'] or 0)
            else:
                total += int(row['initial_balance_cents'] or 0)
        for key, v in latest.items():
            if key[0] == 'named' and v['asset_type'] == 'investment':
                total += int(v['value_cents'] or 0)
        return total

    def _designated_reserve_cents(self, up_to):
        """Reserva expressamente designada via flag (§17.4 caso 11b)."""
        flagged = self._conn.execute(
            "SELECT id, type, initial_balance_cents FROM accounts WHERE user_id = ? "
            "AND COALESCE(is_emergency_reserve, 0) = 1 "
            "AND (deleted_at IS NULL OR deleted_at = '')",
            (self._user_id,)).fetchall()
        if not flagged:
            return 0
        accounts, deltas = self._balance_deltas(None)
        by_id = {a['id']: a for a in accounts}
        latest = self._latest_valuations_by_asset(up_to)
        total = 0
        for f in flagged:
            if f['type'] in ('checking', 'cash'):
                a = by_id.get(f['id'])
                if a:
                    total += self._balance_at(a['id'], a['init'], deltas, up_to)
            elif f['type'] == 'investment':
                key = ('account', f['id'])
                if key in latest:
                    total += int(latest[key]['value_cents'] or 0)
                else:
                    total += int(f['initial_balance_cents'] or 0)
        return total

    def _essential_category_ids(self):
        cats = self._conn.execute(
            'SELECT id, parent_id, name FROM categories WHERE user_id = ?',
            (self._user_id,)).fetchall()
        by_id = {int(c['id']): c for c in cats}

        def root(cid):
            seen = set()
            cur = cid
            while cur in by_id and cur not in seen:
                seen.add(cur)
                parent = by_id[cur]['parent_id']
                if parent in (None, ''):
                    return by_id[cur]['name']
                try:
                    cur = int(parent)
                except (TypeError, ValueError):
                    return by_id[cur]['name']
            return by_id[cid]['name'] if cid in by_id else None

        return [int(c['id']) for c in cats
                if root(int(c['id'])) in ESSENTIAL_TOP_LEVEL_CATEGORIES]

    @staticmethod
    def _month_start_back(end, back):
        year, month = end.year, end.month - back
        while month <= 0:
            month += 12
            year -= 1
        return date(year, month, 1).isoformat()

    @staticmethod
    def _month_end_back(end, back):
        year, month = end.year, end.month - back
        while month <= 0:
            month += 12
            year -= 1
        nxt = date(year + 1, 1, 1) if month == 12 else date(year, month + 1, 1)
        return (nxt - timedelta(days=1)).isoformat()

    def _monthly_expense_average(self, end_date, essential_only=False):
        """Média mensal de despesa econômica nos últimos `RESERVE_REFERENCE_MONTHS`."""
        end = date.fromisoformat(end_date)
        window_start = self._month_start_back(end, RESERVE_REFERENCE_MONTHS - 1)
        window_end = self._month_end_back(end, 0)
        has_data = self._conn.execute(
            'SELECT 1 FROM v_economic_events WHERE user_id = ? '
            'AND date BETWEEN ? AND ? AND expense_cents != 0 LIMIT 1',
            (self._user_id, window_start, window_end)).fetchone() is not None
        if not has_data:
            return None
        essential_ids = self._essential_category_ids() if essential_only else None
        total = 0
        for back in range(RESERVE_REFERENCE_MONTHS):
            month_start = self._month_start_back(end, back)
            month_end = self._month_end_back(end, back)
            if essential_only and not essential_ids:
                continue
            sql = ('SELECT COALESCE(SUM(expense_cents), 0) AS total '
                   'FROM v_economic_events WHERE user_id = ? '
                   'AND date BETWEEN ? AND ?')
            params = [self._user_id, month_start, month_end]
            if essential_ids:
                sql += ' AND category_id IN (%s)' % ','.join('?' * len(essential_ids))
                params.extend(essential_ids)
            total += int(self._conn.execute(sql, params).fetchone()['total'] or 0)
        return int(round(total / RESERVE_REFERENCE_MONTHS))

    def emergency_reserve(self, reference_date, horizon_months=6):
        """§5.2 — Cobertura da reserva de emergência (multidimensional)."""
        liquid = self._liquid_assets_cents(reference_date)
        designated = self._designated_reserve_cents(reference_date)
        reserve_source = 'designada' if designated > 0 else 'liquida'
        reserve = designated if designated > 0 else liquid
        references = []
        for base, label, monthly in (
            ('essential', 'Gastos essenciais',
             self._monthly_expense_average(reference_date, essential_only=True)),
            ('consumption', 'Padrão de consumo',
             self._monthly_expense_average(reference_date, essential_only=False)),
        ):
            coverage_months = (round(reserve / monthly, 2)
                               if monthly is not None and monthly > 0 else None)
            target = (monthly * int(horizon_months)
                      if monthly is not None and monthly > 0 else None)
            coverage_percent = (round(reserve * 100.0 / target, 2)
                                if target else None)
            references.append({'base': base, 'label': label,
                               'monthly_cents': monthly,
                               'coverage_months': coverage_months,
                               'target_cents': target,
                               'coverage_percent': coverage_percent})
        return {
            'reference_date': reference_date,
            'horizon_months': int(horizon_months),
            'liquid_assets_cents': liquid,
            'designated_reserve_cents': designated,
            'reserve_cents': reserve,
            'reserve_source': reserve_source,
            'references': references,
        }

    # ---- Fase 7: outliers estatísticos (§19.1) e exportações (§20) ----

    def _realized_expense_events(self, start, end, account_ids=None,
                                 category_ids=None, counterparty_ids=None,
                                 tag_ids=None, transaction_types=None):
        """Despesas realizadas (competência) em `[start, end]`, com origem.

        Usa a view canônica `v_economic_events` (`classification = 'despesa'`,
        `expense_cents > 0`) e junta `transactions` para descrição, override de
        atipicidade e frequência da recorrência. Retorna `sqlite3.Row`s.
        """
        clauses, fparams = self._event_filters(
            'e', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, None)
        return self._conn.execute(f'''
          SELECT e.id, e.date, e.expense_cents AS amount_cents,
                 e.category_id, e.account_id,
                 t.description, t.is_atypical_override,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 COALESCE(a.name, '') AS account_name,
                 (SELECT r.frequency FROM recurring_transactions r
                   WHERE r.id = t.recurring_id
                     AND (r.deleted_at IS NULL OR r.deleted_at = ''))
                   AS recurring_frequency
          FROM v_economic_events e
          JOIN transactions t ON t.id = e.id
          LEFT JOIN categories c ON c.id = e.category_id
          LEFT JOIN accounts a ON a.id = e.account_id
          WHERE e.user_id = ? AND e.date BETWEEN ? AND ?
            AND e.classification = 'despesa'
            AND e.expense_cents > 0{clauses}
          ORDER BY e.date, e.id
        ''', (self._user_id, start, end, *fparams)).fetchall()

    @staticmethod
    def _override_to_bool(value) -> bool | None:
        """Converte o `is_atypical_override` materializado (0/1/NULL) para bool."""
        if value is None:
            return None
        return bool(value)

    def outliers(self, start, end, account_ids=None, category_ids=None,
                 counterparty_ids=None, tag_ids=None,
                 transaction_types=None):
        """§19.1 — Detecção estatística de despesas atípicas, com override.

        Método: z-score modificado (mediana + MAD) por categoria, cauda alta,
        com amostra mínima por categoria (`OUTLIER_MIN_SAMPLE_SIZE`). Quando o
        MAD é zero (série constante), qualquer valor acima da mediana é tratado
        como pico. Despesas de recorrência anual conhecida (IPVA/IPTU/seguro)
        não são marcadas quando há ocorrência equivalente no ano anterior. O
        override manual prevalece e não altera os totais canônicos (§19.1).
        """
        rows = self._realized_expense_events(
            start, end, account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types)

        # Estatística robusta por categoria (amostra >= mínimo).
        by_category: dict[object, list[dict]] = {}
        for row in rows:
            key = row['category_id'] if row['category_id'] not in (None, '') \
                else None
            by_category.setdefault(key, []).append(dict(row))

        def _median_mad(values):
            values = sorted(values)
            n = len(values)
            mid = n // 2
            if n % 2 == 0:
                median = (values[mid - 1] + values[mid]) / 2.0
            else:
                median = float(values[mid])
            dev = sorted(abs(v - median) for v in values)
            mid = n // 2
            if n % 2 == 0:
                mad = (dev[mid - 1] + dev[mid]) / 2.0
            else:
                mad = float(dev[mid])
            return median, mad

        stats: dict[object, tuple[float, float]] = {}
        for key, events in by_category.items():
            if len(events) >= OUTLIER_MIN_SAMPLE_SIZE:
                stats[key] = _median_mad([e['amount_cents'] for e in events])

        # Eventos do ano anterior (janela ampla) para a checagem de
        # equivalência de despesas de recorrência anual (§19.1).
        start_d = date.fromisoformat(start)
        end_d = date.fromisoformat(end)
        prev_start = (AnalyticsRepository._shift_year(start_d, -1)
                      - timedelta(days=ANNUAL_PREVIOUS_YEAR_TOLERANCE_DAYS))
        prev_end = (AnalyticsRepository._shift_year(end_d, -1)
                    + timedelta(days=ANNUAL_PREVIOUS_YEAR_TOLERANCE_DAYS))
        prev_by_category: dict[object, list[dict]] = {}
        for row in self._realized_expense_events(
                prev_start.isoformat(), prev_end.isoformat(), account_ids,
                category_ids, counterparty_ids, tag_ids, transaction_types):
            key = row['category_id'] if row['category_id'] not in (None, '') \
                else None
            prev_by_category.setdefault(key, []).append(dict(row))

        def _annual_recurrence(event) -> bool:
            freq = (event['recurring_frequency'] or '').lower()
            if freq == 'yearly':
                return True
            haystack = (
                (event['category_name'] or '') + ' ' +
                (event['description'] or '')
            ).lower()
            return any(kw in haystack for kw in ANNUAL_EXPENSE_KEYWORDS)

        def _previous_year_equivalent(event) -> bool:
            key = event['category_id'] if event['category_id'] not in (None, '') \
                else None
            date_value = date.fromisoformat(event['date'])
            prev_center = AnalyticsRepository._shift_year(date_value, -1)
            lo = (prev_center - timedelta(
                days=ANNUAL_PREVIOUS_YEAR_TOLERANCE_DAYS)).isoformat()
            hi = (prev_center + timedelta(
                days=ANNUAL_PREVIOUS_YEAR_TOLERANCE_DAYS)).isoformat()
            amount = int(event['amount_cents'])
            tol = ANNUAL_PREVIOUS_YEAR_AMOUNT_TOLERANCE
            for other in prev_by_category.get(key, ()):
                if not (lo <= other['date'] <= hi):
                    continue
                other_amount = int(other['amount_cents'])
                if other_amount == 0:
                    continue
                if abs(other_amount - amount) <= tol * amount:
                    return True
            return False

        items = []
        for row in rows:
            key = row['category_id'] if row['category_id'] not in (None, '') \
                else None
            amount = int(row['amount_cents'])
            automatic = False
            zscore = None
            median_cents = None
            mad_cents = None
            if key in stats:
                median, mad = stats[key]
                median_cents = median
                mad_cents = mad
                if mad > 0:
                    zscore = OUTLIER_MAD_SCALE * (amount - median) / mad
                    automatic = zscore > OUTLIER_MODIFIED_Z_THRESHOLD
                else:
                    # Série constante: qualquer valor acima da mediana é pico.
                    automatic = amount > median
            annual_recurrence = _annual_recurrence(row)
            previous_year_equivalent = False
            if automatic and annual_recurrence:
                previous_year_equivalent = _previous_year_equivalent(row)
                if previous_year_equivalent:
                    automatic = False
            override = self._override_to_bool(row['is_atypical_override'])
            is_atypical = override if override is not None else automatic
            if is_atypical:
                if override is True and not automatic:
                    source = 'override'
                elif override is True and automatic:
                    source = 'ambos'
                else:
                    source = 'automatico'
                items.append({
                    'id': int(row['id']),
                    'date': row['date'],
                    'description': row['description'] or '',
                    'amount_cents': amount,
                    'category_id': row['category_id'],
                    'category_name': row['category_name'],
                    'account_name': row['account_name'],
                    'is_atypical_automatic': automatic,
                    'is_atypical_override': override,
                    'is_atypical': is_atypical,
                    'source': source,
                    'median_cents': median_cents,
                    'mad_cents': mad_cents,
                    'modified_z_score': (round(zscore, 4)
                                         if zscore is not None else None),
                    'annual_recurrence': annual_recurrence,
                    'previous_year_equivalent': previous_year_equivalent,
                })

        items.sort(key=lambda item: (item['date'], item['id']))
        return {
            'start': start,
            'end': end,
            'method': 'modified_zscore_mad',
            'min_sample_size': OUTLIER_MIN_SAMPLE_SIZE,
            'threshold': OUTLIER_MODIFIED_Z_THRESHOLD,
            'items': items,
        }

    def _export_rows(self, start, end, account_ids=None, category_ids=None,
                     counterparty_ids=None, tag_ids=None,
                     transaction_types=None, transaction_statuses=None):
        """Linhas da tabela de lançamentos para exportação (headers + rows)."""
        clauses, fparams = self._event_filters(
            't', account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types,
            transaction_statuses if transaction_statuses else ['confirmed'])
        rows = self._conn.execute(f'''
          SELECT t.id, t.date, t.description, t.amount_cents, t.type,
                 COALESCE(c.name, 'Sem categoria') AS category_name,
                 COALESCE(a.name, '') AS account_name,
                 COALESCE(t.counterparty_name, '') AS counterparty_name,
                 t.invoice_id,
                 COALESCE(NULLIF(t.status, ''), 'confirmed') AS status,
                 COALESCE(t.payment_method, '') AS payment_method,
                 COALESCE(t.source_origin, 'manual') AS source_origin
          FROM transactions t
          LEFT JOIN categories c ON c.id = t.category_id
          LEFT JOIN accounts a ON a.id = t.account_id
          WHERE t.user_id = ? AND t.date BETWEEN ? AND ?
            AND (t.deleted_at IS NULL OR t.deleted_at = ''){clauses}
          ORDER BY t.date, t.id
        ''', (self._user_id, start, end, *fparams)).fetchall()
        headers = ['id', 'date', 'description', 'amount_cents', 'type',
                   'category_name', 'account_name', 'counterparty_name',
                   'invoice_id', 'status', 'payment_method', 'source_origin',
                   'user_id']
        data = [[str(row['id']), row['date'], row['description'],
                 str(row['amount_cents']), row['type'], row['category_name'],
                 row['account_name'], row['counterparty_name'],
                 str(row['invoice_id'] or ''), row['status'],
                 row['payment_method'], row['source_origin'],
                 str(self._user_id)] for row in rows]
        return headers, data

    def export_transactions_xlsx(self, start, end, account_ids=None,
                                 category_ids=None, counterparty_ids=None,
                                 tag_ids=None, transaction_types=None,
                                 transaction_statuses=None):
        """§20 — Exportação XLSX da tabela estável de lançamentos."""
        headers, rows = self._export_rows(
            start, end, account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        return _table_to_xlsx(headers, rows)

    def export_transactions_pdf(self, start, end, account_ids=None,
                                category_ids=None, counterparty_ids=None,
                                tag_ids=None, transaction_types=None,
                                transaction_statuses=None):
        """§20 — Exportação PDF da tabela estável de lançamentos."""
        headers, rows = self._export_rows(
            start, end, account_ids, category_ids, counterparty_ids, tag_ids,
            transaction_types, transaction_statuses)
        title = f'Fin Control — Lançamentos ({start} a {end})'
        return _table_to_pdf(title, headers, rows)
