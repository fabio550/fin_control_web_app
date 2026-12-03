# Auditoria de UX/UI — Dashboard Financeiro (Fin Control)

**Data:** 2026-11-18 · **Escopo:** camada de apresentação do dashboard (Flutter Web).
Não foram avaliadas lógica financeira, contratos de dados nem endpoints.

**Base:** `lib/presentation/pages/dashboard_page.dart`, os 17 arquivos de
`lib/presentation/widgets/dashboard/`, `lib/presentation/theme/` e os formulários
genéricos de conta (`finance_entry_dialog.dart`, `record_editor.dart`).

Cada item traz **prioridade** (alta/média/baixa), **localização** (arquivo:linha)
e a justificativa. O protocolo de correção segue esta ordem: alta → média → baixa.

---

## Resumo executivo

| # | Problema | Prioridade |
|---|---|---|
| A1 | Sem tokens centralizados de cor/tipografia semântica (§3.2); cores hardcoded e duplicadas | **Alta** |
| A2 | Legendas de gráfico não interativas — `onToggle` é no-op (§11.3) | **Alta** |
| A3 | §9.3 Composição das prestações com colunas agrupadas + linha, não empilhadas | **Alta** |
| A4 | Valores monetários sem alinhamento tabular consistente | **Média** |
| A5 | `is_emergency_reserve` como campo cru (texto `true/false`) no formulário de conta | **Média** |
| A6 | DashboardTabBar rola horizontalmente no mobile (3+ abas) | **Média** |
| A7 | Estados vazios/erro não distinguem todas as 8 situações (§11.4) | **Média** |
| A8 | Responsividade: KPIs com largura fixa 260px, sem grid de 12 colunas | **Média** |
| A9 | Acessibilidade por teclado nas abas e legendas (§14.11) | **Média** |
| A10 | Componentes §3.3 ausentes (PeriodComparisonIndicator, FinancialAlertCard, FinancialDataTable, ChartTooltip) | **Baixa** |
| A11 | Painel de outliers sem feedback de salvamento/erro (Fase 7) | **Baixa** |
| A12 | Identidade de série só por cor; legenda não distingue sólido × tracejado | **Média** |

---

## A1 — Sem tokens centralizados de cor/tipografia (§3.2) · **Alta**

**Localização:** `lib/presentation/theme/` (só `app_icons.dart` e `app_shapes.dart`),
`lib/presentation/widgets/dashboard/dashboard_shared.dart:6-10`,
`lib/presentation/widgets/dashboard/financial_kpi_card.dart:102-103`,
`lib/main.dart:21`.

**Problema:**
- Não existe arquivo de tokens de cor/tipografia semântica. As cores semânticas
  (`incomeColor`, `expenseColor`, `positiveColor`, `negativeColor`, `neutralColor`)
  vivem em `dashboard_shared.dart`, misturadas a funções utilitárias de formatação.
- Cores hardcoded espalhadas e inconsistentes:
  - `Color(0xFF0EA5E9)` (projeção/azul) em `dashboard_page.dart:610,629`,
    `debt_cards_section.dart:201,221,312,364,400,414`,
    `expenses_section.dart:21,355,376,485`, `net_worth_section.dart:119,151`.
  - `Color(0xFFF59E0B)` (juros/âmbar) em `debt_cards_section.dart:202,228`,
    `expenses_section.dart:24`.
  - Paleta de categorias **duplicada e divergente**: `_categoryPalette` (6 cores)
    em `dashboard_page.dart:837-847` e `_categoryColors` (10 cores) em
    `expenses_section.dart:20-34`.
  - Cor de grade `Color(0xFFE2E8F0)` em `financial_line_chart.dart:94`,
    `financial_combined_chart.dart:102`, `financial_bar_chart.dart:65`,
    `expenses_section.dart:361,481`, `debt_cards_section.dart:361`.
  - Linha zero `Color(0xFFF87171)` em `financial_line_chart.dart:103`.
  - Âmbar de alerta via `Colors.amber.shade50/700/800/900` em
    `dashboard_page.dart:290,414,420,427`, `chart_empty_state.dart:17-18`.
