# Plano de melhorias — priorizado por etapas

Contexto: avaliação de 14/11/2026. Registro para retomada em novas conversas.

Adiados (decisão do usuário):
- **Autenticação**: solução temporária, em fase de desenvolvimento.
- **Portabilidade mobile/desktop** (`package:http` + file picker): será desenvolvido depois.

## Etapa 1 — Robustez pontual (baixo risco)

- [x] Verificar `response.ok` antes de `jsonDecode` em `finance_repository_web.dart` (`_request`).
- [x] Trocar `singleWhere` frágil por erro claro em `finance_store.dart` (`save`).
- [x] Envolver rename de contraparte + criação de alias no mesmo batch (`_batchingChanges`).
- [x] Extrair `formatMoney`/`parseMoney` para `lib/domain/money.dart`.

## Etapa 2 — Testes e CI

- [x] Migrar os testes desatualizados (widget, table_controls, import_review_performance, transaction_tables, schema). Suíte: **66 testes verdes**.
- [x] Adicionar CI (`.github/workflows/ci.yml`: `flutter analyze` + `flutter test` + `backend` unittest).

> **Estado em 14/11/2026:** Etapas 1, 2, 4 e 5 (soft delete) concluídas.
> **Restam (ordem sugerida):** Etapa 3 (persistência incremental — prioridade) → lixeira UI
> (Etapa 5, 2ª parte) → Etapa 6 (codegen — precisa decidir onde ficam labels/ícones) → Backlog.

## Etapa 3 — Persistência incremental

- [x] Change log no `FinanceStore` com coalescing de upsert/delete.
- [x] Novo contrato `PUT /finance/state` baseado em `changes` (mantém seed/fallback full-state).
- [x] Backend aplica mudanças em transação atômica (revision 409 inalterado).

## Etapa 4 — Validação no backend

- [x] Validar conteúdo por tabela/campo (inteiro, data ISO, booleano) em `StateUpdate`.
- [x] Limite de tamanho de payload do `PUT /finance/state` (8 MB via `Content-Length`).

## Etapa 5 — Soft delete / lixeira

- [x] Persistir `deleted_at` em vez de remover fisicamente.
- [x] UI de lixeira/restauração para transações e cadastros.

## Etapa 6 — Fonte única do schema

- [x] Gerar metadata Dart a partir do `financas_schema_v2.dbml` (codegen).
- [x] Documentar roadmap EAV → relacional (`docs/roadmap-eav-relacional.md`).

## Backlog

- [x] `next_id` por tabela (contadores por tabela no front e no back; tabela
  `next_ids` no SQLite em vez de `next_id` global).
- [x] Formatação monetária negativa (`-R$ 1.000,00`) — já resolvida na extração
  de `domain/money.dart` (Etapa 1d); coberta por `statement_import_test.dart`.
- Módulos do DBML ainda não implementados: orçamentos, tags, regras de
  categorização, `transaction_items`, transferências atômicas (`transfer_group_id`).
