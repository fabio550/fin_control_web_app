# Roadmap: EAV → relacional

## Situação atual (EAV)

O backend persiste os dados financeiros em duas tabelas SQLite genéricas:

- `records(table_name, record_id, data)` — cada linha guarda um registro
  completo como JSON (`data`), sem colunas tipadas. É um armazenamento do tipo
  documento/EAV: o schema "de verdade" fica dentro do JSON de cada linha.
- `state(singleton, revision)` — controle de concorrência (`revision`).
- `next_ids(table_name, next_id)` — geração de IDs por tabela.

O schema relacional de fato (tabelas, colunas, tipos, defaults e chaves
estrangeiras) vive apenas no `database/financas_schema_v2.dbml`, que hoje é a
fonte única para:

1. Codegen da metadata Dart (`tool/generate_schema.dart` → `lib/domain/schema.g.dart`).
2. Validação de conteúdo no backend (`backend/app/database.py::COLUMNS`).
3. Teste de sincronia do front (`test/schema_test.dart` e
   `test/schema_generation_test.dart`).

## Objetivo

Substituir a tabela genérica `records` por tabelas relacionais tipadas que
espelhem o DBML, mantendo o contrato HTTP (`GET`/`PUT /finance/state`)
inalterado para o front.

## Por que migrar

- **Integridade**: tipos e FKs aplicados pelo banco (hoje são validados em
  código, campo a campo).
- **Consultas**: `SUM`/`GROUP BY`/`JOIN` nativos em vez de ler e decodificar
  JSON de todas as linhas.
- **Menos código de validação manual** espalhado entre front e back.

## Passos sugeridos

1. **DDL a partir do DBML**: gerar `CREATE TABLE` para cada tabela do DBML
   (colunas tipadas, `NOT NULL`, defaults e `FOREIGN KEY` com `ON DELETE`
   correspondente aos `Ref`).
2. **Migração de dados**: script que lê `records`, decodifica o JSON e faz
   `INSERT` linha a linha nas tabelas novas, na ordem que respeita as FKs.
   Manter backup (mesmo padrão de `counterparty_migration.py`).
3. **Repositório SQL**: trocar `load_state`/`save_state` para ler/gravar as
   tabelas tipadas, mantendo `revision` no `state` e os contadores por tabela
   na tabela `next_ids` (o `next_id` global já foi substituído).
4. **Contrato preservado**: `/finance/state` continua retornando
   `tables`/`changes` para o front, agora materializando/parseando linhas SQL.
5. **Remover `records`** após validar paridade (roundtrip de seed full-state e
   de mudanças incrementais).

## Observações

- A migração é transparente para o front: ele continua falando o mesmo JSON.
- Rodar `counterparty_migration.py` antes, para já partir do schema migrado.
