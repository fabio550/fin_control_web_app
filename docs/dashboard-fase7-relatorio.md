# Dashboard — Fase 7: Relatório de conclusão (Outliers e exportações)

**Data:** 2026-11-18 · **Escopo:** §15 Fase 7 · **Resultado:** aceite (ver pendências).

## 1. Escopo aplicado (decisão do autor)

O prompt trazia o marcador `<FASE7_A_ou_B>` sem valor. Consultado o autor, foram
registradas duas decisões (vinculantes, §0.1):

1. **Escopo B** — **não implementar** o heatmap (§7.7) nem a aba Consumo e
   Preços (§10.2–§10.6). Conforme §20 (aba adiada integralmente até a
   normalização de produtos) e §7.7 (heatmap fora do MVP).
2. **Não incluir** cenários personalizados persistidos (§20). §20 aponta
   “Fase posterior”; não foi necessária proposta de estrutura (§0.3).

Assim, a Fase 7 entregou: **outliers estatísticos (§19.1)** e **exportações
PDF/XLSX/imagem (§20)** das consultas/tabelas estáveis.

## 2. Migration autorizada e aplicada (registrada antes de aplicar, §0.3)

Conforme a autorização explícita §0.3 (“override de atipicidade por transação”)
e §19.1 (V3-7):

1. **`transactions.is_atypical_override`** `boolean` (sem default) — override
   manual de atipicidade, tri-state: `NULL` = automático; `true` = forçar
   atípica; `false` = forçar não atípica. `database/financas_schema_v2.dbml`
   atualizado, `lib/domain/schema.g.dart` regenerado
   (`tool/generate_schema.dart`) e overlay de UI em
   `lib/domain/finance_module.dart` adicionado (`is_atypical_override`,
   `managed: true` — o campo não entra no formulário genérico; é editado pelo
   painel de outliers).

Nenhuma outra estrutura foi criada. Nenhum registro existente foi reescrito; a
camada analítica é derivada/reconstruível (o `.data/analytics.sqlite3` foi
apagado para materializar a coluna — ver desvio 3).

## 3. Critérios de aceite × testes nomeados

### Backend — detecção de outliers (§19.1)

| Critério | Teste nomeado | Status |
|---|---|---|
| Amostra mínima de 6 observações por categoria | `OutliersMinSampleTest::test_no_detection_below_min_sample` / `test_detects_spike_at_min_sample` | ✅ |
| Detecção estatística (z-score modificado por MAD, cauda alta) | `OutliersDetectionTest::test_detects_high_outlier_with_nonzero_mad` | ✅ |
| Não marcar gastos regulares | `OutliersDetectionTest::test_non_outliers_not_flagged` | ✅ |
| Recorrência anual conhecida (IPVA/IPTU/seguro) com equivalente no ano anterior NÃO marcada | `OutliersAnnualRecurrenceTest::test_annual_recurrence_with_previous_year_not_flagged` | ✅ |
| Recorrência anual conhecida SEM equivalente no ano anterior é marcada | `OutliersAnnualRecurrenceTest::test_annual_recurrence_without_previous_year_is_flagged` | ✅ |
| Override força atípica (prevalece sobre automático) | `OutliersOverrideTest::test_override_force_atypical` | ✅ |
| Override força não atípica (suprime automático) | `OutliersOverrideTest::test_override_force_not_atypical_suppresses_automatic` | ✅ |
| Override NÃO altera totais canônicos | `OutliersOverrideTest::test_override_does_not_change_totals` | ✅ |
| Isolamento estrutural com dois usuários (§18.6) | `TwoUserContractPhase7Test::test_no_cross_user_leak_in_outliers` | ✅ |

### Backend — exportações (§20) e contrato HTTP

| Critério | Teste nomeado | Status |
|---|---|---|
| Endpoint `/analytics/outliers` | `AnalyticsPhase7EndpointTest::test_outliers_endpoint` | ✅ |
| Validação de intervalo inválido (422) | `AnalyticsPhase7EndpointTest::test_outliers_rejects_invalid_range` | ✅ |
| XLSX válido (OOXML, sheet com dados) | `AnalyticsPhase7EndpointTest::test_xlsx_export` | ✅ |
| PDF válido (mágica `%PDF-`, `application/pdf`) | `AnalyticsPhase7EndpointTest::test_pdf_export` | ✅ |
| Exportações sem vazamento entre dois usuários | `ExportTwoUserContractTest::test_no_cross_user_leak_in_exports` | ✅ |

### Flutter

| Critério | Teste nomeado | Status |
|---|---|---|
| Parsing do contrato JSON do outlier | `outliers_dashboard_test.dart::modelo de outlier faz o parsing…` | ✅ |
| Painel de outliers renderiza (§19.1) | `outliers_dashboard_test.dart::painel de outliers renderiza…` | ✅ |
| Estado vazio sem dados | `outliers_dashboard_test.dart::painel de outliers mostra estado vazio…` | ✅ |

**Backend:** 213 testes OK (198 anteriores + 15 novos em `test_analytics_phase7.py`
e `test_analytics_api_phase7.py`).
**Flutter:** 105 testes OK (+3 novos em `outliers_dashboard_test.dart`);
2 falhas **pré-existentes** não relacionadas (`transaction_recurrence_test.dart`,
`web/json_export_test.dart` — as mesmas das Fases 2 a 6).

## 4. Detecção de outliers — método e parâmetros