- Duplicação de tokens: `positiveRateColor`/`negativeRateColor`
  (`financial_kpi_card.dart:102-103`) repetem `positiveColor`/`negativeColor`.
- Seed de tema `Color(0xFF2563EB)` em `main.dart:21` não referenciado por token.

**Correção proposta:** criar `lib/presentation/theme/app_tokens.dart` com
`DashboardColors` (receita, despesa, positivo, negativo, projeção, alerta/âmbar,
neutro, grade, linha zero, paleta de categorias única) e migrar todas as
referências; manter `dashboard_shared.dart` reexportando os tokens para não
quebrar importações existentes. Unificar as duas paletas de categorias em uma só.

---

## A2 — Legendas não interativas · **Alta**

**Localização:** `chart_legend.dart` (o widget suporta `visible`/`onToggle`, mas
nenhum consumidor usa), consumidores com `onToggle: (_) {}`:
- `dashboard_page.dart:446` (Evolução receitas/despesas), `:613` (fixas×variáveis), `:860` (fluxo de caixa).
- `debt_cards_section.dart:151` (endividamento), `:205` (composição das prestações), `:404` (faturas).
- `expenses_section.dart:358` (orçado×realizado).
- `net_worth_section.dart:121` (evolução patrimonial).

**Problema:** §11.3 exige legenda interativa com ocultar/exibir séries. O
`ChartLegend` tem o estado `visible` e o callback, mas os pais passam `onToggle: (_) {}`
e nunca re-renderizam o gráfico. `FinancialLineSeries` tem `visible`, mas
`FinancialBarSeries`/`FinancialOverlayLine` (`financial_combined_chart.dart:7-30`)
não têm campo `visible`; `FinancialCombinedChart` não filtra séries invisíveis.

**Correção proposta:** tornar `ChartLegend` stateful (controla o conjunto de séries
ocultas e emite `onChanged`); adicionar `visible` a `FinancialBarSeries` e
`FinancialOverlayLine`; fazer `FinancialCombinedChart` filtrar séries ocultas; e
ligar legenda↔gráfico em cada card (via um pequeno wrapper stateful reutilizável,
sem criar variação duplicada do `ChartLegend`).

---

## A3 — §9.3 colunas agrupadas em vez de empilhadas · **Alta**

**Localização:** `debt_cards_section.dart:213-248`.

**Problema:** "Juros e amortização das prestações" (decisão da Fase 3) usa
`FinancialCombinedChart` com 3 colunas **agrupadas** (amortização, juros, encargos)
+ linha "Prestação". A especificação §9.3 define **colunas empilhadas**
(`prestação = amortização + juros + encargos`), com a composição visualizada na
mesma barra.

**Correção proposta:** implementar barras empilhadas (fl_chart suporta `fromY`/`toY`
em `BarChartRodData`) e usá-las no §9.3; manter os mesmos valores/contratos (nenhuma
mudança numérica). A linha "Prestação" (total) pode permanecer como referência ou ser
substituída pela soma empilhada; manter o total visível no tooltip.

---

## A4 — Alinhamento tabular de valores monetários · **Média**

**Localização:** `financial_kpi_card.dart:62` e `emergency_reserve_card.dart:76`
usam `FontFeature.tabularFigures()`; **todos os demais** valores não usam:
`dashboard_page.dart:237` (vencimentos), `:816` (composição), `financial_bar_chart.dart:48`,
`debt_cards_section.dart:466,503,540,621`, `expenses_section.dart:493`,
`net_worth_section.dart:1017`, `outliers_section.dart:103`, `transactions_drilldown.dart:186`.

**Problema:** §3.2 exige "valores financeiros com alinhamento tabular". Só os KPIs
e a reserva aplicam tabular figures; os demais valores (vencimentos, rankings,
drill-down, tabelas) não, comprometendo o alinhamento vertical de dígitos.

**Correção proposta:** centralizar um `TextStyle` monetário tabular (token) e aplicar
nos valores monetários da camada de apresentação do dashboard; em tabelas, garantir
alinhamento à direita.

---

## A5 — `is_emergency_reserve` como campo cru · **Média**

