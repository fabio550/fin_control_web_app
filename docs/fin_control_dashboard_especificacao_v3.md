# Fin Control — Especificação do Dashboard Financeiro

**Projeto:** `fin_control_web_app`  
**Plataforma:** Flutter Web  
**Módulo:** Dashboard  
**Versão do documento:** 3.0 — v2.0 revisada e preparada para implementação por agente de IA (novembro/2026)  
**Status:** Especificação funcional e técnica normativa; não presume que as entidades necessárias já existam  
**Fonte:** Especificação v1.0, decisões 1.1–7.7 (v2.0) e revisão v3 (decisões V3-1 a V3-12; ver §21).  
**Escopo:** Dashboard, sem substituir os requisitos das páginas transacionais e dos contratos individuais.

---

# 0. Como usar este documento (implementação por agente de IA)

## 0.1. Convenção normativa

- **Vinculante:** “deve”, “devem”, “não deve”, “não devem” e “obrigatório”.
- **Não vinculante:** “recomendado”, “sugerido”, “preferencialmente”, “pode” e “podem”. O agente pode adotar ou propor alternativa justificada, mas não deve tratá-los como requisito nem como proibição.
- **Parâmetros iniciais:** valores marcados como “parâmetro inicial” são ajustáveis; a alteração deve ser registrada no relatório da fase.
- **Exemplos:** blocos de exemplo e textos informativos não geram requisitos de comportamento.
- **Nomes conceituais:** tabelas, campos, classes e views citados são conceituais, salvo indicação contrária (§0.3).
- **Precedência em caso de conflito:** (1) decisões da §21.2; (2) decisões da §21.1; (3) regras transversais (§12, §17, §18, §19); (4) regras locais de cada aba e gráfico.

## 0.2. Protocolo de execução por fase

1. Trabalhar **uma fase por vez** (§15). Não antecipar itens de fases posteriores, exceto contratos de dados explicitamente exigidos.
2. **Contexto fixo** em toda fase: §0, §12, §14, §17, §18 e §19. **Contexto específico:** tabela “Seções-base por fase” (§15.1).
3. Antes de implementar, transformar cada critério de aceite da fase em **teste nomeado** (inicialmente falhando) e implementar até passar.
4. Ao concluir a fase, entregar relatório com: critérios de aceite × testes, desvios, parâmetros alterados, decisões tomadas e pendências.
5. Não exibir na interface abas ou gráficos de fases não concluídas (§2, §20).

## 0.3. Schema e estruturas novas

- Antes da Fase 0, o agente deve receber o **DBML/schema real** do `fin_control_web_app` e verificá-lo, produzindo um relatório de lacunas.
- Se faltar tabela, campo, relacionamento ou regra necessária e **não autorizada abaixo**: **parar e perguntar**. Não criar por inferência.
- **Estruturas novas autorizadas por esta especificação** (nomes conceituais; propor a migration e aguardar aprovação antes de aplicá-la):
  - `tracking_start_date` em conta, cartão e contrato (§12.7);
  - `calendar_dim` (§18.5);
  - `asset_valuation` (§8, §18.3);
  - `AlertRule` e `AlertOccurrence` (§5.6);
  - ocorrências do motor de qualidade de dados (§19.1);
  - campo `origem` (`informado` ou `calculado`) em parcelas e componentes de dívida (§12.3);
  - override de atipicidade por transação (§19.1);
  - preferências básicas de visualização (Fase 2).
- Snapshots de saldo e dívida **não** estão autorizados até a condição da §18.3 ser satisfeita.

## 0.4. Fora de escopo (não implementar)

- Workspaces, famílias ou compartilhamento de dados entre usuários (§3.7).
- Aba Consumo e Preços e heatmap antes das condições da §20.
- Cenários personalizados persistidos e exportações PDF/XLSX/imagem antes da Fase 7.
- Snapshots de saldo e dívida antes da medição prevista na §18.3.
- Estimativas ou projeções fora do contrato de projeções (§6.6, §12.5).
- Novas dependências de pacote sem proposta aprovada.

---

# 1. Objetivo

Desenvolver um dashboard analítico de finanças pessoais capaz de consolidar informações financeiras, identificar tendências de consumo, acompanhar o endividamento, avaliar a evolução patrimonial e projetar a disponibilidade financeira futura.

O dashboard deve responder principalmente às seguintes perguntas:

1. Qual é minha situação financeira atual?
2. Quanto recebi e quanto gastei?
3. Em quais categorias e estabelecimentos estou gastando mais?
4. Minhas despesas estão aumentando ou diminuindo?
5. Quanto da minha renda está comprometido?
6. Quanto estou pagando de juros?
7. Como meu patrimônio está evoluindo?
8. Quais compromissos financeiros terei nos próximos meses?
9. Meu saldo disponível será suficiente para cobrir os vencimentos futuros?
10. Quais produtos e serviços estão ficando mais caros?

O sistema deve priorizar **clareza visual, precisão financeira, comparabilidade temporal, rastreabilidade dos cálculos, qualidade dos dados e navegação progressiva entre dados agregados e detalhados**.

**Princípios vinculantes:** (a) não duplicar efeitos econômicos e de caixa; (b) distinguir fluxos de posições; (c) apresentar dados reais, estimativas e ausências como estados distintos; (d) implementar em entregas verticais testáveis; (e) manter a arquitetura final de seis abas, exibindo somente abas efetivamente funcionais; (f) isolar estruturalmente os dados por `user_id` (§18.6); (g) não decidir sozinho regra financeira não especificada: parar e perguntar (§0.3).

---

# 2. Arquitetura de navegação

O módulo Dashboard será composto por seis abas internas.

```text
Dashboard
│
├── 1. Visão Geral
│   ├── Indicadores financeiros
│   ├── Evolução do fluxo de caixa
│   ├── Distribuição de despesas
│   ├── Próximos vencimentos
│   └── Alertas financeiros
│
├── 2. Fluxo de Caixa
│   ├── Receitas × despesas × resultado
│   ├── Evolução do saldo
│   ├── Receitas por origem
│   ├── Despesas fixas × variáveis
│   └── Fluxo de caixa projetado
│
├── 3. Despesas
│   ├── Despesas por categoria
│   ├── Evolução das categorias
│   ├── Composição mensal
│   ├── Orçamento × realizado
│   ├── Ranking de estabelecimentos
│   └── Padrões de consumo
│
├── 4. Patrimônio
│   ├── Ativos × passivos
│   ├── Patrimônio líquido
│   ├── Composição patrimonial
│   └── Evolução dos ativos e obrigações
│
├── 5. Dívidas e Cartões
│   ├── Endividamento consolidado
│   ├── Evolução do saldo devedor
│   ├── Juros × amortização
│   ├── Parcelas futuras
│   ├── Comprometimento de renda
│   └── Evolução das faturas
│
└── 6. Consumo e Preços
    ├── Histórico de preços
    ├── Comparação entre estabelecimentos
    ├── Variação de preços por produto
    ├── Inflação pessoal
    └── Frequência de compras
```

As seis abas constituem a **arquitetura final**; sua publicação é **progressiva**, e abas inacabadas não devem ser exibidas como páginas vazias ou controles sem função. **Visão Geral, Fluxo de Caixa e Despesas permanecem separadas**. Consumo e Preços será disponibilizada somente após normalização adequada dos produtos e observações de preço; o heatmap fica fora do MVP.

As abas devem compartilhar o mesmo Design System e as **dimensões globais pertinentes**, sem impor todos os filtros a todas as métricas. A arquitetura de consultas, serviços e componentes é compartilhada para evitar duplicação de código e divergência de totais.

Não criar páginas principais separadas exclusivamente para análises diárias, semanais, mensais e anuais. A granularidade será controlada pelos filtros.

---

# 3. Layout e Design System

## 3.1. Estrutura visual

O dashboard deve utilizar um layout responsivo com:

- Menu lateral persistente em telas desktop, usando a navegação principal já existente no aplicativo.
- Cabeçalho contendo título, subtítulo e filtros essenciais; filtros avançados devem ser acessíveis sob demanda.
- Navegação horizontal por abas.
- Cards de indicadores financeiros.
- Gráficos organizados em grid.
- Tabelas de detalhamento quando necessárias.
- Estados de carregamento, ausência de dados e erro.

### Desktop

Utilizar preferencialmente grid de 12 colunas.

| Elemento | Largura sugerida |
|---|---|
| Card KPI | 3 colunas |
| Gráfico principal | 12 colunas |
| Dois gráficos relacionados | 6 colunas cada |
| Gráfico secundário | 6 ou 8 colunas |
| Ranking ou tabela lateral | 4 ou 6 colunas |

### Mobile

- Uma coluna principal.
- Cards KPI em uma ou duas colunas conforme largura disponível.
- Gráficos ocupando toda a largura disponível.
- Legendas reorganizadas para evitar sobreposição.
- Filtros avançados dentro de um painel expansível.

## 3.2. Diretrizes visuais

Adotar uma estética financeira moderna, minimalista e profissional.

Características:

- Tipografia consistente.
- Espaçamento uniforme.
- Bordas discretas.
- Cards com superfícies neutras.
- Hierarquia tipográfica clara.
- Ícones simples.
- Ausência de sombras excessivas.
- Cores semânticas usadas de maneira consistente.
- Valores financeiros com alinhamento tabular.

### Semântica das cores

| Informação | Representação |
|---|---|
| Receita | Verde |
| Despesa | Vermelho |
| Resultado positivo | Verde |
| Resultado negativo | Vermelho |
| Projeção | Azul ou roxo |
| Informação neutra | Cinza ou azul |
| Alerta | Âmbar |
| Dados históricos | Cores sólidas |
| Dados projetados | Linhas tracejadas |

A identidade de cada série deve ser consistente entre gráficos, sem depender exclusivamente da cor.

## 3.3. Componentes reutilizáveis

Criar componentes padronizados:

- `DashboardHeader`
- `DashboardTabBar`
- `DashboardFilters`
- `FinancialKpiCard`
- `FinancialChartCard`
- `ChartLegend`
- `ChartTooltip`
- `ChartEmptyState`
- `FinancialDataTable`
- `FinancialAlertCard`
- `PeriodComparisonIndicator`

**Componentes complementares (recomendados, não vinculantes):** `DataQualityStatus`, `DataIssueCenter`, `FinancialChartModeSwitch`, `ChartSeriesSelector`, `ComparisonPeriodControl` e `MetricUnavailableState`. São extensões dos onze componentes originais, não exigência de criar classes separadas quando houver possibilidade de reutilização.

**Biblioteca de gráficos:** adotar `fl_chart` como renderizador inicial, encapsulado em componentes próprios (ex.: `FinancialLineChart`, `FinancialBarChart` e `FinancialCompositionChart`). Heatmap e treemap podem recorrer a widgets Flutter, `CustomPainter` ou renderizadores especializados; não acoplar páginas à API do gráfico.

Cada card de gráfico deve permitir, quando aplicável:

- Exibir título e descrição.
- Exibir unidade monetária.
- Exibir legenda.
- Aplicar filtros próprios.
- Expandir gráfico.
- Exibir valores ao passar o mouse.
- Abrir detalhamento dos dados.
- Ocultar ou exibir séries.
- Exportar dados futuramente.

---

# 4. Sistema global de filtros

