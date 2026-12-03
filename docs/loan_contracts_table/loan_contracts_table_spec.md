# Especificação de implementação — Listagem de Empréstimos (`LoanContracts`)

> **Escopo:** exclusivamente a tabela de listagem dos contratos na página `LoanContracts` do projeto Flutter Web `fin_control_web_app`.
>
> **Referência:** imagem fornecida junto a esta especificação. Utilize-a para entender a organização e a densidade da tabela, não como um novo design system.
>
> **Importante:** o título informal “3.1. tabela movimentações” no material de origem refere-se, neste caso, à **tabela de empréstimos**. Implemente a listagem `LoanContracts`, não `Transactions`.

## 1. Objetivo e limites

- Exibir, em **uma linha por contrato**, as principais condições do empréstimo e seus indicadores de acompanhamento.
- Manter a tabela compacta, ordenável, responsiva com rolagem horizontal quando necessário e com acesso ao detalhamento por clique na linha.
- **Não** implementar edição inline nesta tabela.
- **Não** acrescentar coluna “Ações”, lápis ou botões de edição por linha.
- O botão **Editar** pertence ao **cabeçalho da página de detalhes** do contrato, acessada ao clicar na linha.
- Não implementar agora simulador de antecipação, registro de antecipações ou recriação do cronograma; apenas utilizar dados e cálculos existentes, quando disponíveis.
- Não modificar módulos não relacionados.

## 2. Regra prioritária de design visual (DESIGN-001)

**O design system atual do site prevalece sobre a estética da imagem.**

1. Inspecionar primeiro o tema Flutter e os componentes/estilos existentes.
2. Reutilizar as cores e tokens semânticos do site (inclusive sucesso/alerta), tipografia, tamanhos, ícones, espessura de borda, divisórias, raios de arredondamento, espaçamentos, hover e foco.
3. **Não copiar literalmente** as cores, ícones, bordas, fundos ou raio dos elementos da captura de tela quando forem incompatíveis com o site.
4. A imagem é referência para **colunas, ordem, hierarquia de informação, densidade e barra de progresso**.
5. Evitar cores hardcoded e introdução de uma biblioteca visual ou um tema novo apenas para esta tela.
6. Preservar acessibilidade: contrastes legíveis, indicadores não dependentes somente da cor, foco de teclado visível e feedback de interação.

## 3. Colunas da listagem (TABLE-001)

Exibir exatamente esta ordem por padrão:

| # | Cabeçalho | Conteúdo | Apresentação |
|---:|---|---|---|
| 1 | Nome | Nome de identificação do contrato | Texto em destaque; linha inteira clicável |
| 2 | Tipo | Modalidade: consignado, pessoal, financiamento de veículo etc. | Texto |
| 3 | Banco | Instituição credora | Texto |
| 4 | Contratação | Data de contratação | `dd/MM/aa` |
| 5 | Principal | Valor originalmente financiado | Moeda `R$ 1.234,56` |
| 6 | Juros a.m. | Taxa de juros mensal contratual | Percentual, ex.: `1,50%` |
| 7 | Prestação | Valor contratual de uma parcela | Moeda `R$ 1.234,56` |
| 8 | Prazo | Quantidade total de parcelas contratadas | Inteiro, ex.: `48` |
| 9 | Pagas | Quantidade paga, percentual e barra de progresso | Ver seção 4 |
| 10 | Total pago | Soma dos pagamentos efetivamente realizados | Moeda |
| 11 | Saldo estimado | Principal ainda não amortizado | Moeda |
| 12 | Restante nominal | Soma nominal das prestações futuras previstas | Moeda |
| 13 | Situação | Estado do contrato | Indicador discreto conforme tema |

Não acrescentar outra coluna sem necessidade aprovada. Os títulos e nomes devem seguir o idioma português brasileiro da interface.

### Dados de exemplo (somente referência visual)

