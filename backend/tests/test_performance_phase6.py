"""Medição de desempenho das consultas de posição (§18.3).

Critério (parâmetros iniciais, ajustáveis): em volume de referência de 50.000
transações por usuário, a consulta da série mensal de posição dos últimos 24
meses excede 500 ms no percentil 95 → implementar snapshots; caso contrário,
apenas relatar a medição.

Este módulo mede `AnalyticsRepository.net_worth_evolution` (série mensal de
posição patrimonial) sobre um usuário sintético com 50.000 transações e imprime
o p95. O número é registrado no relatório da Fase 6.
"""
import random
import sqlite3
import time
import unittest
from datetime import date, timedelta

from app.analytics import (
    AnalyticsRepository,
    _ensure_infra,
    rebuild_analytics,
)

TODAY = date(2026, 11, 18)
N_TRANSACTIONS = 50_000
N_MONTHS = 24
N_RUNS = 31


def _synthetic_tables():
    random.seed(42)
    rows = []
    start = date(2024, 1, 1)
    span_days = (date(2026, 11, 30) - start).days
    for i in range(N_TRANSACTIONS):
        d = start + timedelta(days=(i * 7) % (span_days + 1))
        rows.append({
            'id': str(i + 1), 'user_id': '1', 'date': d.isoformat(),
            'description': f'transação {i + 1}',
            'amount_cents': str(1000 + (i % 100)),
            'type': 'income' if i % 2 == 0 else 'expense',
            'account_id': '1', 'status': 'confirmed',
        })
    return {
        'accounts': [
            {'id': '1', 'user_id': '1', 'name': 'Conta Corrente',
             'type': 'checking', 'initial_balance_cents': '0',
             'currency': 'BRL'},
        ],
        'transactions': rows,
    }


def measure_position_query_p95():
    conn = sqlite3.connect(':memory:')
    conn.row_factory = sqlite3.Row
    _ensure_infra(conn)
    rebuild_analytics(conn, _synthetic_tables(), today=TODAY)
    repo = AnalyticsRepository(1, conn)
    start = '2024-01-01'
    end = '2026-11-30'
    timings_ms = []
    for _ in range(N_RUNS):
        t0 = time.perf_counter()
        repo.net_worth_evolution(start, end)
        timings_ms.append((time.perf_counter() - t0) * 1000.0)
    conn.close()
    ordered = sorted(timings_ms)
    p95 = ordered[int(0.95 * (len(ordered) - 1))]
    return p95, ordered


class PositionPerformanceTest(unittest.TestCase):
    def test_position_query_p95_recorded(self):
        p95, timings = measure_position_query_p95()
        mean = sum(timings) / len(timings)
        print(f'\n[posição/24 meses] p95={p95:.2f} ms '
              f'p50={sorted(timings)[len(timings) // 2]:.2f} ms '
              f'média={mean:.2f} ms '
              f'(n={N_TRANSACTIONS} transações, {N_RUNS} execuções)')
        # A medição deve ser finita e positiva; o critério de snapshot (§18.3)
        # é registrado no relatório (não é um limiar de CI).
        self.assertGreater(p95, 0)
        self.assertLess(p95, 60_000)  # guarda contra travamento patológico


if __name__ == '__main__':
    p95, _ = measure_position_query_p95()
    print(f'p95 = {p95:.2f} ms')
    unittest.main()
