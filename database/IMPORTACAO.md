# Cadastros e importação de documentos

A interface principal organiza movimentações, contas/cartões, faturas,
orçamentos, recorrências, empréstimos e cadastros auxiliares. As tabelas
são um inspetor de desenvolvimento, acessível somente com `kDebugMode`.
Todas as telas compartilham os dados persistidos no SQLite local do backend.

## Fluxo implementado

1. Escolher extrato bancário, fatura ou nota fiscal.
2. Selecionar a conta e, para compras de cartão, a fatura de destino.
3. Selecionar PDF, foto JPG/PNG, OFX ou CSV.
4. Ler texto digital ou aplicar OCR local. OFX/CSV são lidos no navegador.
5. Solicitar à DeepSeek descrição limpa, pessoa ou estabelecimento, forma da transação, produto,
   categoria e subcategoria. Conferir e corrigir todos os campos. A chave e
   os prompts ficam no backend; a classificação usa o catálogo existente e
   referências confirmadas.
6. Confirmar os lançamentos selecionados no período exibido. A tabela permite
   filtrar por mês, semana (segunda a domingo), dia ou todos. Lançamentos de
   outros períodos continuam disponíveis para revisão e confirmação posteriores.

A implementação e a preparação do OCR estão em [backend/README.md](../backend/README.md).
PDFs digitais não passam por OCR quando a página já contém texto.
Layouts não reconhecidos continuam disponíveis como texto para revisão manual.

## Duplicatas e origem

Possíveis duplicatas são identificadas por conta + identificador externo;
sem identificador, por conta + data + valor + tipo + descrição normalizada.
A verificação considera os dados carregados do banco, incluindo os candidatos do arquivo.
Pode exigir revisão de compras legítimas com dados idênticos.

Documentos PDF/foto confirmados criam um lote em `import_batches` com hash
SHA-256, nome e origem, vinculado por `import_batch_id`. O texto da linha é
preservado em `raw_text_source`. OFX preserva FITID. Nenhum candidato é gravado
sem confirmação. Linhas inválidas e duplicadas não são gravadas.

## Limites de reconhecimento

OCR reconhece caracteres; o parser usa padrões conservadores de layout.
O parser não infere categorias; a DeepSeek sugere categoria e subcategoria
com base na evidência e nas referências confirmadas. Não concilia transferências
entre contas nem garante suporte a todos os layouts bancários. Corrija os dados na revisão.
Notas fiscais têm reconhecimento de total/data; um produto explicitamente
identificado pode ser sugerido pela DeepSeek. Vários itens ainda precisam de
conferência e cadastro separados; não se distribui o total automaticamente.

Na persistência definitiva, autenticação e `user_id`, restrições do DBML,
soft delete e deduplicação por usuário/arquivo devem ser aplicados no backend.
Notas detalhadas devem gerar `transaction_items` e validar a soma com o total.
Transferências precisam de duas movimentações atômicas com `transfer_group_id`.

## Categorias padrão

O catálogo em `lib/domain/default_categories.dart` contém 12 categorias e 36
subcategorias, com as chaves fornecidas. Subchaves são identificadas pelo pai
(ex.: `subscriptions.services` e `freelance.services`). O armazenamento usa IDs
numéricos e `parent_id`, conforme o DBML; o catálogo não altera o schema.
As oito primeiras categorias são despesas e as quatro últimas são receitas.
A primeira inicialização do banco insere o catálogo. O CRUD permite categorias
adicionais, edição e exclusão (quando não houver vínculos), preservando as
personalizações e exclusões nos próximos carregamentos.

## Referências para próximas análises

Confirmações registram a pessoa ou estabelecimento em Pessoas e estabelecimentos e preservam aliases de filiais.
A transação guarda `counterparty_id` e `source_description`; a descrição limpa pode
ser alterada sem mudar a identidade original usada na deduplicação. A memória
SQLite local do backend conserva pessoas e estabelecimentos, aliases, categoria habitual e exemplos
revisados entre execuções. Isso abastece o contexto das próximas chamadas da
DeepSeek, sem treinamento do modelo e separadamente da base financeira SQLite já implementada.