| Nome | Tipo | Banco | Contratação | Principal | Juros a.m. | Prestação | Prazo | Pagas | Total pago | Saldo estimado | Restante nominal | Situação |
|---|---|---|---|---:|---:|---:|---:|---|---:|---:|---:|---|
| Consignado 01 | Consignado | Bradesco | 15/06/25 | R$ 45.000,00 | 1,65% | R$ 961,16 | 84 | 17/84 | R$ 16.339,72 | R$ 39.100,00 | R$ 64.397,72 | Ativo |
| Crédito pessoal | Pessoal | Banco Exemplo | 05/01/25 | R$ 12.000,00 | 2,30% | R$ 820,00 | 24 | 12/24 | R$ 9.840,00 | R$ 8.100,00 | R$ 9.840,00 | Ativo |
| HB20S | Financiamento Veículo | Stellantis | 10/03/26 | R$ 57.813,14 | 1,50% | R$ 1.700,00 | 48 | 8/48 | R$ 13.600,00 | R$ 49.200,00 | R$ 68.000,00 | Ativo |

**Atenção:** valores ilustrativos retirados da proposta visual; não presumir consistência matemática entre taxa, principal, parcela e saldo. Não substituir dados reais por esses exemplos nem considerá-los um cronograma bancário validado.

## 4. Célula Pagas — progresso (PROGRESS-001)

A coluna `Pagas` deve mostrar, **dentro de uma única célula**, três elementos:

1. Fração de parcelas quitadas, ex.: **`8/48`**.
2. Percentual correspondente, ex.: **`16,7%`**.
3. Barra horizontal proporcional ao percentual.

**Fórmula:** `progress = (paidInstallments / totalInstallments) * 100`, limitada ao intervalo `[0, 100]`; se `totalInstallments` for zero ou inválido, apresentar estado seguro (`—`) sem divisão por zero.

- `8 / 48 = 16,666...%`, portanto **16,7%**, não 25%.
- O percentual indica **parcelas integralmente pagas**, **não** percentual do principal amortizado.
- A barra deve ter comprimento proporcional ao valor e usar a cor de progresso apropriada do tema do site.
- Não apresentar barras ou percentuais fora dos limites.
- Evitar quebra de linha confusa e números espremidos; dimensionar a coluna `Pagas` para os três elementos.
- Usar um rótulo acessível, por exemplo: “8 de 48 parcelas pagas, 16,7%”.

## 5. Definições financeiras (FIN-001)

- **Principal:** valor originalmente financiado. Não confundir com saldo atual.
- **Total pago:** soma de pagamentos efetivamente registrados, não o número de parcelas multiplicado pela prestação se houver pagamentos parciais, adicionais ou divergências.
- **Saldo estimado:** principal remanescente conforme método de amortização/cronograma aplicável e pagamentos; **não** calcular por `principal - totalPago`.
- **Restante nominal:** soma das prestações futuras previstas, normalmente incluindo juros futuros. **Não** equivale ao saldo devedor nem à cotação de quitação antecipada.
- **Situação:** estado do contrato (ex.: Ativo, Atrasado, Quitado, Renegociado), utilizando os estados realmente suportados pelo projeto e sem inventar classificações persistidas.
- **Pagas:** contar parcelas **integralmente quitadas**; pagamentos parciais não contam como parcela paga integralmente.
- Quando um campo não tiver base confiável para cálculo, exibir um estado de ausência (`—` ou equivalente do design system) em vez de fabricar números.

## 6. Interações e navegação (NAV-001)

- **Toda a linha** é clicável e abre a página de detalhes do respectivo contrato, usando seu identificador estável.
- A interação deve funcionar com mouse e teclado (foco e ativação por Enter/Espaço conforme componente).
- O clique em controle de ordenação do cabeçalho não deve abrir a página de detalhes.
- **Nenhuma edição ocorre nesta listagem**: não implementar campos editáveis, checkboxes para seleção ou ícones de edição por linha.
- Na página individual, o cabeçalho exibe nome do contrato, identificação relevante, situação e **botão Editar**. A implementação profunda dessa página está fora do escopo desta especificação; se a rota ainda não existir, criar somente a navegação mínima compatível com o projeto, sem inventar o restante do detalhamento.

