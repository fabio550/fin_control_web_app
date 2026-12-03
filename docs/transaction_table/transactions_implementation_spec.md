---
title: "Transactions — especificação de implementação"
project: "fabio550/fin_control_web_app"
module: "Transactions"
language: "pt-BR"
version: "1.0"
status: "pronto para implementação"
priority: "O design system existente no repositório prevalece sobre cores, bordas e ícones da imagem de referência."
---

# Implementação da tabela de movimentações (`Transactions`)

## 0. Instruções para o agente

**Objetivo:** implementar/refatorar a listagem de movimentações financeiras em Flutter Web, com edição inline, seleção múltipla, pesquisa e ordenação, respeitando os requisitos deste documento e a imagem de referência fornecida pelo usuário.

**IMPORTANTE — FIDELIDADE AO DESIGN DO SITE:**
- Analise PRIMEIRO o tema e os componentes já existentes no projeto.
- **Preserve e reutilize o estilo visual atual do site** para **cores, ícones, bordas, espessura das bordas, raios de arredondamento, sombras, tipografia, espaçamentos, tamanhos e estados hover/focus/disabled**.
- Não introduza um tema paralelo, nem use valores de cores, `BorderRadius`, `BoxDecoration` ou bibliotecas de ícones arbitrários apenas porque aparecem neste documento ou na imagem.
- A imagem é referência de **estrutura, posição das colunas, densidade e interações**, e não autorização para substituir o design system existente.
- As cores semânticas descritas aqui (verde/receita, vermelho/despesa, azul/transferência, âmbar/pendente) devem ser obtidas de **tokens/estilos semânticos existentes** ou mapeadas de maneira consistente ao tema atual. Não copiar literalmente cores da captura.
- Se os componentes necessários não existirem, construa a menor extensão coerente com os componentes do projeto; documente essa extensão.

**Escopo:** apenas o módulo de movimentações e a infraestrutura compartilhada estritamente necessária. Não remodelar outros módulos, não adicionar funcionalidades não especificadas.

**Antes de escrever código:**
1. Inspecione o estado atual do repositório e a implementação real de `Transactions`.
2. Verifique `lib/domain/finance_module.dart`, `lib/presentation/widgets/finance_table.dart`, `lib/presentation/widgets/finance_entry_dialog.dart`, `lib/presentation/pages/finance_module_page.dart` e os arquivos de tema/navegação pertinentes (se existirem).
3. Identifique como `Accounts`, `Merchants`, `Categories`, `Subcategories` e a persistência são representados atualmente; não presuma que estejam implementados.
4. Reutilize a arquitetura existente. Não invente camadas ou APIs externas.
5. Se algum requisito depender de uma entidade, repositório ou serviço ainda ausente, sinalize claramente a dependência; implemente apenas o que for possível sem fingir persistência.

## 1. Layout e ordem exata das colunas [UI-01]

A tabela deve ter **exatamente a seguinte ordem** de colunas visíveis:

| # | Coluna | Representação em leitura | Representação em edição |
|---|---|---|---|
| 1 | Seleção | Checkbox | Checkbox, independente da edição |
| 2 | Data | `dd/MM/aa` | Date picker |
| 3 | Origem | Nome da conta | Seletor de `Accounts` |
| 4 | Destino | Nome de conta ou estabelecimento | Seletor dependente do tipo |
| 5 | Categoria | Nome | Dropdown |
| 6 | Subcategoria | Nome | Dropdown dependente de categoria |
| 7 | Tipo | **Somente ícone**, com tooltip | Seletor de Receita / Despesa / Transferência |
| 8 | Valor | `R$ 1.234,56`, à direita | Campo monetário válido para pt-BR |
| 9 | Situação | Indicador compacto | Dropdown Confirmada / Pendente |
| 10 | Observação | Texto | Campo de texto |
| 11 | Edição | **Somente ícone de lápis** | Ícones salvar (check) e cancelar (X) |

**Restrições:**
- Não escrever `Ações` no cabeçalho da última coluna: há somente uma ação habitual por linha.
- No cabeçalho da última coluna, utilizar **um ícone compacto coerente com a referência e com o sistema visual atual**; não adicionar texto.
- Não criar coluna de exclusão individual. Exclusão por seleção múltipla.
- Não inserir `Competência` na tabela principal; não remover o atributo do domínio caso ele já exista.
- Visual desktop compacto, sem botões grandes nas células.
- Rolagem horizontal quando necessária. Números e valores monetários não devem quebrar de linha.

## 2. Regras de negócio e de origem/destino [DOM-01]