## 4.1. Filtro de período

Opções disponíveis:

| Período | Granularidade inicial |
|---|---|
| Últimos 7 dias | Diário |
| Últimos 30 dias | Diário |
| Últimas 12 semanas | Semanal |
| Últimos 6 meses | Mensal |
| Últimos 12 meses | Mensal |
| Últimos 24 meses | Mensal |
| Últimos 5 anos | Anual |
| Ano atual | Mensal |
| Ano anterior | Mensal |
| Personalizado | Adaptável |

A granularidade inicial é apenas uma preferência e pode ser alterada independentemente.

### Comportamento

- **“Últimos 5 anos” permanece sempre disponível**, sem exigir cinco anos de dados nem uma verificação adicional de cobertura para habilitar o seletor. Lacunas não são preenchidas artificialmente com zero. A cobertura real dos dados é informada por um rótulo não bloqueante “dados desde dd/mm/aaaa” (§12.7).
- O período selecionado deve ser compartilhado entre gráficos da mesma aba, salvo filtros locais explícitos.
- Permitir navegar para períodos anteriores e posteriores.
- Preservar filtros durante a navegação entre abas, quando compatíveis.
- Exibir claramente as datas inicial e final.
- Não incluir períodos futuros em gráficos exclusivamente históricos.
- Em análises projetadas, permitir períodos futuros.

## 4.2. Granularidade

Permitir:

- Dia
- Semana
- Mês
- Trimestre
- Ano

### Regras

- Semana: segunda-feira a domingo, identificada também pelo ano da semana (ano-semana ISO-8601; §18.5).
- Mês: mês-calendário.
- Trimestre: trimestre-calendário.
- Ano: ano-calendário.
- A definição de semana deve ser consistente em todo o aplicativo.
- Intervalos incompletos devem ser identificados.

**Trimestre** deve ser suportado pela camada de consulta para todas as métricas temporais compatíveis (via `calendar_dim`, §18.5), mas só deve ser exposto no seletor de granularidade nas abas **Fluxo de Caixa**, **Despesas** e **Dívidas e Cartões**. Nas demais abas, as granularidades expostas são as pertinentes à aba (§16).

Evitar granularidades que produzam excesso de pontos sem oferecer informação adicional. Para posições (saldo e patrimônio) utilizar a posição na data de fechamento; para fluxos, somar eventos do intervalo; para indicadores percentuais, recalcular numerador e denominador do intervalo, em vez de calcular média simples de percentuais.

## 4.3. Comparação temporal

Opções:

1. Período anterior equivalente.
2. Mesmo período do ano anterior.
3. Sem comparação.

Exemplos:

- Outubro de 2026 × setembro de 2026.
- Outubro de 2026 × outubro de 2025.
- Janeiro–junho de 2026 × janeiro–junho de 2025.

Quando o período atual estiver incompleto, comparar preferencialmente intervalos equivalentes de dias transcorridos.

A opção **“Mesmo período do ano anterior” permanece sempre selecionável**, sem exigir doze meses completos ou uma validação adicional de cobertura. Calcular com os valores registrados disponíveis. Quando faltar um termo necessário ou o denominador for zero, mostrar comparação indisponível em vez de inventar variação. Distinguir ausência de registros de zero comprovado usando `tracking_start_date` (§12.7): se o período de comparação for totalmente anterior à cobertura, a comparação é indisponível; se parcialmente coberto, é calculada e marcada como **parcial**.

## 4.4. Filtros financeiros

Permitir combinar filtros de:

- Conta.
- Cartão.
- Categoria.
- Subcategoria.
- Estabelecimento.
- Tag.
- Tipo de movimentação.
- Situação da transação.
- Regime de apuração.

### Hierarquia e contratos de filtros

- **Globais essenciais:** período e regime, quando aplicável.
- **Por aba:** filtros avançados adequados à análise (conta, cartão, categoria, estabelecimento, contrato etc.).
- **Locais:** modo, seleção de séries e outros controles de um gráfico específico.
- Definir uma matriz `métrica × dimensão × regime × comparação`; dimensões incompatíveis ficam indisponíveis e devem ser explicitadas na interface, não ignoradas silenciosamente.
- Separar estado de interface compartilhado de **chaves imutáveis tipadas por consulta**, com normalização determinística, igualdade por valor e invalidação seletiva após mutações financeiras.
- Preservar filtros válidos ao navegar; restabelecer padrões quando incompatíveis e indicar a mudança.
- Saldo e patrimônio são **posições** e não se submetem automaticamente a filtros de categoria, transação ou regime econômico.

### Regimes

**Caixa:** entradas e saídas efetivas de dinheiro.

**Competência:** receitas e despesas atribuídas ao período econômico correspondente.

Os dois regimes não devem produzir lançamentos duplicados.

## 4.5. Configurações iniciais por aba

| Aba | Período inicial |
|---|---|
| Visão Geral | Mês atual |
| Fluxo de Caixa | Últimos 12 meses |
| Despesas | Últimos 6 meses |
| Patrimônio | Últimos 24 meses |
| Dívidas e Cartões | Últimos 12 meses + projeção |
| Consumo e Preços | Últimos 12 meses |

---

# 5. Aba 1 — Visão Geral

## 5.1. Objetivo

Fornecer uma visão consolidada da situação financeira, permitindo identificar rapidamente saldos, receitas, despesas, compromissos e riscos.

## 5.2. Indicadores principais

Exibir quatro cards na primeira linha.

### KPI 1 — Saldo disponível

**Cálculo:**

```text
Saldo disponível =
Soma dos saldos das contas monetárias incluídas
```

Não somar limites de crédito como dinheiro disponível.

Exibir:

- Saldo atual.
- Variação em relação à data de comparação.
- Quantidade de contas consideradas.
- Data e hora de referência, quando relevante.

### KPI 2 — Receitas

```text
Receitas =
Soma das receitas reconhecidas no período
```

Exibir:

- Total recebido ou reconhecido.
- Variação percentual.
- Comparação com período anterior.

### KPI 3 — Despesas

```text
Despesas =
Soma das despesas reconhecidas no período
```

Exibir:

- Total.
- Variação percentual.
- Comparação com período anterior.

### KPI 4 — Resultado financeiro

```text
Resultado = Receitas - Despesas
```

Exibir:

- Resultado do período.
- Indicador positivo ou negativo.
- Taxa do regime ativo, quando o denominador for positivo: em **Competência**, a **taxa de resultado econômico**; em **Caixa**, a **taxa de superávit de caixa** (ver indicadores complementares abaixo). O rótulo e o regime ficam sempre visíveis no card.

**O KPI de saldo disponível é uma posição na data de referência, não um fluxo**, e deve aparecer visualmente separado ou inequivocamente identificado como **“Posição em dd/mm/aaaa”**. Receitas, despesas e resultado são indicadores do período e seguem o regime aplicável. Não atribuir ao saldo uma variação percentual baseada em soma de períodos.

---

### Indicadores complementares e confiabilidade

- **Taxa de resultado econômico** = resultado econômico / receitas econômicas do período, se denominador positivo.
- **Taxa de superávit de caixa** = excedente de caixa / recebimentos de caixa elegíveis, se denominador positivo.
- As taxas devem ter nomes e regimes explícitos; não usar “taxa de poupança” como sinônimo de ambos. Poupança ajustada é evolução posterior.
- **Cobertura da reserva de emergência:** oferecer referências de gastos essenciais, padrão atual de consumo e reserva explicitamente designada; horizontes configuráveis (por exemplo, seis ou doze meses) e métrica em meses quando a despesa de referência for positiva.
- Indicadores mostram estado de qualidade/cobertura quando houver problemas materiais; a central de pendências permite investigar e corrigir inconsistências.

## 5.3. Gráfico 1 — Evolução do fluxo de caixa

**Tipo:** gráfico de linhas com duas séries.

**Título:** Evolução de receitas e despesas

**Eixo X:** meses do período selecionado.

**Eixo Y:** valor monetário em reais.

**Séries:**

- Receitas.
- Despesas.

**Período inicial:** últimos 6 meses, incluindo o atual.

**Interações:**

- Tooltip com receitas, despesas e diferença.
- Ocultar ou exibir cada série.
- Selecionar um mês para abrir as transações correspondentes.

**Objetivo:** identificar tendências e períodos em que as despesas superaram as receitas.

---

## 5.4. Gráfico 2 — Distribuição das despesas

**Tipo:** barras horizontais ordenadas.

**Título:** Principais categorias de despesas

**Eixo X:** valor gasto.

**Eixo Y:** categorias.

**Dados:**

- Categoria.
- Valor total.
- Percentual do total de despesas.
- Quantidade de transações.

**Período inicial:** mês atual.

**Ordenação:** maior valor para menor valor.

Mostrar inicialmente as cinco maiores categorias, com acesso às demais.

**Interação:** clicar em uma categoria abre suas subcategorias e transações.

---

## 5.5. Componente — Próximos vencimentos

**Tipo:** lista ou tabela compacta.

Exibir:

- Descrição.
- Tipo de compromisso.
- Valor.
- Data de vencimento.
- Status.

Fontes previstas:

- Faturas.
- Parcelas de empréstimos.
- Transações recorrentes.
- Outras obrigações programadas.

**Período inicial:** próximos 30 dias.

Ordenar por vencimento crescente.

---

## 5.6. Componente — Alertas financeiros

Exemplos:

- Categoria acima do orçamento.
- Fatura próxima do vencimento.
- Prestação vencida.
- Saldo projetado negativo.
- Aumento expressivo de determinada despesa.
- Comprometimento elevado da renda.

Os alertas devem possuir regras objetivas e limites configuráveis, evitando notificações excessivas.

**Implementação:** separar `AlertRule` (definição de tipo, limiar, escopo, habilitação) de `AlertOccurrence` (evento detectado, evidência, severidade, estado, data). Um avaliador centralizado deve executar as regras sobre métricas canônicas; implantação progressiva. Não gerar ocorrências duplicadas para o mesmo evento sem política de atualização.

**Disponibilidade:** o alerta “Saldo projetado negativo” usa a projeção mínima da Fase 4 (§6.6) até a entrega do motor completo na Fase 5.

---

# 6. Aba 2 — Fluxo de Caixa

## 6.1. Objetivo

Analisar a movimentação financeira ao longo do tempo, separando entradas, saídas, resultados e disponibilidade futura.

### Indicadores

- Receitas totais.
- Despesas totais.
- Resultado acumulado.
- Saldo disponível.
- Média mensal de receitas.
- Média mensal de despesas.
- Taxa do regime ativo (§5.2).

---

## 6.2. Gráfico 1 — Receitas × despesas × resultado

**Tipo:** gráfico combinado.

**Título:** Evolução mensal do fluxo de caixa

**Eixo X:** mês.

**Eixo Y:** valor em reais.

**Séries:**

1. Receitas — colunas.
2. Despesas — colunas.
3. Resultado — linha.

**Período inicial:** últimos 12 meses.

### Regras

```text
Resultado mensal =
Receitas mensais - Despesas mensais
```

Usar o mesmo eixo monetário para as três séries.

Permitir alternar entre:

- Mensal.
- Semanal.
- Diário.
- Anual.

### Interações

- Tooltip com as três métricas.
- Clique para visualizar transações do período.
- Comparação com período anterior.