**Localização:** `finance_entry_dialog.dart:131-158` (campo boolean renderizado como
`TextFormField`), `:167` (hint "true ou false"), `:189-191` (validação "Informe true
ou false"). Campo declarado em `finance_module.dart:205`.

**Problema:** no formulário de conta (`FinanceEntryDialog`, usado pelo módulo
"Contas" em `home_page.dart:136,161`), a designação da reserva de emergência aparece
como caixa de texto `true/false`, não como um controle claro (switch). O
`RecordEditor` já renderiza booleanos como `SwitchListTile` (`record_editor.dart:274-281`),
criando inconsistência entre os dois formulários.

**Correção proposta:** renderizar campos `boolean` como `SwitchListTile` no
`FinanceEntryDialog` (mantendo a coleta do valor como `true`/`false` para não mudar
o contrato de escrita). Atualizar `_storedValue`/estado para armazenar bool e
remover o hint/validação "true ou false" para booleanos.

---

## A6 — DashboardTabBar rola horizontalmente · **Média**

**Localização:** `dashboard_tab_bar.dart:21` (`SingleChildScrollView(scrollDirection: Axis.horizontal)`).

**Problema:** com 5 abas no mobile, a navegação exige rolagem horizontal e esconde
abas fora da viewport (decisão da Fase 3). §3.1 mobile pede navegação limpa e
§14.11 pede operabilidade por teclado.

**Correção proposta:** tornar responsivo — em telas largas manter as abas; em telas
estreitas usar um seletor compacto (ex.: `Wrap` de `ChoiceChip` que quebra linha, ou
`DropdownButton`), mantendo o mesmo contrato `(índice, rótulo)` e a acessibilidade por
teclado. Não quebrar o teste que toca `find.text('Fluxo de Caixa')`.

---

## A7 — Estados vazios/erro não distinguem as 8 situações · **Média**

**Localização:** `chart_empty_state.dart` (base), `dashboard_page.dart:680-684`
(projeção), `dashboard_page.dart:911-946` (comparação), `dashboard_page.dart:247-253`
e `:304-310` (vencimentos/alertas — OK).

**Problema:** §11.4 exige distinguir **zero confirmado, sem registros, dados
incompletos/parcial, não aplicável, carregando, erro de consulta, projeção sem
premissas, comparação sem valor calculável**. O `ChartEmptyState` cobre título/mensagem/ícone
e `coverageEmptyMessage` cobre os estados de cobertura, mas:
- A projeção de caixa (`_forecastCard`) usa a **mesma** mensagem para "série vazia"
  ("Sem projeção" / "Não foi possível projetar o saldo") e para erro de consulta,
  sem distinguir "projeção sem premissas".
- A comparação temporal (`_comparisonIndicator`) exibe só a soma de receitas e um
  rótulo de estado, sem mensagem/ação para "comparação sem valor calculável"
  (denominador zero) nem "sem informação" (período anterior à cobertura).
- Vários estados vazios usam mensagens genéricas ("Sem dados") sem orientação de
  ação (cadastrar/importar), contrariando §11.4.

**Correção proposta:** especializar o estado vazio da projeção (premissas ausentes ×
erro) e da comparação (indisponível × parcial × não calculável), com mensagem e ação
quando aplicável; reaproveitar `coverageEmptyMessage` onde já existe.

---

## A8 — Responsividade / grid de 12 colunas · **Média**

**Localização:** KPIs com `SizedBox(width: 260)` dentro de `Wrap` em
`dashboard_page.dart:324-366`, `debt_cards_section.dart:63-132`,
`expenses_section.dart:105-144`, `net_worth_section.dart:50-104`; pares 6+6 via
`LayoutBuilder(>= 900)` em `dashboard_page.dart:175,490` e `net_worth_section.dart:177`.

**Problema:** §3.1 define desktop 12 colunas (KPI 3 col, gráfico principal 12, dois
gráficos 6+6) e mobile 1 coluna / KPIs 1–2 colunas. A implementação usa largura fixa
(260px) que não escala: em desktops largos os KPIs não preenchem a largura e em
janelas ~900px cabem 3 KPIs desiguais. Não é um grid de 12 colunas real, mas é
funcional.

**Correção proposta:** substituir a largura fixa por uma distribuição responsiva
(comportamento 1/2/4 colunas conforme largura, usando frações), mantendo o visual
atual em desktops comuns. Baixo risco.

---

## A9 — Acessibilidade por teclado (§14.11) · **Média**

**Localização:** `dashboard_tab_bar.dart:26-56` (InkWell sem foco/semântica),
`chart_legend.dart:34-68` (InkWell sem foco/semântica).

**Problema:** abas e legendas usam `InkWell` sem `Focus`/`Semantics`/`Semantic` de
botão, portanto não são operáveis por teclado nem anunciadas corretamente por
leitores de tela. Os `FilterChip`/`DropdownButton` já são acessíveis por padrão.

**Correção proposta:** envolver os alvos em `FocusableActionDetector`/`Semantics`
(`button: true`) ou usar `InkWell` com `Semantics` e `Focus`, permitindo Enter/Espaço
e ordem de foco correta. Garantir contraste mínimo (texto de aba inativo usa
`disabledColor`, que pode ter contraste baixo).

---

## A10 — Componentes §3.3 ausentes/embutidos · **Baixa**

**Localização:** `PeriodComparisonIndicator` embutido em `dashboard_page.dart:386-400`
(footnotes KPI) e `:911-946` (`_comparisonIndicator`); `FinancialAlertCard` embutido
em `dashboard_page.dart:265-312` (`_alertsCard`); `FinancialDataTable` não usado no
dashboard (drill-down usa `ListView`/`ListTile` em `transactions_drilldown.dart:158-196`);
`ChartTooltip` embutido nos renderizadores fl_chart.

**Problema:** a especificação §3.3 lista esses componentes como reutilizáveis. Hoje a
lógica de comparação/alertas está duplicada ou inlined, e o drill-down não aproveita
uma tabela financeira consistente. Não é um bug funcional, mas reduz consistência.

**Correção proposta (opcional/baixa prioridade):** extrair `PeriodComparisonIndicator`
(reusado em KPI e gráfico de fluxo) e alinhar o drill-down a um estilo de tabela
quando fizer sentido. Não criar variações duplicadas.

---

## A11 — Painel de outliers sem feedback de salvamento · **Baixa**

**Localização:** `outliers_section.dart:33-47` (`_setOverride`: `save` → `flush` →
`bump`), `:129-156` (menu).

**Problema:** ao trocar o override, não há indicador de progresso, tratamento de
falha do `flush`, nem confirmação visual. Se o `flush` falhar, o usuário não é
informado e a UI pode dessincronizar do estado persistido. O `bump()` (Fase 7) é
funcional, mas a experiência de carregamento/atualização é omissa.

**Correção proposta:** adicionar estado de salvamento por item (ou global) e
tratamento de erro com `SnackBar`/mensagem, mantendo o `bump()` intacto.

---

## A12 — Identidade de série só por cor; sólido × tracejado na legenda · **Média**

**Localização:** `chart_legend.dart:42-51` (swatch colorido), `financial_line_chart.dart:79`
(dashArray para tracejado), `dashboard_page.dart:705-724` (histórico sólido × projetado tracejado).

**Problema:** §3.2 exige que a identidade de série seja consistente **sem depender
exclusivamente da cor**, e que "histórico sólido × projetado tracejado" seja
identificável. A legenda exibe apenas um quadrado colorido, não distinguindo
sólido/tracejado nem padrão de série.

**Correção proposta:** adicionar suporte de padrão (sólido/tracejado) ao
`ChartLegendItem` e renderizar o swatch conforme o padrão; usar nos gráficos com
série projetada.

---

## Observações fora do escopo (não alterar)

- Sinais de moeda: `formatMoney` usa `-R$ 1.234,56` (sinal antes do símbolo);
  `transactions_drilldown.dart:186` prefixa `+`/`-` manualmente. Convenção aceitável;
  não muda lógica.
- A paleta de categorias divergente entre `_categoryPalette` (6) e `_categoryColors`
  (10) é coberta por A1.
- `_DivergingColumns` (`net_worth_section.dart:303-377`) já usa tokens positivos/negativos.