- **Método:** z-score modificado com **mediana + MAD**, cauda alta (somente
  despesa acima do padrão da categoria). `modified_z = 0.6745·(x − mediana)/MAD`;
  marcada quando `modified_z > limiar`. Quando `MAD = 0` (série constante),
  fallback determinístico: `amount > mediana` (pico).
- **Amostra:** por categoria, sobre as despesas realizadas do **período
  consultado** (`v_economic_events`, `classification='despesa'`,
  `expense_cents > 0`), exigindo ≥ `OUTLIER_MIN_SAMPLE_SIZE`.
- **Recorrência anual conhecida:** frequência `yearly` da recorrência vinculada
  OU presença de palavra-chave (case-insensitive) no nome da categoria/descrição
  (`ipva`, `iptu`, `seguro`, `licenciamento`, `dpvat`). A marcação é suprimida
  **somente se** houver ocorrência equivalente no ano anterior (mesma categoria,
  data em “um ano antes ± janela”, valor dentro de ±25%).
- **Override:** lido de `transactions.is_atypical_override`; `NULL` → automático,
  `true`/`false` prevalecem. **Não altera totais** (o total econômico usa a view
  canônica, independente da marcação).

### Parâmetros iniciais adotados (ajustáveis)

| Parâmetro | Valor |
|---|---|
| Amostra mínima por categoria | 6 |
| Limiar do z-score modificado | 3.5 |
| Escala do MAD (consistência com desvio-padrão) | 0.6745 |
| Palavras-chave de recorrência anual | ipva, iptu, seguro, licenciamento, dpvat |
| Janela “um ano antes” | ± 90 dias |
| Tolerância de valor equivalente | ± 25% |

## 5. Exportações (§20) — sem novas dependências (§0.4)

Sem pacotes novos (conforme §0.4 “novas dependências de pacote sem proposta
aprovada”):

- **XLSX** — backend gera OOXML mínimo via `zipfile`/`xml` stdlib, células
  `inlineStr` (valores como texto, à semelhança do CSV). Compatível com
  Excel/LibreOffice/Sheets.
- **PDF** — backend gera PDF mínimo (A4 paisagem, Helvetica/WinAnsi, Latin-1)
  sem biblioteca; células truncadas à largura da coluna.
- **Imagem (PNG)** — cliente Flutter rasteriza um `RepaintBoundary`
  (`captureWidgetPng`) e baixa via Blob (`downloadBytes`).
- Todos os formatos aplicam os **mesmos filtros** e o **`user_id` isolado**
  (§18.6), com coluna `user_id` no XLSX/CSV. A UI de exportação (PDF/XLSX/PNG)
  está no drill-down de lançamentos (`transactions_drilldown.dart`).

## 6. Smoke test com dados reais (2026-11-18, backend na porta 8001)

- `/analytics/outliers` (12 meses): detectou despesas atípicas reais — ex.
  “STELLANTIS FINANCIAMENTOS” R$ 1.705,47 (z≈61,6), “HINOVA PAY” R$ 371,23
  (z≈12,7) e “Cp :31872495” R$ 150,00 (z≈4,6), todas “Sem categoria”.
- `/analytics/export/transactions.xlsx`: 200 OK, `Microsoft Excel 2007+`, 76 KB.
- `/analytics/export/transactions.pdf`: 200 OK, `PDF document, version 1.4`.

## 7. Desvios / decisões (registradas)

1. **Escopo B** e **sem cenários persistidos** — decisões do autor (§1).
2. **Tri-state do override** — modelado como `boolean` sem default; valor vazio
   na escrita limpa o override (materializa como `NULL`), pois o contrato
   incremental trata vazio como ausência de campo.
3. **Reconstrução manual da camada analítica** — a mudança de schema no DBML não
   altera a revisão do estado (`current_revision()`); `.data/analytics.sqlite3`
   foi apagado para materializar `is_atypical_override` (idempotente; nota
   operacional já registrada nas Fases 5/6).
4. **Método estatístico** — adotado z-score modificado (MAD) com fallback
   `amount > mediana` para MAD=0, cauda alta; documentado em §4. A especificação
   define “detecção estatística automática” sem fixar o estimador.
5. **Janela de referência** — a estatística usa o período consultado (não o
   histórico completo); a equivalência anual usa a janela do ano anterior.
   Documentado em §4.
6. **Sem pacotes novos** nas exportações (§0.4) — XLSX/PDF gerados em stdlib e
   PNG rasterizado no cliente.

## 8. Pendências

1. **Backend na porta 8000 precisa ser reiniciado** para servir os endpoints da
   Fase 7 (o processo persistente roda código da Fase 5/6). O sandbox desta
   sessão isola o processo em outro namespace de PID; smoke test dos novos
   endpoints passou na porta 8001 (comando:
   `backend/.venv/bin/python -m uvicorn app.main:app --host 127.0.0.1 --port 8000`).
2. Hook de invalidação no `FinanceStore` → `analyticsDataRevisionProvider`
   (herdado da Fase 2). O painel de outliers contorna isso fazendo
   `bump()` explícito após `flush()` do override.
3. Falhas pré-existentes em `transaction_recurrence_test.dart` e
   `web/json_export_test.dart` (não relacionadas à Fase 7).
4. Detecção de recorrência anual é heurística (palavras-chave + frequência
   `yearly`); um campo/flag dedicado refinaria o detector (sem campo autorizado).

## 9. Próximo passo

Roadmap concluído (§15 fases 0–7). Ficam como evolução futura, conforme §20:
normalização de produtos para habilitar a aba Consumo e Preços, o heatmap
(§7.7), cenários personalizados persistidos e derivação estatística de renda
variável.
