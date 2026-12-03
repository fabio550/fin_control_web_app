# OCR local do Fin Control

Stack: Flutter + API Python/FastAPI + Poppler + Tesseract (`por+eng`).
O OCR é local. A DeepSeek complementa os lançamentos com descrição limpa, pessoa ou estabelecimento,
forma da transação, produto, categoria e subcategoria. Os dados financeiros são gravados em SQLite local,
e a confirmação da importação continua manual.

## Preparação (Linux)

Instale Poppler e Tesseract com os idiomas português e inglês:

```bash
sudo apt install poppler-utils tesseract-ocr tesseract-ocr-por tesseract-ocr-eng
uv sync --project backend
```

Nesta máquina, os modelos já foram baixados para `backend/.tessdata/`
(ignorados pelo Git). A API usa esse diretório automaticamente quando presente.
Também é possível definir `TESSDATA_PREFIX` apontando para seus modelos.

## Executar

Na raiz do projeto, inicie os dois serviços com um único comando:

```bash
./flutter run -d chrome
```

O iniciador aguarda a API responder na porta 8000 antes de abrir o Flutter.
Ao encerrar a execução, encerra também a API que iniciou. Uma API já ativa é
reutilizada e permanece em execução.

Para iniciar somente a API, na pasta `backend`:

```bash
uv run uvicorn app.main:app --host 127.0.0.1 --port 8000
```

O frontend usa `http://127.0.0.1:8000` por padrão. Para mudar:
`./flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000`.

## Como funciona

- PDF digital: extração de texto por página com `pdftotext -layout`.
- PDF com página digitalizada: renderização limitada a 2400 pixels e OCR.
- Foto JPG/PNG: OCR com Tesseract em português/inglês.
- CSV e OFX: o navegador envia os bytes ao mesmo endpoint local usado por PDF.
  O backend lê UTF-8 ou Windows-1252, aceita cabeçalhos brasileiros e valores
  em colunas de débito/crédito, preserva o FITID do OFX e identifica parcelas
  explícitas (por exemplo, `03/12`).
- Faturas PDF: linhas `DD/MM` recebem o ano quando o vencimento ou a referência
  da fatura o informa; datas sem referência segura ficam para revisão manual.
- Reconhecimento de lançamentos por padrões de layout, sem IA. Inclui datas
  por grupo (como o extrato fornecido), linhas com data numérica completa e
  sinais de débito/crédito explícitos ou operações conhecidas.
- Notas: tenta reconhecer total explicitamente rotulado e data. Totais
  conflitantes não são adivinhados. Itens ainda exigem cadastro/conferência
  separados.
- Retorna candidatos, avisos, hash SHA-256 e texto extraído para revisão.
- A tela permite corrigir descrição, data, valor e tipo antes de salvar,
  escolher categoria/subcategoria e adicionar lançamentos manualmente quando
  o layout não for reconhecido.

Limites: 20 MB, 30 páginas, 250 mil caracteres. Arquivos são processados em
diretório temporário removido ao terminar; o texto das linhas é enviado à DeepSeek quando configurada. O texto
extraído retorna apenas ao navegador local. Nenhuma transação é gravada pelo
endpoint; a confirmação continua explícita na interface.

Esta API é de desenvolvimento, escuta somente em loopback e aceita origens
locais do Flutter. Uma implantação pública exige autenticação, configuração
explícita de origem e integração com o repositório de dados.

## Testes

```bash
cd backend
uv run python -m unittest discover -s tests -v
```

Na raiz:

```bash
flutter test
flutter test --platform chrome test/web/file_selection_test.dart
flutter analyze
```

## DeepSeek: análise e memória de referência

Configure `DEEPSEEK_API_KEY` em `backend/.env`, ignorado pelo Git.
`DEEPSEEK_MODEL` é opcional (padrão: `deepseek-flash`). Reinicie `./flutter run`
após alterações no `.env`. A chave permanece somente no backend.

- `app/prompts/import_analysis.txt`: prompt versionado, regras de descrição,
  pessoa ou estabelecimento, pagamento, produto e classificação.
- `app/analysis_rules.py`: normalização, extração de texto entre aspas e
  remoção de prefixos bancários. IDs de categorias e natureza são validados
  em `app/enrichment.py` antes de devolver sugestões.
- `app/knowledge.py`: catálogo local de pessoas e estabelecimentos, aliases e exemplos confirmados,
  persistidos em `backend/.data/import_knowledge.sqlite3` (ignorado pelo Git).

`POST /transactions/enrich` recebe linhas, catálogo de categorias e pessoas ou estabelecimentos da
sessão. Antes de consultar a DeepSeek, combina esses dados com pessoas, estabelecimentos e aliases
salvos no backend e até 40 exemplos recentes confirmados. Usa lotes de 25 linhas
com JSON validado, sem alterar data, valor ou natureza. Retorna categoria/subcategoria
por um único ID da subcategoria, cujo pai representa a categoria principal.
O prompt orienta inferências apenas com evidência e deixa campos desconhecidos vazios.

