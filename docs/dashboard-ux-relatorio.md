# Relatório de Refinamento de UX/UI — Dashboard Financeiro (Fin Control)

**Data:** 2026-11-18/19 · **Escopo:** camada de apresentação do dashboard (Flutter Web).
Nenhuma lógica financeira, contrato de dados ou endpoint foi alterado.

**Auditoria completa:** [`docs/dashboard-ux-audit.md`](dashboard-ux-audit.md) (12 problemas A1–A12,
com prioridade e localização arquivo/linha).

---

## 1. O que foi corrigido

### A1 — Tokens centralizados de cor/tipografia (§3.2) · **Alta** ✅
- Criado `lib/presentation/theme/app_tokens.dart` com `DashboardColors`:
  receita/positivo=verde, despesa/negativo=vermelho, projeção=azul/roxo,
  informação=azul, alerta=âmbar (+`alertStrong`/`alertSurface` para contraste),
  neutro, grade, linha zero, seed da marca e **paleta única de categorias** (10 cores).
- `dashboard_shared.dart` agora reexporta os tokens e mantém os aliases
  (`incomeColor`, `expenseColor`, `positiveColor`, `negativeColor`, `neutralColor`)
  por compatibilidade.
- **Antes:** cores hardcoded e duplicadas em ~30 pontos (`Color(0xFF0EA5E9)`,
  `Colors.amber.shade50/700/800/900`, `Colors.red`, `positiveRateColor` duplicado,
  duas paletas de categoria divergentes). **Depois:** zero `Color(0x…)`/`Colors.amber`
  no dashboard; uma única fonte de verdade.

### A2 — Legendas interativas (ocultar/exibir séries) · **Alta** ✅
- **Antes:** todos os `ChartLegend` usavam `onToggle: (_) {}` (no-op); as séries não
  podiam ser ocultadas.
- **Depois:** novo `SeriesToggleChartCard` (composição de `FinancialChartCard` +
  `ChartLegend`, extensão prevista em §3.3) mantém o estado `visible` por série;
  `FinancialBarSeries`/`FinancialOverlayLine` ganharam `visible`; `FinancialCombinedChart`
  filtra séries ocultas. **8 gráficos** ligados à legenda (evolução de fluxo,
  fixas×variáveis, fluxo de caixa, endividamento, composição das prestações, faturas,
  orçado×realizado, evolução patrimonial).

### A3 — §9.3 colunas empilhadas · **Alta** ✅
- **Antes:** "Juros e amortização das prestações" com 3 colunas **agrupadas** + linha.
- **Depois:** novo renderizador `FinancialStackedBarChart` (colunas **empilhadas**
  `amortização + juros + encargos`), tooltip com a abertura completa + total
  ("Prestação"). Nenhuma mudança numérica.

### A4 — Alinhamento tabular de valores monetários · **Média** ✅ (parcial)
- Token `moneyFontFeatures` (`FontFeature.tabularFigures`) aplicado aos principais
  valores: ranking de barras, drill-down, outliers, próximos vencimentos e
  composição. KPIs e reserva já usavam.

### A5 — `is_emergency_reserve` como controle claro · **Média** ✅
- **Antes:** no `FinanceEntryDialog` (módulo Contas), booleanos eram caixas de texto
  `true/false`.
- **Depois:** campos `boolean` renderizados como `SwitchListTile` (igual ao
  `RecordEditor`); escrita preserva `true`/`false` (contrato inalterado).

### A6 — DashboardTabBar sem rolagem horizontal · **Média** ✅
- **Antes:** `SingleChildScrollView` horizontal (abas escondidas no mobile).
- **Depois:** `Wrap` que quebra linha em telas estreitas; todas as abas visíveis.

### A7 — Estados vazios/erro (§11.4) · **Média** ✅ (parcial)
- Projeção de caixa agora distingue **"Projeção sem premissas"** × **"Sem projeção"**
  × **"Erro ao carregar"**, com orientação de cadastro de recorrências.