---

## 6.3. Gráfico 2 — Evolução do saldo

**Tipo:** gráfico de linha.

**Título:** Evolução do saldo disponível

**Eixo X:** período.

**Eixo Y:** saldo em reais.

**Série:** saldo consolidado das contas monetárias.

**Período inicial:** últimos 12 meses.

### Regra

Para agrupamento mensal, utilizar o saldo no fechamento de cada mês, não a soma dos saldos diários.

Permitir visualizar:

- Saldo consolidado.
- Saldo por conta.

### Interações

- Seleção de contas.
- Tooltip com saldo por conta.
- Detalhamento da posição financeira na data selecionada.

---

## 6.4. Gráfico 3 — Receitas por origem

**Tipo:** colunas empilhadas.

**Título:** Composição das receitas

**Eixo X:** mês.

**Eixo Y:** total de receitas.

**Séries:** categorias de receita.

Exemplos:

- Salário.
- Trabalho autônomo.
- Rendimentos.
- Outras receitas.

**Período inicial:** últimos 12 meses.

**Objetivo:** identificar dependência de fontes específicas e alterações na composição das receitas.

---

## 6.5. Gráfico 4 — Despesas fixas × variáveis

**Tipo:** colunas empilhadas.

**Título:** Composição das despesas por natureza

**Eixo X:** mês.

**Eixo Y:** despesas em reais.

**Séries:**

- Despesas fixas.
- Despesas variáveis.

**Período inicial:** últimos 12 meses.

A classificação não deve depender exclusivamente de o lançamento ser recorrente. Uma despesa pode ser periódica e ainda apresentar valor variável.

**Receitas:** registrar fontes recorrentes/não recorrentes e fixas/variáveis como dimensões distintas; não assumir renda de transporte por aplicativo como salário fixo. Análises de volatilidade, cenários conservador/central/otimista e comparação com resultados efetivos pertencem ao motor de projeções.

---

## 6.6. Gráfico 5 — Fluxo de caixa projetado

**Tipo:** gráfico de linhas, com segmentos históricos e projetados.

**Título:** Previsão de saldo

**Eixo X:** datas futuras.

**Eixo Y:** saldo projetado em reais.

**Período inicial:** próximos 90 dias.

### Fontes

- Saldo atual.
- Receitas previstas.
- Despesas recorrentes.
- Parcelas futuras.
- Faturas a vencer.
- Transações programadas.

### Cálculo

```text
Saldo projetado na data D =
Saldo inicial
+ Recebimentos previstos até D
- Pagamentos previstos até D
```

### Visualização

- Linha sólida para dados realizados.
- Linha tracejada para projeções.
- Marcador de transição entre histórico e futuro.
- Destaque para períodos de saldo negativo.

### Interações

- Selecionar 30, 60, 90 ou 180 dias.
- Exibir compromissos associados a cada ponto.
- Filtrar contas.
- Simular cenários futuramente.

Projeções devem ser identificadas como estimativas.

**Requisito arquitetural:** o gráfico consome o **motor de projeções independente**, desenvolvido de maneira incremental, com entradas de saldo, recebimentos previstos, recorrências, faturas, prestações e transações agendadas, sem contar duas vezes obrigações representadas por mais de uma origem. Diferenciar cenário, premissa, data de corte e valores realizados; oferecer backtesting de projeções quando houver histórico. Cenários de renda variável já integram o escopo aprovado; uma interface de cenários personalizados e persistidos fica para fase posterior.

**Projeção mínima (Fase 4):** antes do motor completo (Fase 5), a Fase 4 deve entregar uma projeção determinística com horizonte de 30 dias: `saldo atual − obrigações já conhecidas no horizonte` (faturas a vencer, parcelas de dívida e transações agendadas ou recorrentes cadastradas). Receitas entram somente se cadastradas como agendadas ou recorrentes. A projeção deve ser rotulada como **estimativa**, não tem cenários de renda e deve expor o mesmo contrato de dados (`CashFlowForecast`) do motor da Fase 5, para que este a substitua sem alterar a interface. Ela responde à pergunta 9 (§1), alimenta o alerta “Saldo projetado negativo” (§5.6) e não entra em indicadores históricos (§12.5).

---

# 7. Aba 3 — Despesas

## 7.1. Objetivo

Investigar a composição, evolução e concentração dos gastos.

### Indicadores

- Total de despesas.
- Média mensal.
- Maior categoria.
- Maior estabelecimento.
- Percentual de despesas fixas.
- Variação em relação ao período anterior.

---

## 7.2. Gráfico 1 — Despesas por categoria

**Tipo:** barras horizontais.

**Título:** Ranking de despesas por categoria

**Eixo X:** valor em reais.

**Eixo Y:** categorias.

**Período inicial:** últimos 6 meses.

### Dados

- Categoria.
- Valor total.
- Percentual do gasto total.
- Quantidade de transações.

Ordenar por valor decrescente.

Permitir selecionar uma categoria para visualizar suas subcategorias.

---

## 7.3. Gráfico 2 — Evolução por categoria

**Tipo:** gráfico de linhas múltiplas.

**Título:** Evolução das despesas por categoria

**Eixo X:** mês.

**Eixo Y:** valor em reais.

**Séries:** categorias selecionadas.

**Período inicial:** últimos 6 meses.

### Regras

- Mostrar inicialmente as cinco categorias de maior gasto no intervalo.
- Permitir adicionar ou remover categorias.
- Identificar as séries por cores consistentes.
- Exibir valores absolutos.
- Se houver muitas séries, permitir seleção, destaque de uma categoria e esmaecimento das demais; oferecer *small multiples* quando a leitura melhorar. Não depender exclusivamente da cor.

### Objetivo

Identificar:

- Crescimento de despesas.
- Redução de gastos.
- Sazonalidade.
- Mudanças no comportamento de consumo.

---

## 7.4. Gráfico 3 — Composição mensal das despesas (um componente, dois modos)

**Tipo:** colunas empilhadas com seletor entre **valor absoluto (R$, padrão)** e **participação percentual (100%)**. Não criar um segundo gráfico autônomo apenas para a escala percentual.

**Título:** Composição das despesas por categoria

**Eixo X:** mês.

**Eixo Y:** valores monetários em R$ no modo padrão; percentuais de 0% a 100% no modo relativo.

**Séries:** categorias de despesas.

**Período inicial:** últimos 12 meses.

### Objetivo

Mostrar tanto a variação absoluta quanto a participação de cada categoria ao longo do tempo, preservando o mesmo universo de dados. Alterar o modo não exige alterar registros financeiros nem refazer consultas quando os dados-base forem suficientes. Percentual só existe quando o total elegível é diferente de zero; valores sem categoria devem ser incluídos no denominador quando integrarem o total.

### Tooltip

- Categoria.
- Valor absoluto.
- Participação percentual.
- Total de despesas do mês.

---

## 7.5. Gráfico 4 — Orçado × realizado

**Tipo:** barras agrupadas.

**Título:** Acompanhamento do orçamento

**Eixo X:** categorias.

**Eixo Y:** valor em reais.

**Séries:**

- Valor orçado.
- Valor realizado.

**Período inicial:** mês atual.

### Indicadores complementares

```text
Diferença = Orçamento - Realizado

Execução (%) =
Realizado / Orçamento × 100
```

Exibir:

- Percentual utilizado.
- Valor restante.
- Valor excedido.

Categorias sem orçamento definido devem ser identificadas como tal, não tratadas automaticamente como orçamento zero.

---

## 7.6. Gráfico 5 — Ranking de estabelecimentos

**Tipo:** barras horizontais.

**Título:** Estabelecimentos com maiores despesas

**Eixo X:** valor gasto.

**Eixo Y:** estabelecimento.

**Período inicial:** últimos 6 meses.

### Dados

- Nome do estabelecimento.
- Total gasto.
- Número de compras.
- Ticket médio.

```text
Ticket médio =
Total gasto / Número de compras
```

Mostrar inicialmente os dez maiores estabelecimentos.

Permitir acessar o histórico de transações por estabelecimento.

---

## 7.7. Gráfico 6 — Mapa de calor de despesas

**Tipo:** heatmap.

**Título:** Intensidade dos gastos ao longo do tempo

**Eixo X:** dias da semana ou semanas do período.

**Eixo Y:** semanas ou dias da semana, conforme a visualização.

**Intensidade:** valor total de despesas no dia.

**Período inicial:** últimos 12 meses.

### Objetivo

Identificar:

- Dias com maior concentração de despesas.
- Frequência de consumo.
- Padrões semanais.
- Eventos de gasto atípicos.

Tooltip com data, total de despesas e quantidade de transações.

**Formato final aprovado:** eixo X = semanas do período/ano; eixo Y = dias da semana. Grade com intensidade por valor, quantidade de transações ou outra métrica elegível, escala robusta a outliers, diferenciação entre zero e ausência de dados e drill-down para o dia. A implementação do heatmap fica **fora do MVP**, sem adiar o modelo de agregações diárias.

---

# 8. Aba 4 — Patrimônio

## 8.1. Objetivo

Acompanhar a evolução da posição patrimonial, diferenciando ativos, obrigações e patrimônio líquido.

### Indicadores

- Ativos totais.
- Passivos totais.
- Patrimônio líquido.
- Variação patrimonial.
- Relação passivos/ativos.

### Fórmula principal

```text
Patrimônio líquido =
Ativos totais - Passivos totais
```

O cálculo deve considerar os ativos e passivos efetivamente cadastrados e avaliados.

**Dados históricos:** usar transações financeiras canônicas para reconstruir saldos e passivos e avaliações datadas (`asset_valuation`, obrigatórias) para ativos não monetários. Snapshots mensais de saldo e dívida são **opcionais, derivados e reconstruíveis**, e só devem ser implementados se a medição de desempenho indicar necessidade (§18.3). A avaliação datada é dado de origem; snapshots de saldo de contas e dívidas nunca são fontes de verdade.

**Reserva de emergência:** indicadores devem diferenciar ativos líquidos elegíveis, recursos expressamente alocados à reserva e obrigações; não equiparar todo patrimônio líquido a reserva acessível.

---

## 8.2. Gráfico 1 — Ativos × passivos × patrimônio líquido

**Tipo:** gráfico de linhas múltiplas.

**Título:** Evolução patrimonial

**Eixo X:** mês.

**Eixo Y:** valor em reais.

**Séries:**

- Ativos.
- Passivos.
- Patrimônio líquido.

**Período inicial:** últimos 24 meses.

### Regras

Utilizar valores posicionais no fechamento de cada período.

Não somar posições patrimoniais entre meses.

---

## 8.3. Gráfico 2 — Composição dos ativos

**Tipo:** barras horizontais ou treemap.

**Título:** Composição dos ativos

**Dados:**

- Dinheiro e contas.
- Investimentos.
- Veículos.
- Imóveis.
- Outros ativos.

**Período:** posição atual.

Exibir participação percentual e valor absoluto.

O gráfico somente deve incluir classes patrimoniais para as quais existam dados disponíveis.

---

## 8.4. Gráfico 3 — Composição dos passivos

**Tipo:** barras horizontais.

**Título:** Distribuição das obrigações

**Eixo X:** saldo devedor.

**Eixo Y:** instituição ou tipo de dívida.