A importação consulta primeiro exemplos já confirmados, depois aplica regras locais
conservadoras para casos explícitos (Pix, cartão, Uber, 99, academia, tributos,
contas de consumo e alguns serviços). Lançamentos ainda sem categoria ou pessoa/
estabelecimento identificado seguem para a DeepSeek. Se a chamada falhar ou não
houver chave, as sugestões locais permanecem disponíveis para revisão. Um
destinatário de Pix conhecido, sozinho, não define a categoria da transferência.

Durante a importação, o backend consulta a BrasilAPI somente para um CNPJ válido e
explícito no lançamento (ou o único CNPJ de uma nota fiscal). Suporta CNPJ
numérico e alfanumérico. Envia à BrasilAPI apenas o identificador, limita as
consultas por lote e mantém um cache temporário. Nome fantasia ou razão social
vira sugestão de estabelecimento; a atividade econômica pode orientar a IA,
mas não define automaticamente a categoria da compra. Confirmações anteriores
têm prioridade e continuam disponíveis se a consulta falhar.

A descrição exibida usa o conteúdo entre aspas quando presente; prefixos como
“Compra no débito” e “Pix enviado” saem da descrição. A descrição de origem fica
preservada em `source_description` para auditoria e deduplicação.
O nome da pessoa ou estabelecimento usa capitalização natural. Para estabelecimentos, são removidos endereço e identificador da filial.
Exemplo: `OXXO RUA TAL` vira `Oxxo`; a variante original pode entrar como alias.

Ao confirmar a importação, o app cadastra/reutiliza a pessoa ou estabelecimento em Pessoas e estabelecimentos,
vincula `counterparty_id` à transação e envia somente os dados revisados para
`POST /knowledge/confirm`. O backend salva exemplos e a categoria habitual da
pessoa ou estabelecimento como referência para as próximas análises. `GET /knowledge/counterparties`
restaura o catálogo na abertura do app. É memória de contexto, sem treinamento
dos pesos do modelo. Movimentações e demais cadastros ficam no banco financeiro local
`finance.sqlite3`; a base de referências permanece separada.

Sem chave, saldo, conexão ou resposta válida, a importação mantém as sugestões
locais e a revisão manual.
Se o salvamento das referências falhar, o usuário recebe um aviso; a importação
já gravada no banco é preservada. Nenhuma nova chamada de IA ocorre ao editar
ou confirmar. Não são salvos exemplos de linhas rejeitadas, inválidas ou duplicadas.
Integração JSON: https://api-docs.deepseek.com/guides/json_mode/.

## Persistência financeira

`app/database.py` usa SQLite em `.data/finance.sqlite3`, com journal WAL e
transações atômicas. O banco guarda registros identificados por módulo e ID,
com os campos definidos nos metadados do app, além da sequência de IDs e revisão.

- `GET /finance/state`: carrega os registros persistidos e a revisão atual.
- `PUT /finance/state`: grava o estado modificado em uma única transação.
  Aceita apenas módulos do DBML, IDs válidos e sem duplicatas no mesmo módulo.
  Revisão desatualizada retorna 409, sem sobrescrever o banco.

A interface carrega o banco antes de permitir edição. Categorias padrão são
inseridas apenas quando o banco ainda não foi inicializado; um banco vazio
intencionalmente não é repovoado. A primeira ativação por hot reload migra a
sessão aberta antes de qualquer reinício. As filas de gravação preservam a
ordem das alterações; falhas são mostradas na interface e permitem nova tentativa.

Os arquivos SQLite, WAL e SHM permanecem em `.data/`, fora do Git. O backend é
local e de um usuário; autenticação e banco multiusuário são etapas distintas.

### Migração para pessoas e estabelecimentos

O esquema usa `counterparties`, `counterparty_aliases` e os campos
`counterparty_id`, `counterparty_name` e `counterparty_alias`. Ao abrir os bancos,
o backend migra os nomes anteriores em uma transação, preservando IDs, vínculos,
aliases e exemplos confirmados. Antes da migração, salva uma cópia de cada SQLite
em `.data/*.before-counterparties.bak`. Reinicie o backend e o Flutter juntos
para usar o novo contrato da API (`/knowledge/counterparties`).

Ao renomear uma pessoa ou estabelecimento, o nome anterior é preservado como
alias vinculado ao mesmo ID. O catálogo consultado antes da análise prioriza os
cadastros financeiros atuais sobre a memória de importações anteriores. Os aliases
identificam a pessoa ou estabelecimento; não fixam a categoria de todo Pix.