| `transaction_type` | Origem | Destino | Semântica |
|---|---|---|---|
| Despesa | `Accounts` | `Merchants` | Saída de conta / despesa por cartão para contraparte externa |
| Receita | `Accounts` | `Accounts` | Crédito vindo de conta de origem (ex.: folha de pagamento) para conta de destino |
| Transferência | `Accounts` | `Accounts` | Movimento entre duas contas próprias |

**Regras obrigatórias:**
- `Accounts` contempla contas bancárias, cartões de crédito e contas do tipo **folha de pagamento**.
- Exemplo conceitual: **MPSP** é uma `Account` do tipo folha de pagamento; não é `Merchant`.
- Contas do tipo folha de pagamento **não entram no saldo patrimonial**. Isso **não** significa excluir as receitas originadas nelas dos relatórios de receitas.
- Transferências entre contas próprias **não contam como receita nem despesa** no consolidado; devem representar entrada/saída nas contas pertinentes sem dupla contagem patrimonial.
- O dropdown Destino deve listar **somente** os registros admissíveis para o Tipo selecionado.
- Origem deve usar `Accounts` nas três modalidades acima.
- Transferências não podem ter a mesma conta como origem e destino.
- Categoria e Subcategoria podem ficar vazias para transferências; não forçar categoria fictícia.
- Ao mudar Tipo, revalidar/limpar Origem, Destino e classificação que deixarem de ser válidos.
- Não inventar modelo de chaves polimórficas. Ajustar-se à estrutura real do projeto e manter integridade referencial.
- Ao afetar saldos de cartões, respeitar a diferença entre compra a crédito (obrigação) e saída imediata de conta bancária.

## 3. Representação visual [UI-02]

| Elemento | Comportamento semântico |
|---|---|
| Receita | Ícone seta para cima, tom semântico de sucesso/entrada do tema |
| Despesa | Ícone seta para baixo, tom semântico de saída/erro do tema |
| Transferência | Ícone de duas setas horizontais, tom semântico informativo/neutro do tema |
| Valor de receita | Cor semântica de receita |
| Valor de despesa | Cor semântica de despesa |
| Valor de transferência | Cor de texto neutra |
| Confirmada | Texto em indicador compacto verde, com fundo tonal discreto se compatível com design atual |
| Pendente | Texto em indicador compacto âmbar, com fundo tonal discreto se compatível com design atual |
| Linha selecionada | Realce discreto e distinto de modo de edição, conforme tema |
| Linha em edição | Realce mais perceptível e distinto da seleção, conforme tema |

- Não exibir letras `R`, `D`, `T` na coluna Tipo.
- Ícones centralizados, mesmo tamanho e tooltip acessível (`Receita`, `Despesa`, `Transferência`).
- Colunas textuais à esquerda, Valor à direita; Situação e ações compactas.
- Respeitar ícones, contornos e arredondamentos já adotados no site, **mesmo quando divergirem da captura**.

## 4. Edição inline [EDIT-01]

### Entrada em edição
- Clicar no lápis de uma linha coloca **somente aquela linha** em edição.
- A linha recebe destaque visual específico.
- Células editáveis usam o controle adequado ao dado.
- O lápis da linha é substituído por **Salvar** (check) e **Cancelar** (X), usando ícones do projeto.
- Somente **uma linha** pode estar em edição por vez.
- Alterações permanecem em estado temporário (*draft*), sem persistência antes de Salvar.

### Campos e dependências
- `Data`: date picker.
- `Origem`: selecionar Account válida.
- `Destino`: para Despesa, Merchant; para Receita/Transferência, Account.
- `Categoria`: dropdown com categorias válidas.
- `Subcategoria`: dropdown filtrado pela categoria selecionada.
- `Tipo`: seletor de três modalidades; atualizar opções dos outros seletores.
- `Valor`: entrada numérica com formatação pt-BR, valor interno tipado.
- `Situação`: clicar no valor enquanto a linha está em edição mostra dropdown **Confirmada / Pendente**.
- `Observação`: texto livre.
- Alterar Categoria deve limpar Subcategoria anterior se incompatível.

### Salvar / Cancelar
- **Salvar:** validar obrigatórios, combinações entre Tipo/Origem/Destino, categoria/subcategoria e Valor; persistir pelo mecanismo real do projeto; atualizar linha e sair da edição **somente após sucesso**.
- **Falha:** manter draft e edição; exibir feedback específico sem perder dados.
- **Cancelar:** descartar draft e restaurar integralmente a versão anterior.
- `Enter`: salvar, se o campo atual não tiver uma ação própria conflitante.
- `Esc`: cancelar.
- `Tab`: navegar entre elementos editáveis em ordem lógica.
- Interações com dropdowns, date pickers e composição de texto não devem disparar atalhos indevidamente.
- Não modificar silenciosamente campos financeiros relacionados por efeitos colaterais não solicitados.