Exemplos:

- Empréstimos consignados.
- Financiamentos.
- Cartões.
- Outras obrigações.

Evitar somar duas vezes obrigações já representadas em contratos ou faturas.

---

## 8.5. Gráfico 4 — Variação do patrimônio líquido

**Tipo:** colunas divergentes.

**Título:** Variação mensal do patrimônio líquido

**Eixo X:** mês.

**Eixo Y:** variação em reais.

### Fórmula

```text
Variação mensal =
Patrimônio líquido no fechamento atual
- Patrimônio líquido no fechamento anterior
```

Colunas positivas e negativas devem ser claramente diferenciadas.

### Objetivo

Identificar períodos de crescimento e redução patrimonial.

---

# 9. Aba 5 — Dívidas e Cartões

## 9.1. Objetivo

Consolidar obrigações financeiras, acompanhar a redução do saldo devedor, analisar juros e prever compromissos futuros.

### Indicadores

- Saldo devedor total.
- Total das prestações do mês.
- Juros pagos no período.
- Amortização realizada.
- Comprometimento da renda.
- Quantidade de contratos ativos.
- Total de faturas a vencer.

---

## 9.2. Gráfico 1 — Evolução do saldo devedor

**Tipo:** gráfico de linha.

**Título:** Evolução do endividamento

**Eixo X:** mês.

**Eixo Y:** saldo devedor em reais.

**Séries possíveis:**

- Saldo devedor total.
- Saldo por contrato.
- Saldo por instituição.

**Período inicial:** últimos 12 meses.

Permitir alternar para projeção de quitação.

**Indicadores complementares:** juros pagos no ano, juros apropriados quando documentados, encargos, custo financeiro acumulado, custo em percentual da renda de referência e evolução por contrato. Diferenciar saldos, amortização, pagamentos e projeções.

Diferenciar visualmente histórico e projeção.

---

## 9.3. Gráfico 2 — Composição das prestações

**Tipo:** colunas empilhadas.

**Título:** Juros e amortização das prestações

**Eixo X:** mês.

**Eixo Y:** valor em reais.

**Séries:**

- Amortização.
- Juros.
- Encargos adicionais, quando existentes.

**Período inicial:** últimos 12 meses.

### Relação

```text
Prestação total =
Amortização + Juros + Encargos
```

A composição deverá respeitar os valores efetivos de cada parcela.

Cada parcela e cada componente (juros, amortização, encargos) deve ter `origem`: `informado` (extraído de contrato, extrato ou fatura) ou `calculado` (derivado de taxa e sistema de amortização). Valores `calculado` devem ser exibidos como **estimados**, com rótulo e estilo visual distintos, e totais que misturem origens devem indicar a composição (§12.3).

### Interações

- Filtrar por contrato.
- Filtrar por instituição.
- Exibir percentual de juros sobre a prestação.
- Abrir a página individual do contrato.

---

## 9.4. Gráfico 3 — Parcelas futuras

**Tipo:** colunas empilhadas.

**Título:** Compromissos futuros com dívidas

**Eixo X:** mês futuro.

**Eixo Y:** valor total a pagar.

**Séries:** contratos ou instituições.

**Período inicial:** próximos 12 meses.

### Objetivo

Mostrar como as obrigações financeiras se distribuem ao longo do tempo.

Permitir visualizar a redução progressiva das prestações conforme os contratos sejam encerrados.

---

## 9.5. Gráfico 4 — Comprometimento da renda

**Tipo:** gráfico de linha.

**Título:** Comprometimento mensal da renda

**Eixo X:** mês.

**Eixo Y:** percentual da renda.

### Fórmula

```text
Comprometimento (%) =
Prestações consideradas / Renda de referência × 100
```

Permitir configurar a renda de referência:

- Renda líquida.
- Renda bruta.
- Renda disponível após descontos obrigatórios, quando informada.

Não misturar receitas extraordinárias com renda recorrente sem identificação.

**Renda de referência:** seleção de renda bruta, líquida ou disponível após descontos obrigatórios, quando informada; fontes de receita identificadas por recorrência e variabilidade. A seleção de fontes e janela de referência deve ser explícita. Não presumir estabilidade de rendimentos autônomos nem ocultar volatilidade.

### Visualização

- Linha do comprometimento efetivo.
- Linha de referência configurável.
- Destaque para períodos acima do limite.

---

## 9.6. Gráfico 5 — Evolução das faturas

**Tipo:** gráfico de linhas múltiplas.

**Título:** Evolução das faturas por cartão

**Eixo X:** mês de referência da fatura.

**Eixo Y:** valor em reais.

**Séries:** cartões selecionados.

**Período inicial:** últimos 12 meses.

### Regras

- Permitir selecionar um ou vários cartões.
- Utilizar um critério consistente de competência das faturas.
- Distinguir compras, encargos, créditos, pagamentos e saldo transportado.
- Não apresentar valores de compras e pagamentos como despesas independentes duplicadas.

### Interação

Clique no ponto para abrir a fatura correspondente.

---

## 9.7. Gráfico 6 — Composição das faturas

**Tipo:** colunas empilhadas.

**Título:** Composição mensal das faturas

**Eixo X:** mês da fatura.

**Eixo Y:** valor em reais.

**Séries:**

- Compras e serviços.
- Parcelamentos e encargos.
- Outros componentes de cobrança.

Créditos e pagamentos devem ser apresentados separadamente ou como componentes redutores, de forma explícita.

O gráfico deve preservar a reconciliação com o saldo final da fatura. A composição deve incluir os saldos trazidos, ajustes, encargos, créditos e pagamentos relevantes à equação de fechamento; compras e pagamentos não constituem duas despesas econômicas distintas.

---

# 10. Aba 6 — Consumo e Preços

**Status de implementação:** aba integralmente **pós-MVP**. Não disponibilizar enquanto faltar identidade canônica dos produtos, normalização de marca/variante, unidades e quantidades comparáveis, estabelecimento, data de observação e regras de qualidade. Isso não impede cadastrar produtos e detalhar itens transacionais antes da aba.

## 10.1. Objetivo

Utilizar os dados detalhados dos itens de compra para acompanhar preços, marcas, estabelecimentos e padrões de consumo.

### Indicadores

- Quantidade de produtos acompanhados.
- Variação média dos preços dos produtos comparáveis.
- Produto com maior aumento.
- Produto com maior redução.
- Total gasto em itens identificados.
- Estabelecimento com menor preço observado por produto.

---

## 10.2. Gráfico 1 — Histórico de preços

**Tipo:** gráfico de linha.

**Título:** Evolução do preço do produto

**Eixo X:** data da compra.

**Eixo Y:** preço unitário normalizado.

**Séries:** estabelecimentos selecionados ou marcas comparáveis.

### Filtros

- Produto.
- Marca.
- Estabelecimento.
- Unidade de medida.
- Período.

### Regras

Normalizar unidades antes da comparação.

Exemplos:

- R$/kg.
- R$/litro.
- R$/unidade.

Não comparar preços por embalagens de tamanhos diferentes sem normalização.

---

## 10.3. Gráfico 2 — Comparação entre estabelecimentos

**Tipo:** barras horizontais.

**Título:** Comparação de preços por estabelecimento

**Eixo X:** preço unitário normalizado.

**Eixo Y:** estabelecimento.

**Produto:** selecionado pelo usuário.

### Dados

- Estabelecimento.
- Último preço registrado.
- Data da última observação.
- Menor preço observado.
- Quantidade de observações.

### Objetivo

Identificar onde um determinado produto foi adquirido por menor valor.

Os preços históricos devem ser identificados pela data, sem sugerir que ainda estejam disponíveis. Também não presumir equivalência entre variantes, marcas e tamanhos de embalagens sem normalização.

---

## 10.4. Gráfico 3 — Variação percentual dos preços

**Tipo:** barras divergentes.

**Título:** Produtos com maiores variações de preço

**Eixo X:** variação percentual.

**Eixo Y:** produto.

### Fórmula

```text
Variação (%) =
(Preço final / Preço inicial - 1) × 100
```

Exigir observações comparáveis no início e no fim do intervalo, ou informar o critério utilizado para selecionar as observações.

Exibir separadamente aumentos e reduções.

---

## 10.5. Gráfico 4 — Inflação pessoal

**Tipo:** gráfico de linha.

**Título:** Evolução do índice pessoal de preços

**Eixo X:** mês.

**Eixo Y:** índice com base inicial igual a 100.

**Período inicial:** últimos 12 meses.

### Metodologia

Construir um índice a partir de uma cesta definida de produtos comparáveis e pesos explícitos.

Uma abordagem inicial é utilizar uma cesta fixa, acompanhando seu custo total ao longo dos meses.

```text
Índice no mês =
Custo da cesta no mês
/ Custo da cesta no período-base
× 100
```

Produtos sem preços comparáveis devem receber tratamento explícito, não valor zero automático.

Não confundir esse índice pessoal com índices oficiais de inflação. Índices derivados devem ser recalculados a partir da cesta e dos preços canônicos; caches reconstruíveis são admitidos. O cálculo não substitui metodologia estatística formal sem definição de cobertura, ponderações, ausências e regras de substituição.

---

## 10.6. Gráfico 5 — Frequência de compras

**Tipo:** colunas.

**Título:** Frequência de compra por produto

**Eixo X:** mês.

**Eixo Y:** quantidade adquirida ou número de compras.

**Séries:** produtos selecionados.

### Objetivo

Analisar:

- Recorrência do consumo.
- Frequência de reposição.
- Mudanças na quantidade comprada.
- Relação entre frequência e despesa total.

---

# 11. Interações e navegação analítica

## 11.1. Drill-down

Todos os gráficos compatíveis devem permitir navegação do dado agregado até os lançamentos que o compõem.

Exemplos:

```text
Despesas
  → Categoria Alimentação
    → Subcategoria Mercado
      → Estabelecimento Assaí
        → Transações
          → Itens comprados
```

```text
Dívidas
  → Instituição financeira
    → Contrato
      → Parcela
        → Juros e amortização
```

## 11.2. Tooltips

Os tooltips devem exibir informações relevantes, sem excesso de elementos.

Exemplo:

```text
Outubro de 2026

Receitas:       R$ 7.500,00
Despesas:       R$ 6.100,00
Resultado:      R$ 1.400,00
```

## 11.3. Legendas

- Legendas interativas.
- Possibilidade de ocultar séries.
- Cores consistentes.
- Identificação acessível também por texto ou padrão visual.
- Séries ocultas não alteram os dados armazenados, nem os totais canônicos; quando a escala visual for recalculada, indicar o universo exibido.

## 11.4. Estados vazios

Quando não existirem dados, não renderizar gráficos fictícios como se fossem reais.

Distinguir **zero confirmado**, **sem registros**, **dados incompletos**, **não aplicável**, **carregando**, **erro de consulta**, **projeção sem premissas** e **comparação sem valor calculável**. As opções “Últimos 5 anos” e “Mesmo período do ano anterior” permanecem disponíveis mesmo com histórico parcial; não introduzir bloqueios adicionais de cobertura nesses controles. Zero confirmado, sem informação (sem registros) e dados parciais seguem as definições da §12.7.

Exibir:

- Mensagem explicativa.
- Orientação para cadastrar ou importar registros.
- Ação de navegação para o módulo correspondente.

