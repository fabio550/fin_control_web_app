# Dashboard — Fase 0: Relatório de conclusão

**Data:** 2026-11-17 · **Revisão do estado:** 103 · **Resultado:** aceite parcial (ver pendências).

## 1. Critérios de aceite × testes

| Aceite (§15) | Teste | Status |
|---|---|---|
| `calendar_dim` (semana na virada do ano, fim de trimestre, bissexto) | `test_analytics.py::CalendarDimTest` | ✅ |
| Cartão básico: compra após fechamento + pagamento total (regimes reconciliados em centavos) | `CanonicalClassificationTest::test_card_purchase_and_full_payment` | ✅ |
| Transferências (mesma data e datas distintas) com efeito líquido zero | `test_transfer_paired_net_zero` | ✅ |
| Motor de qualidade mínimo (sem categoria, fatura sem vínculo, transferência incompleta, tipo não suportado, data de início inferida) | `QualityTest::test_minimum_rules` | ✅ |
| Contrato de isolamento com dois usuários | `TwoUserContractTest::test_no_cross_user_leak` | ✅ |

Suíte backend: **44 testes OK** (37 existentes + 7 novos). `dart analyze` dos arquivos alterados: sem problemas.

## 2. Entregues

- `backend/app/analytics.py` — camada analítica SQL (SQLite de leitura `.data/analytics.sqlite3`):
  - materialização relacional das tabelas do DBML a partir do *document store*;
  - `calendar_dim` (ISO-8601, 2000–2100);
  - views canônicas `v_economic_events`, `v_cash_events`, `v_account_balance`;
  - `quality_occurrences` (5 regras mínimas);
  - `AnalyticsRepository(user_id)` com isolamento estrutural (§18.6).
- `backend/app/database.py` — `current_revision()` (leitura barata da revisão).
- `tracking_start_date` adicionado ao DBML (accounts, credit_card_details, loan_contracts) + `schema.g.dart` regenerado + `finance_module.dart` atualizado.
- Reconstrução automática por revisão (`ensure_analytics()`).

**Smoke test com dados reais:** saldo disponível 150.426 ¢; receitas 8.497.882 ¢ / despesas 8.347.456 ¢ (resultado = saldo, reconciliado); 1.063 ocorrências (1.054 sem categoria + 9 data de início inferida).

## 3. Decisões tomadas (pelo autor)

1. Camada analítica = **backend SQL materializado** (views + `calendar_dim` + `AnalyticsRepository`), mantendo `/finance/state` como escrita.
2. **`user_id` estrutural fixo** (padrão 1, sem login por ora).

## 4. Parâmetros iniciais adotados

- Faixa de `calendar_dim`: 2000-01-01 a 2100-12-31 (extensível).
- Contas "monetárias" p/ saldo disponível: `checking`, `cash`.

## 5. Desvios / pendências

1. **Rateio determinístico (§17.2)** adiado para a Fase 3 (aplica-se a empréstimos, "fora da Fase 0").
2. **`user_id` no caminho de escrita** (registros JSON) ainda vazio; a camada analítica materializa com `user_id=1`. Recomenda-se popular `user_id=1` na criação de registros no Flutter (pequeno follow-up, Fase 1).
3. **Endpoints `/analytics/*`** não criados (a Fase 1 os define conforme consumir o repositório).
4. **`tracking_start_date`** é inferido quando vazio e marcado como "data de início inferida" no motor de qualidade; a UI de edição do campo está pronta (campo editável), mas a inferência/backfill de valor ainda não escreve de volta no registro.
5. **Decisões pendentes da §17.4** seguem bloqueando as fases 3 (casos 3 e 7a), 4 (caso 9) e 6 (caso 11) — não afetam a Fase 1.

## 6. Próximo passo

Fase 1 — Dashboard essencial (4 KPIs, Design System, `AnalyticsRepository` Flutter, endpoints de analytics e estados de cobertura), consumindo a camada analítica da Fase 0.