## 7. Ordenação e formatação (UX-001)

- Manter o controle discreto de ordenação nos cabeçalhos, semelhante ao apresentado na referência, mas seguindo os ícones do site.
- Ordenar por valores tipados, não por strings formatadas: datas cronologicamente, moedas numericamente, percentual numericamente, texto conforme locale apropriado.
- Exibir números monetários em `pt-BR`, com duas casas decimais e separadores de milhar.
- Evitar quebra de moeda em múltiplas linhas. Quando necessário, rolagem horizontal é preferível a colunas ilegíveis.
- Alinhar números e moedas consistentemente, idealmente à direita; textos à esquerda.
- Não representar valores financeiros internamente com strings formatadas ou `double` onde seja necessária precisão monetária.
- Em telas estreitas, preservar dados e permitir rolagem horizontal sem distorcer a tabela.

## 8. Arquitetura e implementação (TECH-001)

1. Inspecionar a estrutura atual do repositório, especialmente `lib/domain/finance_module.dart`, `lib/presentation/widgets/finance_table.dart` e `lib/presentation/pages/finance_module_page.dart`, além das rotas, tema e fontes de dados realmente presentes.
2. Identificar componentes reutilizáveis antes de criar widgets novos.
3. Preservar as funcionalidades existentes dos outros módulos. Se a tabela genérica não suportar progresso e navegação, utilizar uma especialização para `LoanContracts` sem alterar indevidamente `Transactions`.
4. Obter indicadores de dados tipados ou serviços existentes. Se ainda não existir cálculo confiável, registrar claramente essa limitação e apresentar placeholder, sem persistir dados simulados.
5. Evitar dependências externas quando recursos nativos do Flutter forem suficientes.
6. Preservar consistência da navegação ao retornar da página de detalhes (por exemplo, ordenação e posição de rolagem quando viável).
7. Não implementar antecipações, amortização extraordinária ou cálculos bancários novos nesta tarefa.

## 9. Critérios de aceite verificáveis (AC)

- [ ] **AC-01:** a tabela apresenta as 13 colunas na ordem especificada, sem coluna “Ações”.
- [ ] **AC-02:** uma linha representa um único contrato; dados não se misturam entre contratos.
- [ ] **AC-03:** a coluna `Pagas` exibe fração, percentual correto e barra proporcional na mesma célula.
- [ ] **AC-04:** o percentual é calculado a partir de parcelas integralmente pagas, e não a partir do principal amortizado.
- [ ] **AC-05:** Principal, Total pago, Saldo estimado e Restante nominal permanecem semanticamente distintos.
- [ ] **AC-06:** clicar em qualquer área apropriada da linha abre o detalhamento do contrato correto.
- [ ] **AC-07:** não existe edição inline nem ícone de lápis na listagem; Editar pertence ao cabeçalho do detalhamento.
- [ ] **AC-08:** ordenação usa dados tipados e não dispara navegação acidental.
- [ ] **AC-09:** moedas, datas e percentuais seguem `pt-BR`; valores permanecem legíveis em desktop.
- [ ] **AC-10:** o estilo usa **cores, ícones, bordas, raios, tipografia e estados visuais do site**, mesmo quando diferem da imagem.
- [ ] **AC-11:** não são introduzidos erros na análise estática/testes existentes.
- [ ] **AC-12:** os módulos não relacionados permanecem funcionais.

## 10. Instrução ao agente de programação

Analise primeiro o código e o design system atuais. Implemente **somente** a tabela principal `LoanContracts` e a navegação necessária para abrir o detalhamento, seguindo a referência visual quanto ao conteúdo e à organização, mas **respeitando integralmente o design atual do site** no que diz respeito a cores, ícones, bordas, raios, tipografia e espaçamento. Não copie automaticamente a aparência da captura. Não acrescente edição inline, seleção, exclusão em lote ou simulador nesta etapa. Ao final, liste arquivos alterados, decisões técnicas, testes executados e eventuais limitações.