---

# 12. Regras financeiras e integridade dos dados

## 12.0. Classificação de eventos e critérios gerais

Cada evento deve ser modelado com identidade estável, `user_id`, vínculos com operações relacionadas e classificação econômica/caixa/patrimonial. O **valor armazenado pode ser positivo**, e o sinal de cada efeito é **derivado da classificação canônica**, não decidido por cada widget.

- **Despesa econômica:** consumo, serviço, juros ou encargo reconhecido na competência, conforme vínculo e tipo; não confundir com qualquer saída bancária.
- **Desembolso de caixa:** saída efetiva de conta monetária; inclui pagamentos de principal e faturas sem duplicar despesas econômicas.
- **Receita econômica versus recebimento:** reconhecer segundo o regime e a data pertinente; não duplicar transferências próprias ou desembolso de empréstimo como receita econômica.
- **Movimentação patrimonial:** alteração de ativo ou passivo sem necessariamente constituir despesa/receita.
- **Evento contratual futuro:** obrigação ou previsão ainda não realizada.

Criar relações e critérios explícitos para compra/fatura/pagamento, contrato/parcela/pagamento, transferências pareadas, estorno, reversão e ajuste. Uma mesma operação pode produzir efeitos distintos em universos analíticos diferentes; todos devem ser consultados por relações/consultas canônicas, não por regras duplicadas de `CASE type` em cada gráfico.

**Tipos ainda não suportados:** até a fase em que seu tratamento for definido (§15), operações de tipos não suportados (empréstimo, estorno, reavaliação de ativo) não devem ser classificadas por suposição: ficam fora dos KPIs e devem ser sinalizadas pelo motor de qualidade como “tratamento pendente”.

## 12.1. Transferências internas

Transferências entre contas próprias devem atualizar os respectivos saldos, mas não constituem receitas ou despesas.

## 12.2. Cartões de crédito

O sistema deve distinguir:

- Data da compra.
- Competência da despesa.
- Fatura vinculada.
- Vencimento.
- Pagamento.
- Encargos.
- Saldo em aberto.

Evitar duplicidade entre compras e pagamentos de faturas.

**Datas obrigatoriamente distinguíveis:** compra, competência econômica, referência e vencimento da fatura, pagamento e sua liquidação (conforme dados existentes). Regime econômico normalmente utiliza a data de compra para aquisições, salvo exceções classificadas; regime de caixa utiliza o pagamento efetivo da fatura. Compras parceladas requerem dimensões distintas para aquisição, cronograma de obrigação, pagamentos e encargos, com exceções explícitas quando a competência econômica não coincide com a compra. Não converter automaticamente todas as compras parceladas em despesa econômica distribuída pelos vencimentos das parcelas.

## 12.3. Empréstimos

Distinguir:

- Principal contratado.
- Principal em aberto.
- Amortização.
- Juros.
- Tarifas e encargos.
- Prestação total.
- Pagamento efetivo.

A amortização reduz o passivo. Os juros e encargos econômicos elegíveis são despesas financeiras, mas não despesas de consumo; separar juros apropriados/pagos, amortizações, tarifas, multas e pagamentos. A concessão do crédito aumenta o caixa e o passivo, não a receita econômica. A composição das prestações deve reconciliar com o valor devido/efetivamente pago conforme o estado.

Quando a abertura entre juros e amortização não for informada pela instituição, ela pode ser calculada a partir da taxa e do sistema de amortização, com `origem = calculado` (estimado). A soma `amortização + juros + encargos` deve reconciliar com a prestação; resíduos de arredondamento são alocados de forma determinística (§17.2). Contratos com abertura somente calculada devem aparecer no motor de qualidade como “composição estimada”.

## 12.4. Patrimônio

Ativos e passivos devem representar posições em determinada data.

Não somar saldos de fechamento de períodos diferentes.

## 12.5. Projeções

Separar:

- Realizado.
- Previsto.
- Vencido.
- Cancelado.

Valores projetados não devem entrar automaticamente em indicadores históricos de movimentação realizada. O motor de projeções tem especificação e contratos próprios, com cenários, dependências e testes progressivos.

## 12.6. Dados incompletos

Quando informações necessárias não estiverem disponíveis:

- Exibir indicador indisponível ou parcial.
- Informar a ausência de dados.
- Evitar estimativas não identificadas.
- Não tratar valores desconhecidos como zero.

**Qualidade de dados:** motor central de validação, regras parametrizáveis quando pertinente, ocorrências persistentes ou reconstruíveis e uma central de pendências com ações para classificar transações, reparar vínculos e reconciliar faturas. Os KPIs devem sinalizar confiabilidade conhecida; não bloquear os filtros “Últimos 5 anos” e “Mesmo período do ano anterior” por falta de cobertura histórica (§12.7).

## 12.7. Cobertura e data de início de acompanhamento

- Cada **conta**, **cartão** e **contrato** deve ter `tracking_start_date` (nome conceitual): a primeira data a partir da qual os lançamentos daquela entidade estão completos.
- **Origem:** informada pelo usuário. Na ausência, assume-se a data do primeiro lançamento, marcada como **inferida** até confirmação; o motor de qualidade deve sinalizar datas inferidas (§19.1).
- **Estados por entidade e período:**
  - período anterior a `tracking_start_date`: **sem informação**;
  - período dentro da cobertura, sem lançamentos: **zero confirmado**;
  - consolidado de várias entidades em que algumas têm cobertura no período e outras não: **parcial**, com a lista das entidades sem cobertura.
- Valores **sem informação** nunca devem ser convertidos em zero em gráficos, KPIs ou comparações.
- Posições (saldo, patrimônio, dívida) em datas anteriores à cobertura são **indisponíveis**.
- Os seletores “Últimos 5 anos” e “Mesmo período do ano anterior” permanecem sempre disponíveis. A cobertura é exibida por rótulo informativo “dados desde dd/mm/aaaa” (menor `tracking_start_date` entre as entidades filtradas), **sem bloqueio**.
- Os testes de cobertura estão na §19.3.

---

# 13. Arquitetura técnica

## 13.1. Separação de responsabilidades

Os widgets devem apenas apresentar os dados recebidos.

Os cálculos financeiros não devem ser realizados diretamente dentro dos componentes gráficos.

**Arquitetura definitiva:** views SQL canônicas para relações semânticas estáveis, consultas SQL parametrizadas para filtros/agregações variáveis, acesso via `AnalyticsRepository`, serviços de domínio para cálculo não trivial e providers Riverpod. Widgets gráficos recebem modelos de apresentação, não entidades SQL nem regras contábeis.

Estrutura conceitual:

```text
Dados persistidos (por user_id)
       ↓
Views canônicas + consultas parametrizadas
       ↓
AnalyticsRepository + serviços/casos de uso
       ↓
Modelos e métricas financeiras tipadas
       ↓
Providers Riverpod family + cache/invalidação
       ↓
Estado de apresentação do Dashboard
       ↓
Componentes próprios (fl_chart e especializados)
```

## 13.2. Objetos analíticos reutilizáveis

Criar estruturas conceituais para:

- `DashboardFilterState` (estado de interface)
- `MetricQueryKey` e objetos de filtros imutáveis específicos (ex.: `CashFlowQuery`, `DebtBalanceQuery`)
- `DateRange`
- `TimeGranularity`
- `FinancialKpi`
- `FinancialTimeSeries`
- `FinancialCategoryBreakdown`
- `PeriodComparison`
- `CashFlowForecast`
- `DebtAnalytics`
- `NetWorthSnapshot`
- `ProductPriceHistory`

## 13.3. Granularidade das consultas

As consultas devem oferecer agrupamentos por (os temporais via `calendar_dim`, §18.5):

- Dia.
- Semana.
- Mês.
- Trimestre.
- Ano.
- Conta.
- Categoria.
- Estabelecimento.
- Contrato.
- Produto.

## 13.4. Performance

- Agregar os dados antes de apresentá-los.
- Evitar carregar todas as transações para construir cada gráfico.
- Reutilizar resultados quando filtros forem idênticos.
- Recalcular apenas as métricas afetadas pelas mudanças.
- Utilizar igualdade por valor, datas normalizadas, coleções com ordenação canônica e chaves tipadas de consulta em providers `family`; não incluir filtros irrelevantes na chave.
- Invalidar cache Riverpod e, quando existirem, snapshots persistidos por mecanismos distintos após mutações, observando `user_id`, data efetiva e entidades afetadas.
- Não assumir que `family` garante armazenamento permanente; administrar retenção/descarte e medir performance.
- Testar consultas com volumetrias representativas antes de introduzir otimizações que aumentem complexidade.
- Paginar tabelas extensas.
- Utilizar agregações eficientes no banco de dados.

---

# 14. Critérios de qualidade e validação

O dashboard deverá atender aos seguintes critérios:

1. Os totais dos gráficos devem corresponder aos totais das consultas financeiras equivalentes.
2. Transferências internas não devem inflar receitas ou despesas.
3. Compras e pagamentos de cartão não devem duplicar gastos.
4. Parcelas devem respeitar a divisão entre principal, juros e encargos.
5. Mudanças de filtro devem atualizar todas as visualizações relacionadas.
6. Dados futuros devem ser identificados como previstos.
7. Períodos sem lançamentos devem ser diferenciados de períodos sem informação.
8. Valores monetários devem ser persistidos em **centavos inteiros**; cálculos intermediários com precisão decimal/racional e rateio determinístico; testes exigem conciliação exata em centavos.
9. As métricas devem possuir definições únicas e reutilizáveis.
10. Gráficos devem manter legibilidade em resoluções desktop e mobile.
11. Filtros e legendas devem ser acessíveis por teclado.
12. O sistema deve distinguir ausência de dados, valor zero e erro de carregamento.
13. Taxas contratuais/informadas devem ser persistidas em precisão decimal ou racional explicitada; percentuais e índices derivados são recalculáveis, podendo compor caches reconstruíveis. `double` pode ser usado na apresentação quando adequado.
14. Testes unitários, integração SQL e reconciliação entre visões devem cobrir registros de cartão, transferências, empréstimos, contas, filtros, estornos, snapshots (quando existirem) e índices.
15. Os dados de um `user_id` não podem ser misturados com os de outro nas consultas, views, caches, agregações ou exportações. Não construir arquitetura de família/workspaces no MVP. O isolamento deve ser estrutural (§18.6) e coberto por teste de contrato com dois usuários.
16. A UI deve exibir apenas abas funcionalmente prontas, com qualidade, acessibilidade e navegação testadas.
17. Projeções e cenários devem permanecer diferenciados dos fatos realizados e ter premissas identificáveis.
18. Cada intervalo de cada série deve ter estado explícito: zero confirmado, sem informação ou parcial (§12.7).

---

# 15. Roadmap de implementação — fases 0 a 7

**Estratégia:** entregas verticais testáveis, com modelo, consulta, domínio, provider, interface e validações. As fases indicam prioridade e dependência; atividades independentes podem evoluir em paralelo. Abas e gráficos só são exibidos quando funcionais. Itens das fases posteriores não são excluídos, apenas adiados. O protocolo de execução está na §0.2.

## 15.1. Seções-base por fase

Além do contexto fixo (§0, §12, §14, §17, §18, §19):