## 5. Seleção e exclusão [SEL-01]

- Checkbox na primeira coluna de cada registro.
- Checkbox no cabeçalho seleciona/desmarca **somente os registros atualmente exibidos** (considerar filtro/página).
- Manter identidade da seleção pelo ID da movimentação, nunca pelo índice da linha.
- Seleção e edição são estados independentes.
- Com uma ou mais linhas selecionadas, exibir barra de seleção com **quantidade** e comando **Excluir selecionadas**.
- Antes de excluir, mostrar diálogo de confirmação com número de registros.
- Não excluir sem confirmação.
- Após exclusão efetiva, atualizar dados/seleção; em erro, mostrar feedback e preservar integridade.
- Não usar checkbox arredondado/radio no lugar de checkbox se o design system já tiver componente de seleção apropriado.

## 6. Pesquisa e ordenação [TABLE-01]

- Campo de pesquisa textual acima da tabela.
- Pesquisar, ignorando maiúsculas/minúsculas, por: Origem, Destino, Categoria, Subcategoria, Observação.
- Ordenar por Data, Valor, Categoria e Situação.
- Ordenação deve usar **valores tipados** (datas e números), não textos formatados.
- Pesquisa e ordenação devem coexistir.
- Ordenar não deve reordenar definitivamente o armazenamento.
- Preservar estados por ID após reordenação/filtro.
- Utilizar indicadores de ordenação e filtros coerentes com o estilo já existente.

## 7. Arquitetura e integridade [TECH-01]

- Não usar `List<List<String>>` como modelo definitivo de registros se for necessário editar/salvar dados tipados.
- Usar entidades e IDs estáveis; adaptar o widget existente ou criar implementação especializada para `Transactions` sem quebrar as outras telas.
- Valor monetário deve ter representação precisa (`int` em centavos ou decimal seguro), evitando `double` para a lógica financeira.
- Separar dados persistidos, estado temporário de edição, seleção e controles de consulta.
- Reutilizar componentes, formatadores, tokens, modelos e gerenciamento de estado existentes no repositório.
- Não instalar bibliotecas pesadas sem justificativa concreta.
- Respeitar comportamento financeiro de Receitas, Despesas e Transferências, inclusive saldo patrimonial sem contas de folha de pagamento.
- Se não houver backend/persistência funcional, **não afirmar que a edição está persistindo**; apresentar limitação e implementar a parte tecnicamente possível sem mocks disfarçados.

## 8. Critérios de aceite / testes [AC]

- [ ] `AC-01` Ordem e nomes de colunas conforme seção 1; última coluna **sem texto “Ações”**.
- [ ] `AC-02` Aparência integrada ao design system existente (cores, bordas, ícones, cantos, tipografia e espaçamento).
- [ ] `AC-03` Receita, Despesa e Transferência com ícones corretos e tooltips.
- [ ] `AC-04` Valores formatados em BRL, alinhados à direita e sem quebra de linha.
- [ ] `AC-05` Destino filtrado segundo tipo; MPSP tratado como Account de folha de pagamento.
- [ ] `AC-06` Transferência não é contabilizada como receita/despesa no consolidado.
- [ ] `AC-07` Edição inline isolada por linha, com check/X e draft revertível.
- [ ] `AC-08` Situação editável via dropdown Confirmada/Pendente; persiste somente ao salvar.
- [ ] `AC-09` Subcategoria depende da Categoria e combinações inválidas são impedidas.
- [ ] `AC-10` Atalhos Enter/Esc/Tab sem conflito com os controles.
- [ ] `AC-11` Seleção múltipla por ID e exclusão com confirmação.
- [ ] `AC-12` Pesquisa textual e ordenação tipada funcionam juntas.
- [ ] `AC-13` Layout compacto, responsivo e horizontalmente rolável quando necessário.
- [ ] `AC-14` Demais módulos permanecem funcionais.
- [ ] `AC-15` Análise estática e testes disponíveis executados; erros informados honestamente.

## 9. Entrega esperada [DELIVERY]

Ao concluir, informar:
1. Arquivos criados e alterados.
2. Funcionalidades implementadas e eventuais diferenças justificadas em relação a esta especificação.
3. Decisões sobre reutilização do design system (quais tokens/componentes/ícones foram usados).
4. Como testar os fluxos de edição, cancelamento, seleção, exclusão, pesquisa e transferência.
5. Testes executados, resultados e limitações reais.

**Não modificar a estética global do app; não executar redesenho de outros módulos.**
