# Fin Control

Aplicativo Flutter para movimentações, contas e cartões, faturas, orçamentos,
recorrências, categorias, pessoas e estabelecimentos e importação de documentos.

## Executar

```sh
flutter pub get
uv sync --project backend
./flutter run -d chrome
```

O iniciador sobe o backend local na porta 8000 e depois abre o Chromium.
Configure a DeepSeek em `backend/.env`; a chave nunca é enviada ao frontend.
As instruções de OCR e IA estão em [backend/README.md](backend/README.md).

## Banco local

Cadastros e movimentações são gravados automaticamente no SQLite
`backend/.data/finance.sqlite3` e restaurados ao abrir ou recarregar o app.
Os padrões de categorias são inseridos somente na criação do banco. Exclusões
e personalizações persistem entre execuções. O frontend mantém um cache para
exibição; a fonte persistente é o banco no backend.

Uma gravação inclui todas as alterações relacionadas em uma transação e usa
revisão para impedir que uma aba sobrescreva alterações de outra. Falhas de
carregamento bloqueiam o uso até reconectar; falhas de gravação mostram uma
mensagem com a opção de tentar novamente. O banco e seus arquivos WAL ficam
em `.data/`, ignorado pelo Git, assim como `.env`.

A memória de referência da DeepSeek permanece em
`backend/.data/import_knowledge.sqlite3`, com pessoas e estabelecimentos, aliases e classificações
confirmadas. Documentos ainda em revisão só viram movimentações ao confirmar.

## Tabelas

As tabelas têm paginação de 25 registros, cabeçalho fixo e rolagem vertical das
linhas dentro do painel. As barras horizontais e a paginação permanecem fora da
área que rola verticalmente. Pessoas e estabelecimentos usa uma tabela com busca, ordenação,
categoria, subcategoria, nomes alternativos e quantidade de movimentações.

## Organização

- `lib/application/finance_store.dart`: cache da interface e fila de gravação.
- `lib/infrastructure/finance_repository_web.dart`: acesso ao banco pela API local.
- `backend/app/database.py`: persistência SQLite e controle de revisões.
- `lib/presentation/widgets/paginated_finance_table.dart`: tabelas compartilhadas.
- `backend/app/prompts/import_analysis.txt`: regras de análise pela DeepSeek.

O cadastro de contas oferece um seletor de instituições com nomes, códigos e
logos obtidos da [BrasilAPI](https://brasilapi.com.br/api/banks/v1). O catálogo
fica em `assets/data/banks.json`, com os logos dos bancos destacados incluídos
no aplicativo. Para atualizar o catálogo, execute `python3 tool/update_bank_catalog.py`.
A conta guarda o código COMPE, ISPB, nome oficial e logo do banco escolhido,
independentemente do nome personalizado dado à conta.