| Fase | Seções-base |
|---|---|
| 0 | §12.7, §17.4 (casos 1, 6, 7 e 8), §18.5, §18.6 |
| 1 | §3, §4.1, §4.5, §5.1 a §5.4, §6.3, §11.4, §13 |
| 2 | §4, §6.2, §11, §13.4, §18.2 |
| 3 | §9, §12.2, §12.3, §17.4 (casos 2 a 4 e 7a) |
| 4 | §5.5, §5.6, §6.4, §6.5, §6.6 (projeção mínima), §7 (exceto §7.7), §17.4 (casos 5 e 9), §19.1 |
| 5 | §6.6, §12.5 |
| 6 | §5.2 (reserva), §8, §18.3, §17.4 (caso 11) |
| 7 | §7.7, §10, §19.1 (outliers), §20 (exportações) |

## 15.2. Mapa de entrega dos gráficos por fase

| Fase | Entregas |
|---|---|
| 1 | KPIs (§5.2), §5.3, §5.4, §6.3 (saldo consolidado) |
| 2 | §6.2 (com alternância de granularidade e comparação), §6.3 (saldo por conta) |
| 3 | §9.2 a §9.7 |
| 4 | §5.5, §5.6, §6.4, §6.5, §7.2 a §7.6, projeção mínima de 30 dias |
| 5 | §6.6 (motor completo) |
| 6 | §8.2 a §8.5 |
| 7 | §7.7 (heatmap), §10.2 a §10.6 |

## Fase 0 — Fundação mínima (apenas o que a Fase 1 consome)

- [ ] Receber o schema real e produzir o relatório de lacunas (§0.3).
- [ ] Definições canônicas de receita, despesa, transferência pareada, compra no cartão, pagamento de fatura (cartão básico), regimes de caixa e competência e posição de saldo (§12.0 a §12.2, §17.1, §17.4 casos 1, 6, 7 e 8).
- [ ] Persistência monetária em centavos inteiros e rateio determinístico (§17.2).
- [ ] `user_id` em todas as entidades, isolamento estrutural e teste de contrato com dois usuários (§18.6).
- [ ] `tracking_start_date` (§12.7) e `calendar_dim` (§18.5), com testes.
- [ ] SQL canônico mínimo: classificação de eventos econômicos e de caixa, e contratos de reconciliação correspondentes.
- [ ] Motor de qualidade mínimo: lançamento sem categoria, vínculo de fatura ausente, par de transferência incompleto, tipo não suportado (“tratamento pendente”) e data de início inferida.

**Fora da Fase 0:** empréstimos, estornos, reserva de emergência, patrimônio, produtos e projeções.

**Aceite:** casos de exemplo de cartão básico (compra após o fechamento e pagamento total da fatura), transferências (mesma data e datas distintas) e regimes econômico e de caixa reconciliados sem diferença em centavos; testes de `calendar_dim`; teste de contrato com dois usuários.

## Fase 1 — Dashboard essencial e quatro KPIs

- [ ] Layout responsivo, componentes do Design System, navegação apenas com abas prontas.
- [ ] `AnalyticsRepository`, consultas-base e providers essenciais.
- [ ] Saldo disponível como posição em data de referência; receitas, despesas e resultado como fluxos do período, com a taxa do regime ativo (§5.2).
- [ ] Evolução de receitas e despesas, saldo consolidado e principais categorias, com drill-down inicial.
- [ ] Estados de erro, zero confirmado, sem informação, parcial e ausência de dados (§12.7), e alertas de qualidade material.

**Aceite:** totais consistentes entre cards, gráficos e consultas, inclusive nos regimes de caixa e competência; estados de cobertura corretos; teste de contrato com dois usuários nas consultas da fase.

## Fase 2 — Filtros, navegação analítica e preferências básicas

- [ ] Filtros essenciais, avançados por aba e locais; contratos de compatibilidade por métrica.
- [ ] Dia, semana, mês e ano nos gráficos compatíveis; trimestre suportado na consulta e exposto apenas em Fluxo de Caixa, Despesas e Dívidas e Cartões; período “Últimos 5 anos” sempre disponível.
- [ ] Comparação com período anterior e com o mesmo período do ano anterior, sempre selecionáveis; estados indisponível e parcial conforme §4.3 e §12.7.
- [ ] Filtros tipados, Riverpod `family`, chaves normalizadas e invalidação direcionada.
- [ ] Drill-down até transações e informações de origem.
- [ ] Persistência das preferências básicas e dos filtros relevantes.

**Aceite:** mudanças de filtros atualizam somente as métricas afetadas e não violam os contratos de aplicabilidade.

## Fase 3 — Dívidas e Cartões

- [ ] Antes de codar: decisões pendentes dos casos 3 e 7a (§17.4) resolvidas pelo autor.
- [ ] Definições canônicas de empréstimo (principal, juros, amortização, encargos, desembolso) e de estorno de cartão; pagamento parcial e transporte de saldo da fatura (§17.4 casos 2 e 4).
- [ ] Saldo devedor consolidado e por contrato; posição prevista × realizada.
- [ ] Juros, amortização, encargos, parcelas futuras e comprometimento da renda; `origem` (`informado` ou `calculado`) em parcelas e componentes, com exibição de estimados (§12.3).
- [ ] Evolução e composição de faturas sem dupla contabilização.
- [ ] Abrir contrato, parcela e fatura a partir de pontos agregados.
- [ ] Custos financeiros acumulados e relativos à renda, com fontes recorrentes e variáveis explicitadas.

**Aceite:** prestações, juros e faturas reconciliados, com valores, origens e estados rastreáveis.

## Fase 4 — Despesas, orçamento e operação

- [ ] Antes de codar: decisão pendente do caso 9 (§17.4) resolvida pelo autor.
- [ ] Estorno fora do cartão (§17.4 caso 5).
- [ ] Evolução e concentração por categoria, estabelecimento, tags e natureza fixa/variável (§6.5, §7.2 a §7.6).
- [ ] Composição das receitas por origem (§6.4).
- [ ] Gráfico único de composição de despesas, com modos absoluto (padrão) e percentual 100%.
- [ ] Orçado × realizado; ranking de estabelecimentos; próximos vencimentos e alertas.
- [ ] Projeção mínima de 30 dias (§6.6), com alerta “Saldo projetado negativo”.
- [ ] Motor de qualidade ampliado, central de pendências e estados de confiabilidade.
- [ ] Exportação CSV para consultas e tabelas estáveis, com os filtros e o `user_id` aplicáveis.

**Aceite:** categorias, despesas gerais e subgrupos reconciliados, incluindo “sem categoria”; projeção mínima reproduzível a partir dos vencimentos cadastrados.

## Fase 5 — Projeções de caixa e renda variável

- [ ] Motor de projeções separado das visualizações, com especificação própria, substituindo a projeção mínima sem alterar o contrato `CashFlowForecast`.
- [ ] Recorrências, parcelas, faturas, pagamentos programados e recebimentos previstos sem duplicidade.
- [ ] Cenários básicos de renda variável e volatilidade, com premissas explícitas e possibilidade de backtesting.
- [ ] Séries históricas sólidas e estimativas tracejadas, com alertas de saldo negativo.

**Aceite:** previsões reproduzíveis por conjunto de premissas; fatos realizados não contaminados por estimativas.

## Fase 6 — Patrimônio e reserva de emergência

- [ ] Antes de codar: decisão pendente do caso 11 (§17.4) resolvida pelo autor.
- [ ] Avaliações datadas de ativos não monetários (`asset_valuation`); reconstrução direta de saldos e passivos.
- [ ] Medição de desempenho das consultas de posição (§18.3); snapshots só se o critério for atingido.
- [ ] Ativos × passivos × patrimônio, composição e variação patrimonial.
- [ ] Cobertura de emergência com múltiplas bases de despesa e reserva designada.

**Aceite:** posições históricas reconciliadas, sem somar valores de fechamento de meses diferentes; relatório da medição de desempenho.

## Fase 7 — Consumo e preços e funcionalidades avançadas

- [ ] Habilitar a aba Consumo e Preços somente após normalização de itens, marcas e variantes, quantidades e unidades.
- [ ] Histórico e comparação de preços, variações, inflação pessoal e frequência de compras, com metodologia definida.
- [ ] Heatmap semanal × dia, intensidades alternáveis e drill-down.
- [ ] Outliers estatísticos com override opcional por transação, sem eliminar operações dos totais realizados (§19.1).
- [ ] Exportações PDF, XLSX e imagens, cenários personalizados persistidos, comparação avançada e personalização completa.

**Aceite:** comparações de preço com unidades equivalentes, dados ausentes explicitados e métricas financeiras independentes de parâmetros visuais.

## Definição de pronto (todas as fases)

- Testes dos critérios de aceite passando, incluindo os contratos de reconciliação aplicáveis (§19.2).
- Interface sem abas ou gráficos de fases não concluídas; estados de erro, zero confirmado, sem informação e parcial implementados.
- Filtros e legendas acessíveis por teclado.
- Relatório da fase conforme §0.2.

---

# 16. Resumo da configuração inicial

| Aba | Gráfico principal | Período inicial | Granularidade inicial | Observação |
|---|---|---|---|---|
| Visão Geral | Evolução de receitas × despesas | 6 meses | Mensal | KPIs de posição e fluxos diferenciados; mês atual nos cards |
| Fluxo de Caixa | Receitas × despesas × resultado | 12 meses | Mensal | Trimestre exposto; projeção mínima na Fase 4 e motor completo na Fase 5 |
| Despesas | Evolução por categoria | 6 meses | Mensal | Composição absoluta/100% em único componente; trimestre exposto |
| Patrimônio | Ativos × passivos × patrimônio | 24 meses | Mensal | Requer histórico de posições e avaliações |
| Dívidas e Cartões | Evolução do saldo devedor | 12 meses (+ projeção) | Mensal | Compromissos futuros com horizonte próprio; trimestre exposto |
| Consumo e Preços | Histórico de preços | 12 meses | Mensal | **Pós-MVP**, após normalização de produtos |

**Presets adicionais preservados:** 7 dias, 30 dias, 12 semanas, 6/12/24 meses, 5 anos, ano atual, ano anterior e período personalizado. Trimestre exposto apenas em Fluxo de Caixa, Despesas e Dívidas e Cartões (§4.2). Esta tabela foi revisada na v3 contra §4.5 e §5–§10. Comparação anual permanece selecionável sem requisito de doze meses completos.

---

# 17. Contratos financeiros transversais [consolidação]

## 17.1. Matriz de reconhecimento econômico, caixa e posição

| Evento | Resultado econômico | Fluxo de caixa | Posição patrimonial | Referência principal |
|---|---|---|---|---|
| Salário reconhecido/recebido | Receita por competência | Entrada ao receber | Aumenta posição monetária | 2.1, 2.5 |
| Compra à vista | Despesa conforme competência | Saída no pagamento | Redução de caixa | 2.1 |
| Compra no cartão | Despesa econômica na data pertinente | Sem saída imediata da conta bancária | Gera obrigação | 2.3, 2.4 |
| Pagamento da fatura | Não repete a despesa das compras | Saída de conta monetária | Reduz obrigação | 1.5, 2.3 |
| Transferência própria | Não é receita nem despesa | Movimentos pareados entre contas | Consolidado neutro | 1.5 |
| Desembolso de empréstimo | Não é receita econômica | Entrada de recursos | Aumenta caixa e passivo | 2.1, 2.2 |
| Amortização | Não é despesa econômica | Saída de recursos | Reduz passivo | 2.2 |
| Juros e encargos | Despesa financeira na competência definida | Saída quando pagos | Afetam obrigação/caixa | 2.2, 4.5 |
| Reavaliação de ativo | Não equivale automaticamente a renda operacional | Sem caixa | Atualiza valor patrimonial estimado | 1.3 |