### A8 — Responsividade dos KPIs (§3.1) · **Média** ✅
- **Antes:** `SizedBox(width: 260)` fixo nos 4 grupos de KPI.
- **Depois:** `FinancialKpiRow` distribui 1–4 colunas conforme a largura (desktop
  12 colunas → 4 KPIs; mobile 1–2 colunas).

### A9 — Acessibilidade por teclado (§14.11) · **Média** ✅ (parcial)
- Legendas e abas ganharam `Semantics(button: true, selected: …)` e rótulo
  acessível. (Foco explícito por Tab continua como refinamento — ver pendências.)

### A11 — Feedback no painel de outliers · **Baixa** ✅
- Override com indicador de progresso por item e `SnackBar` em caso de falha do
  `flush`; `bump()` preservado.

### A12 — Identidade de série sólido × tracejado · **Média** ✅ (parcial)
- `ChartLegendItem.dashed` + swatch tracejado na legenda; "Previsto" (dívidas)
  agora usa cor de projeção **tracejada**.

---

## 2. Verificação

| Checagem | Resultado |
|---|---|
| `dart analyze lib test` | **0 erros / 0 avisos** (49 infos de estilo pré-existentes) |
| `flutter test` | **105 aprovados**; 2 falhas **pré-existentes e não relacionadas** |
| `flutter build web` | **✓ sucesso** |

As 2 falhas são as mesmas documentadas nas Fases 2–7 como não relacionadas:
`test/transaction_recurrence_test.dart` e `test/web/json_export_test.dart`
(nenhum arquivo alterado por este refinamento é importado por elas).

**Teste visual no Chromium:** a compilação web e os testes de widget validam o
comportamento; a inspeção visual final deve ser feita pelo usuário com `finapp`
(ou `./dev.sh`), que reinicia o backend (porta 8000, já saudável) e abre o Flutter
Web no Chromium.

---

## 3. Pendências

1. **A7 — comparação "sem valor calculável":** o `_comparisonIndicator` já distingue
   `ok`/`parcial`/`indisponível`, mas ainda não exibe mensagem/ação dedicada para
   denominador zero em comparações.
2. **A9 — foco por teclado:** `Semantics` adicionada, mas os `InkWell` (abas/legenda)
   não são focáveis via Tab sem `Focus`/`FocusableActionDetector` explícito.
3. **A10 — componentes §3.3 embutidos:** `PeriodComparisonIndicator`,
   `FinancialAlertCard`, `FinancialDataTable` e `ChartTooltip` permanecem embutidos
   (não extraídos em classes próprias) — baixa prioridade, sem variação duplicada.
4. **A4 — tabular figures:** aplicado aos principais valores; tabelas/detalhes
   restantes podem receber o mesmo token.
5. **A12 — legenda da previsão de saldo:** o gráfico já usa tracejado no renderizador;
   a legenda da previsão (séries "Realizado/Projetado") ainda não está ligada ao
   `SeriesToggleChartCard`.
6. **Expandir gráfico (§3.3) e "universo exibido" (§11.3):** o card de gráfico ainda
   não oferece ação de expandir, e ao ocultar séries a escala é recalculada sem um
   rótulo explícito do universo exibido. Refinamentos de interação futuros.

---

## 4. Resumo (5–10 linhas)

Centralizei as cores/tipografia do dashboard em `DashboardColors` (`app_tokens.dart`),
eliminando valores hardcoded e as duas paletas de categoria divergentes. Tornei as
legendas de 8 gráficos interativas (ocultar/exibir série) e implementei as colunas
empilhadas do §9.3. Corrigi a designação de reserva como switch, a navegação por
abas sem rolagem horizontal, a responsividade dos KPIs (1–4 colunas), o alinhamento
tabular dos principais valores monetários e o feedback de salvamento dos outliers.
Verificação: `dart analyze` 0 erros, `flutter test` 105 aprovados (2 falhas
pré-existentes não relacionadas) e `flutter build web` com sucesso. Restam como
pendência de menor prioridade o foco por teclado explícito, a extração de alguns
componentes §3.3 e refinamentos de mensagens de comparação.