A tabela expressa contratos conceituais, validados contra o schema real (§0.3). Os casos-limite estão na §17.4; casos marcados “Decisão pendente” exigem decisão do autor antes da fase indicada.

## 17.2. Precisão e taxas

- Valor monetário de origem: centavos inteiros, com conversão de moeda/escala controlada.
- Cálculos de juros e rateios: decimal exato ou racional apropriado, regras de arredondamento centralizadas e distribuição determinística do resíduo de centavos.
- Taxas contratuais e informadas: representação decimal/racional com escala documentada.
- Percentuais e índices derivados: recalcular das fontes; caches materializados reconstruíveis permitidos; `double` somente onde a apresentação tolera aproximação.
- Percentuais com denominador nulo/zero: indicar não calculável, não infinito nem 0% inventado.

## 17.3. Convenções de comparação temporal

- **Fluxos:** agregação dentro do intervalo de competência ou caixa.
- **Posições:** fotografia na data de referência (fechamento ou instante selecionado).
- **Percentuais:** quociente de componentes consolidados do mesmo intervalo/universo; variação de taxas em pontos percentuais quando essa for a apresentação pretendida.
- **Períodos incompletos:** rótulos e comparação temporal alinhada quando possível.
- **Histórico parcial:** não bloquear os controles “Últimos 5 anos” e “Mesmo período do ano anterior”; exibir dados existentes e preservar a distinção entre desconhecido e zero (§12.7).

## 17.4. Casos-limite de classificação

Estas regras evitam que o agente decida sozinho casos ambíguos. **Adotada v3** significa regra definida na revisão v3, alterável pelo autor com registro na §21.2. **Decisão pendente** significa que o agente não deve implementar por suposição: deve parar e perguntar antes da fase indicada (§0.3).

| # | Caso | Regra | Obrigatório a partir de | Status |
|---|---|---|---|---|
| 1 | Compra no cartão após o fechamento | Pertence à fatura seguinte, definida pela data de fechamento do cartão. Competência econômica = data da compra; caixa = pagamento da fatura | Fase 1 | Adotada v3 |
| 2 | Pagamento parcial da fatura | Caixa = valor efetivamente pago na data. O saldo remanescente permanece como obrigação e é transportado para a fatura seguinte. Encargos lançados são juros/encargos (despesa financeira); compras não são repetidas | Fase 3 | Adotada v3 |
| 3 | Pagamento a maior ou crédito na fatura | Tratamento do excedente e do crédito | Fase 3 | Decisão pendente |
| 4 | Estorno de compra no cartão | Reduz a despesa econômica na competência do estorno, na categoria original, vinculado à compra original; não reabre o período da compra | Fase 3 | Adotada v3 |
| 5 | Estorno fora do cartão | Mesma regra do caso 4, aplicada ao lançamento original da conta | Fase 4 | Adotada v3 |
| 6 | Transferência entre contas próprias com datas diferentes de saída e entrada | O par deve ser vinculado; o saldo por conta respeita a data real de cada ponta; efeito zero em receitas e despesas. Par sem a outra ponta gera ocorrência no motor de qualidade | Fase 1 | Adotada v3 |
| 7 | Compra parcelada no cartão | Despesa econômica pelo valor total (sem juros) na data da compra; juros e encargos como despesa financeira separada; obrigação distribuída por fatura; caixa em cada pagamento | Fase 1 (regra geral) | Adotada v3 |
| 7a | Exceções de competência em compras parceladas | Quais compras parceladas têm competência diferente da data da compra | Fase 3 | Decisão pendente |
| 8 | Transação cancelada | Não entra em nenhum total realizado, previsto ou de caixa; permanece auditável | Fase 1 | Adotada v3 |
| 9 | Despesa a pagar (fora do cartão) já reconhecida em Competência e ainda não paga | Reconhecimento em Competência, vencimento e tratamento em Caixa | Fase 4 | Decisão pendente |
| 10 | Desembolso, juros e amortização de empréstimo | Conforme §12.3 e §17.1 | Fase 3 | Adotada (v2) |
| 11 | Reavaliação de ativo; reserva de emergência designada | Conforme §8.1 e §17.1; critério de ativos líquidos elegíveis e de designação da reserva | Fase 6 | Decisão pendente |

---

# 18. Camada analítica e contratos de consulta

## 18.1. Organização

- `AnalyticsRepository` fornece métricas tipadas independentemente do gráfico.
- SQL Views reúnem **relações semânticas canônicas e estáveis**, por exemplo classificação de eventos econômicos, composição contratual e vínculo de fatura.
- Consultas parametrizadas fazem filtros/granularidades por período, conta, categoria, estabelecimento, contrato e demais dimensões compatíveis.
- Não criar uma view física para cada gráfico ou combinação de filtros; nomes como `v_cashflow_monthly`, `v_expense_by_category` e `v_debt_schedule` são **exemplos a validar com o schema**.
- Métricas relacionadas utilizam os mesmos critérios de classificação, exclusão e reconhecimento; os sinais das operações são efeitos derivados do tipo e dos vínculos, e não simplesmente o sinal do valor persistido.

## 18.2. Estado e cache

```text
DashboardFilterState (estado da interface)
          |
          v
MetricFilterMapper (dimensões relevantes à métrica)
          |
          v
QueryKey imutável (ex.: CashFlowQuery, DebtBalanceQuery)
          |
          v
Riverpod family → AnalyticsRepository → consulta SQL
```

- Igualdade por valor e `hashCode` coerente para todas as chaves.
- Normalizar intervalos, fuso e semântica de datas, ids e coleções de ids.
- Isolar cache pelo `user_id` autenticado (chave obrigatória) e descartá-lo no logout ou na troca de usuário (§18.6).
- Distinguir cache em memória (Riverpod) de snapshots persistidos.
- Invalidar somente métricas/snapshots temporal e semanticamente afetados; suportar edição retroativa, estorno e exclusão.

## 18.3. Posições históricas e snapshots

- `asset_valuation`: **obrigatório**. Avaliação datada com fonte, data de referência e metadados disponíveis; não equivale a snapshot de saldo.
- Posições de contas e dívidas devem ser calculadas **diretamente** das transações e dos cronogramas canônicos, por consultas acumuladas indexadas.
- `account_balance_snapshot` e `debt_balance_snapshot` são **opcionais** e só devem ser implementados se a medição indicar necessidade. Critério (parâmetros iniciais, ajustáveis): em volume de referência de 50.000 transações por usuário, a consulta da série mensal de posição dos últimos 24 meses excede 500 ms no percentil 95. A medição deve constar no relatório da Fase 6.
- Se implementados: são projeções derivadas e reconstruíveis, nunca fonte de verdade; devem ser gerados de forma idempotente, com invalidação retroativa, e nunca servir posição sabidamente inválida; registrar versão ou estado da projeção quando necessário.

## 18.4. Componentes de apresentação

- Utilizar `fl_chart` atrás de adaptadores próprios: `FinancialLineChart`, `FinancialBarChart`, `FinancialCompositionChart`.
- Definir tokens semânticos, acessibilidade, tooltip, legenda, série selecionada e drill-down na camada de componentes.
- Troca da biblioteca de gráfico não altera agregações financeiras nem objetos persistidos.
- Heatmap/treemap podem empregar componentes Flutter próprios e renderizadores especializados quando se justificar.

## 18.5. Dimensão de calendário

- `calendar_dim` (nome conceitual): uma linha por data, com no mínimo data, início da semana (segunda-feira), ano-semana e número da semana (ISO-8601), mês, trimestre, ano e indicadores de último dia de semana, mês, trimestre e ano.
- Todo agrupamento temporal (dia, semana, mês, trimestre, ano), o preenchimento de períodos sem lançamentos e a seleção de fechamentos devem usar `calendar_dim` ou uma **única função central de chaves de bucket**. Views e consultas não devem usar funções de data específicas de dialeto (SQLite ou PostgreSQL) para agrupar.
- Faixa de datas: do menor `tracking_start_date` (ou primeiro lançamento) até o maior horizonte de projeção (§6.6), com rotina de extensão.
- Datas de calendário devem ser normalizadas (§18.2) antes de consultar a dimensão.
- **Testes obrigatórios:** semana na virada do ano (por exemplo 29/12 a 04/01, com ano-semana correto), fim de trimestre, ano bissexto e preenchimento de lacunas.

## 18.6. Isolamento estrutural por usuário

- Se o banco for PostgreSQL: Row Level Security habilitado em todas as tabelas com `user_id`.
- Em qualquer banco: o `AnalyticsRepository` recebe o usuário autenticado **na construção**; nenhum método público aceita `user_id` como parâmetro; chaves de consulta e de cache incluem `user_id`; o cache é descartado no logout ou na troca de usuário.
- Views canônicas devem expor `user_id` e ser sempre consultadas com o filtro de usuário.
- **Teste de contrato:** toda consulta, view e exportação é executada com dois usuários com dados sobrepostos (mesmas datas, categorias e valores), sem vazamento entre eles. Obrigatório a partir da Fase 1; cobre o CSV a partir da Fase 4.

---

# 19. Qualidade de dados, reconciliação e testes

## 19.1. Motor de qualidade

- Executar validações de integridade referencial, categorização, datas, valores, faturas, vínculos de contratos, cronogramas e produtos (na fase correspondente).
- Produzir ocorrências rastreáveis, com tipo, gravidade, entidade afetada, período, evidência e estado de resolução.
- Exibir central de pendências com links para corrigir os registros de origem.
- Sinalizar confiabilidade de métricas quando a incompletude conhecida afetar a interpretação; não fingir resultados completos.
- A marcação de outliers é **estatística e automática**, não deve exigir classificação manual e não deve subtrair valores reais dos totais canônicos.
- O usuário pode sobrepor a marcação automática por transação (override booleano: atípica ou não atípica). O override é opcional, prevalece sobre o automático e não altera totais.
- O detector deve exigir amostra mínima por categoria (parâmetro inicial: 6 observações) e não deve marcar como atípicas despesas de recorrência anual conhecida (por exemplo IPVA, IPTU, seguro) quando houver ocorrência equivalente no ano anterior.

## 19.2. Contratos de reconciliação

- Soma por categoria (inclusive “sem categoria”) = total canônico da mesma métrica e filtro.
- Transferência própria pareada = efeito líquido zero no consolidado completo das contas envolvidas.
- Cada compra no cartão pode produzir despesa econômica e obrigação, mas pagamento da fatura não duplica a compra como despesa econômica.
- Para contratos, valor de prestação = amortização + juros + encargos aplicáveis, com tratamento documentado de estorno, desconto e pagamento parcial.
- Fechamento da fatura reconcilia saldo anterior + lançamentos/encargos − créditos − pagamentos = saldo devido, respeitando a convenção de sinais documentada e evitando usar pagamento fora do recorte.
- Se existirem snapshots (§18.3): posição materializada = posição reconstruída a partir das fontes, nos mesmos filtros e datas.
- Rateios e parcelas monetárias reconciliam exatamente em centavos.
- KPIs de natureza diferente (posição e fluxo) **não** são reconciliados por somas indevidas.
- Cobertura: nenhum intervalo anterior a `tracking_start_date` é somado como zero; os estados zero confirmado, sem informação e parcial reconciliam com a §12.7.

## 19.3. Estratégia de testes

- Unitários: reconhecimento de eventos, cálculos, arredondamentos, taxas e repartição.
- Integração: SQL/views, relações, filtros, multiusuário (contrato com dois usuários, §18.6), mutações, `calendar_dim` (§18.5) e cobertura (§12.7).
- Contratos: equivalência de totais entre módulos, integridade de dívida e fatura, ausência de duplicidade.
- Regressão: alterações retroativas em snapshots (quando existirem) e cache, relatórios, comparações com dados ausentes e denominadores zero.
- UI/acessibilidade: navegação por teclado, contraste, legendas, tooltips, seletores, estados e layouts responsivos.

---

# 20. Regras de disponibilidade e funcionalidade

| Recurso | Política aprovada |
|---|---|
| Seis abas | Arquitetura final; disponibilizar apenas páginas funcionais |
| Fluxo de Caixa e Despesas | Separadas, compartilhando infraestrutura |
| Consumo e Preços | Adiada integralmente até existir normalização robusta de produto, preço e unidade |
| Heatmap de despesas | Pós-MVP, sem afetar o armazenamento das transações diárias |
| Composição absoluta/100% | Um único componente, absoluto por padrão |
| Granularidade trimestral | Suportada na consulta para todos os gráficos temporais compatíveis; exposta no seletor apenas em Fluxo de Caixa, Despesas e Dívidas e Cartões |
| Últimos cinco anos | Opção sempre visível; cobertura informada por rótulo “dados desde”, sem bloqueio |
| Mesmo período do ano anterior | Sempre selecionável; estados indisponível e parcial conforme §4.3 e §12.7 |
| Cobertura de dados | `tracking_start_date` por conta, cartão e contrato; distingue zero confirmado, sem informação e parcial |
| Snapshots de saldo e dívida | Opcionais; só mediante medição (§18.3). `asset_valuation` obrigatório |
| Projeção de saldo | Mínima de 30 dias na Fase 4; motor completo na Fase 5 |
| Origem de juros e amortização | `informado` ou `calculado`; calculado exibido como estimado |
| Outliers | Marcação estatística automática, com override opcional por transação |
| Preferências persistentes | Preferências básicas nas fases iniciais e intermediárias; personalização completa depois |
| Exportação CSV | Entra quando as consultas estiverem estáveis (Fase 4); PDF, XLSX e imagens na Fase 7 |
| Cenários básicos de renda variável | Parte da implementação progressiva de projeções |
| Simulações personalizadas persistidas | Fase posterior |
| Multiusuário | Isolamento estrutural por `user_id` (§18.6); sem workspaces ou famílias no MVP |

---

# 21. Matriz de decisões aprovadas (rastreabilidade)

Esta seção é o único lugar onde as decisões são referenciadas por identificador. Em caso de conflito, a §21.2 prevalece sobre a §21.1.

## 21.1. Decisões da v2.0

| Item | Decisão final | Incorporação |
|---|---|---|
| 1.1 | C — seis abas finais e publicação incremental | §2, §15, §20 |
| 1.2 | B — aba Consumo e Preços após normalização | §2, §10, §15, §20 |
| 1.3 | C — transações + avaliações datadas + snapshots derivados | §8, §18 |
| 1.4 | C — motor de projeções independente e incremental | §6.6, §12.5, §15 |
| 1.5 | C — classificação e deduplicação canônicas | §12, §17, §18 |
| 2.1 | C — despesa econômica separada de desembolso | §12, §17 |
| 2.2 | C — juros/encargos como custo financeiro separado de consumo | §9, §12, §17 |
| 2.3 | C — múltiplas datas para cartão e fatura | §9, §12 |
| 2.4 | C — compra parcelada multidimensional | §12, §17 |
| 2.5 | C — fontes de renda, recorrência, variabilidade e referência | §6, §9.5 |
| 2.6 | C — regras de alertas e ocorrências separadas | §5.6 |
| 2.7 | C — centavos, arredondamentos determinísticos e reconciliação | §14, §17 |
| 3.1 | C — distinguir KPIs de posição e fluxo | §5.2 |
| 3.2 | C — filtros globais, avançados e locais | §4 |
| 3.3 | C — contratos de compatibilidade por métrica | §4, §17 |
| 3.4 | C — heatmap semanal × dia, pós-MVP | §7.7, §15 |
| 3.5 | C — primitivas e métricas reutilizadas | §2, §13, §18 |
| 3.6 | C — linhas adaptativas e seleção de séries | §7.3 |
| 3.7 | A — isolamento por usuário, sem workspaces/famílias | §14, §18, §20 |
| 4.1 | C — taxas de resultado econômico e superávit de caixa | §5.2 |
| 4.2 | C — reserva multidimensional e horizonte selecionável | §5.2, §8 |
| 4.3 | B — outliers automáticos sem excluir do realizado | §19 |
| 4.4 | C — volatilidade de renda e cenários com backtest | §6, §15 |
| 4.5 | C — custo financeiro multidimensional por contrato | §9 |
| 4.6 | C — motor de qualidade, pendências e confiabilidade | §12, §19 |
| 5.1 | Resolvido por 1.2=B | §10, §20 |
| 5.2 | Resolvido por 3.4=C | §7.7, §20 |
| 5.3 | C — composição absoluta/100% no mesmo gráfico | §7.4 |
| 5.4 | B — trimestre em gráficos compatíveis | §4.2, §20 |
| 5.5 | B — últimos cinco anos sempre disponível | §4.1, §20 |
| 5.6 | B — comparação anual sempre disponível | §4.3, §20 |
| 5.7 | C — preferências básicas/CSV antes; avançados depois | §15, §20 |
| 6.1 | C — manter seis abas com infraestrutura compartilhada | §2 |
| 6.2 | C — roadmap de fases 0–7 em entregas verticais | §15 |
| 7.1 | C — views canônicas + queries dinâmicas + repository | §13, §18 |
| 7.2 | C — chaves tipadas/imutáveis e invalidação direcionada | §4, §18 |
| 7.3 | C — snapshots incrementais e reconstruíveis | §8, §18 |
| 7.4 | Resolvido por decisões anteriores (2.7, 4.6 etc.) | §14, §19 |
| 7.5 | C — `fl_chart` com componentes próprios | §3, §18 |
| 7.6 | C — taxas de origem exatas; índices derivados recalculados | §17 |
| 7.7 | Resolvido por 1.5=C e 7.1=C | §12, §18 |

## 21.2. Decisões da revisão v3

| ID | Decisão | Relação com a v2 | Incorporação |
|---|---|---|---|
| V3-1 | `tracking_start_date` por conta, cartão e contrato; seletores continuam sempre disponíveis, com rótulo informativo | Refina 5.5, 5.6 e o critério de zero × sem informação | §4.1, §4.3, §11.4, §12.7, §19.2 |
| V3-2 | Fase 0 reduzida ao que a Fase 1 consome; empréstimo, estorno e reserva vão para as fases que os usam | Altera 6.2 (conteúdo da Fase 0) | §15 |
| V3-3 | `calendar_dim` (ou fonte única de chaves de bucket) em vez de funções de data por dialeto | Refina 5.4 e 7.1 | §4.2, §13.3, §18.5 |
| V3-4 | Snapshots de saldo e dívida opcionais, só após medição; `asset_valuation` obrigatório | Altera 7.3 e 1.3 (snapshots deixam de ser entrega obrigatória) | §8.1, §18.3, §15 |
| V3-5 | Projeção determinística mínima de 30 dias na Fase 4; motor completo na Fase 5 | Altera o cronograma de 1.4 | §5.6, §6.6, §15 |
| V3-6 | `origem` (`informado` ou `calculado`) em parcelas e componentes de dívida; calculado exibido como estimado | Refina 2.2 e 4.5 | §9.3, §12.3, §15 |
| V3-7 | Override opcional de atipicidade por transação; amostra mínima e recorrência anual no detector | Refina 4.3 | §19.1, §15 |
| V3-8 | Isolamento por `user_id` estrutural (RLS se PostgreSQL, repositório com usuário na construção, cache com `user_id`, teste com dois usuários) | Refina 3.7 | §14, §18.2, §18.6 |
| V3-9 | Trimestre suportado na consulta e exposto apenas em Fluxo de Caixa, Despesas e Dívidas e Cartões | Altera 5.4 | §4.2, §16, §20 |
| V3-10 | §7.4 renomeada para “Composição das despesas por categoria”; KPI 4 mostra a taxa do regime ativo; tabela da §16 revisada | Corrige 5.3 e 4.1 | §5.2, §6.1, §7.4, §16 |
| V3-11 | Identificadores de decisão removidos do corpo; rastreabilidade somente nesta seção | — | Todo o documento |
| V3-12 | Requisitos para implementação por agente de IA: convenção normativa, protocolo por fase, schema e estruturas autorizadas, fora de escopo, casos-limite e mapa de entrega | — | §0, §15, §17.4 |

---

# 22. Controle documental e pontos de integração

1. **Conteúdo preservado:** objetivos, seis abas, seções de gráficos e seus períodos iniciais, listas de componentes, layouts, filtros originais, interações, drill-down, regras de integridade e requisitos funcionais originais, salvo alterações aprovadas nas §21.1 e §21.2.
2. **Tabela da §16:** revisada na v3 contra a §4.5 e as §5 a §10. A observação da v2 sobre reconstituição de linhas truncadas deixa de se aplicar.
3. **Nomes de tabelas e campos:** referências conceituais. Verificar o schema real do `fin_control_web_app` antes de migrations e implementação (§0.3). Não criar estruturas não verificadas, exceto as autorizadas na §0.3.
4. **Decisões pendentes (o agente não deve decidir por suposição):**
   - pagamento a maior ou crédito na fatura (§17.4 caso 3), antes da Fase 3;
   - exceções de competência em compras parceladas (§17.4 caso 7a), antes da Fase 3;
   - despesa a pagar fora do cartão reconhecida em Competência e ainda não paga (§17.4 caso 9), antes da Fase 4;
   - critério de ativos líquidos elegíveis e de designação da reserva de emergência (§17.4 caso 11), antes da Fase 6.
5. **Parâmetros iniciais ajustáveis:** volume de referência de 50.000 transações por usuário e limite de 500 ms no percentil 95 para snapshots (§18.3); amostra mínima de 6 observações por categoria para outliers (§19.1); data de início de acompanhamento inferida pelo primeiro lançamento (§12.7).
6. **Regras adotadas na revisão v3** (§17.4, status “Adotada v3”) podem ser alteradas pelo autor, com registro na §21.2.
7. **Hierarquia de interpretação:** conforme §0.1. Decisões explicitamente aprovadas prevalecem sobre trechos originais divergentes; requisitos originais sem conflito permanecem em vigor.
