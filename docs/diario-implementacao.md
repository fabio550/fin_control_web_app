# Diário de implementação

Registro cronológico das melhorias aplicadas. Objetivo: permitir que outra IA
(ou pessoa) retome o trabalho entendendo o que foi feito, por quê e como validar.

Como validar cada mudança:

- Backend: `cd backend && .venv/bin/python -m unittest discover -s tests -v`
- Dart: `flutter analyze --no-pub` e `flutter test`
- Obs.: nesta sessão a toolchain Flutter/Dart está bloqueada pelo sandbox
  (cache do SDK em `/home/fabioms/development/flutter` é somente leitura), então
  a validação Dart usa revisão manual + `flutter analyze`/`flutter test` fora do
  sandbox quando disponível.

---

## Etapa 1 — Robustez pontual

### 1a. Verificar `response.ok` antes de `jsonDecode`

- **Arquivo:** `lib/infrastructure/finance_repository_web.dart`
- **Antes:** `_request` fazia `jsonDecode` do corpo e só depois checava
  `response.ok`. Um erro 500 com corpo não-JSON (traceback HTML) lançava
  `FormatException` genérica e mascarava a mensagem real do backend.
- **Depois:** lê o corpo, checa `response.ok` primeiro e, em erro, extrai o
  campo `detail` com tolerância a corpo não-JSON (`_errorDetail`).
- **Verificação:** revisão manual; sem mudança de contrato (a classe de exceção
  `FormatException` e o consumo no `FinanceStore` continuam iguais).

### 1b. Trocar `singleWhere` frágil por erro claro

- **Arquivo:** `lib/application/finance_store.dart`
- **Antes:** `financeModules.singleWhere((m) => m.tableName == table)` lançava
  `StateError` (crash) se a tabela não estivesse na metadata.
- **Depois:** helper `_moduleFor(table)` que percorre a lista e lança
  `ArgumentError('Tabela sem definição de módulo: $table.')` com mensagem útil.
- **Verificação:** revisão manual.

### 1c. Batch no rename de contraparte → alias

- **Arquivo:** `lib/application/finance_store.dart`
- **Antes:** ao renomear uma contraparte, `save()` chamava
  `save('counterparty_aliases', ...)` sem batch, gerando `_changed()` (notificação
  + incremento de versão) duas vezes para a mesma alteração.
- **Depois:** a criação do alias é envolvida em `_batchingChanges`, preservando o
  valor anterior (`wasBatching`) para não quebrar batches externos aninhados.
  Agora há uma única notificação por rename.
- **Verificação:** revisão manual; comportamento externo inalterado.

### 1d. Extrair `formatMoney`/`parseMoney` para `domain/money.dart`

- **Arquivos:**
  - novo `lib/domain/money.dart` (funções movidas, com doc comments);
  - `lib/application/finance_store.dart` removeu as funções e re-exporta
    `../domain/money.dart` por compatibilidade.
- **Por quê:** utilitários monetários não pertencem à store (camada de aplicação).
- **Decisão de compatibilidade:** em vez de editar os ~14 arquivos que usam as
  funções (risco de esquecer um import, sem analyzer disponível), `finance_store.dart`
  mantém `export '../domain/money.dart';`. Chamadas existentes continuam
  funcionando; novos usos devem importar `domain/money.dart` diretamente.
- **Pendência opcional:** migrar os imports dos call sites para
  `domain/money.dart` e remover o `export` de compatibilidade (fazer quando o
  `flutter analyze` estiver disponível para confirmar).
- **Verificação:** revisão manual.

---

## Etapa 2 — Testes e CI (parcial)

- **Resultado:** suíte completa verde — **65 testes passam** (antes: 51 passavam,
  14 falhavam). `flutter analyze` limpo.
- **Causa raiz dos testes de widget:** `HomePage` instanciava
  `LocalFinanceRepository()` fixo; em teste (VM) resolve para o stub que lança,
  deixando `isReady=false` com animação infinita (`FinControlLoading`). Correção:
  repositório injetável em `HomePage` + `MemoryRepository` nos testes.
- **Finders desatualizados corrigidos:** "Adicionar conta/categoria" viraram
  tooltips; "Selecionar arquivo" → "Selecionar documento"; confirmar → "Confirmar";
  busca → ícone "Pesquisar"; fluxo de adicionar conta agora passa pelo seletor de
  banco ("Outra conta ou carteira").
- **Metadados corrigidos:** reordenadas as colunas de `transactions` em
  `finance_module.dart` para bater com o DBML (amount_cents/type/account_id/
  category_id antes de counterparty_name; source_description antes de
  raw_text_source).
- **Testes de paginação reescritos:** `table_controls_test` e
  `import_review_performance_test` migrados para a paginação atual (1 paginador,
  `pageSizeOverride`).
- **Overflow mobile:** artefato da fonte de teste (Ahem); viewport do teste
  ajustado para 480px.
- **PENDENTE (não feito):** adicionar CI (`.github/workflows`) rodando
  `flutter analyze` + `flutter test` + `backend` unittest. Não feito por economia
  de tokens; será retomado.

---

## Etapa 4 — Validação no backend

- **Arquivos:** `backend/app/database.py`, `backend/app/main.py`, novo
  `backend/tests/test_state_validation.py`.
- **O que:** `StateUpdate` agora valida o conteúdo usando as colunas extraídas
  do DBML (`COLUMNS`): inteiro/bigint (`-?\d+`), data ISO (`AAAA-MM-DD`),
  booleano (`true`/`false`). Campos vazios e tipos livres (varchar/timestamp/
  text/decimal) não são validados, preservando os registros esparsos atuais.
  `PUT /finance/state` rejeita payloads acima de 8 MB (`Content-Length`).
- **Verificação:** `unittest` — 13 testes OK (4 novos).
- **Nota:** o backend em execução precisa reiniciar para aplicar as mudanças.

---

## Etapa 5 — Soft delete (parcial)

- **Arquivos:** `lib/application/finance_store.dart`, `test/finance_store_test.dart`.
- **O que:** `delete()` agora marca `deleted_at` (em vez de `removeWhere`).
  `rows()`/`recordById()` filtram registros com `deleted_at`. `_snapshot()` envia
  os registros completos (inclusive deletados) para persistir a exclusão lógica.
  **Correção importante:** `List<FinanceRecord>.unmodifiable(...)` — o factory
  `List.unmodifiable` sem tipo retorna `List<dynamic>`, quebrando o cast do
  `FinanceSnapshot` (`_TypeError`); tipar resolve.
- **Verificação:** `flutter analyze` limpo; **66 testes verdes** (1 novo de soft delete).
- **PENDENTE (não feito):** UI de lixeira/restauração.

---

## Etapa 2 — CI (complemento)

- **Arquivo:** `.github/workflows/ci.yml`.
- **O que:** workflow que roda `flutter pub get` + `flutter analyze --no-pub` +
  `flutter test --no-pub` e, no backend, `uv sync` + `unittest`. Os testes web
  (`test/web/*`) têm `@TestOn('browser')` e são ignorados pelo runner VM.
- **Verificação:** não executado localmente (GitHub Actions); segue o padrão dos
  actions oficiais (`subosito/flutter-action`, `astral-sh/setup-uv`).

---

## Etapa 3 — Persistência incremental

- **Arquivos:** `lib/application/finance_repository.dart` (novo `FinanceChange` +
  `saveChanges` na interface), `lib/application/finance_store.dart` (change log +
  coalescing + cascade soft), `lib/infrastructure/finance_repository_web.dart`,
  `lib/infrastructure/finance_repository_stub.dart`, `backend/app/database.py`
  (`Change` + `StateUpdate` XOR `tables`/`changes` + `save_state`), e os 5
  repositórios de teste + `backend/tests/test_state_validation.py`.
- **O que:** cada gravação agora envia só as mudanças (`changes`) em vez do
  estado completo. `FinanceStore.save()` anexa um `FinanceChange` a um log
  append-only; `flush()` envia `_changeLog.sublist(_sentChanges)`, capturando
  `sentCount = _changeLog.length` **antes** do `await` e só depois faz
  `_sentChanges = sentCount` (edições durante a gravação são enviadas na
  próxima iteração). `_coalesceChanges` mantém a última mudança por
  `(tabela, id)`, preservando a ordem — o backend aplica upsert atômico, então
  o resultado é idêntico com payload menor. O seed (`initialized:false`) segue
  usando `save(_snapshot())` (estado completo). O cascade de
  `credit_card_details` em `delete('accounts')` virou soft delete
  (`save(..., {'deleted_at': ...})`) — não há operação de "delete" no contrato.
- **Backend:** `StateUpdate` agora exige exatamente um de `tables` (seed) ou
  `changes` (incremental); `save_state` aplica `changes` com
  `INSERT ... ON CONFLICT UPDATE` dentro da mesma transação atômica e mantém o
  `RevisionConflict` (409) inalterado.
- **Verificação:** backend 18 testes OK (+5 de incremental); `flutter analyze`
  limpo; **66 testes Dart verdes**.
- **Nota:** o backend em execução na porta 8000 precisa reiniciar para aplicar
  o novo contrato; a validação acima é via unittest/TestClient.

---

## Etapa 5 — UI de lixeira/restauração (2ª parte)

- **Arquivos:** `lib/application/finance_store.dart` (`deletedRows` + `restore`),
  novo `lib/presentation/pages/trash_page.dart`, `lib/presentation/navigation/
  sidebar_destination.dart` (+ `trash`), `lib/presentation/widgets/
  finance_sidebar.dart` (botão "Lixeira"), `lib/presentation/pages/home_page.dart`
  (rota), e testes (`test/finance_store_test.dart` + novo
  `test/trash_page_test.dart`).
- **O que:** a lixeira lista, por seção de produção, os registros com
  `deleted_at` preenchido e permite **restaurar** (limpa `deleted_at`). A
  restauração de conta de cartão também restaura os `credit_card_details`
  soft-deletados no cascade. Não há exclusão definitiva na UI — coerente com o
  contrato incremental sem operação de "delete". O `FinanceStore.restore`
  devolve `null` (como `delete`) e gera upserts.
- **Verificação:** `flutter analyze` limpo; **70 testes Dart verdes** (2 novos de
  restore no store + 2 novos de widget da lixeira).

---

## Etapa 6 — Fonte única do schema (codegen)

- **Arquivos:** novo `tool/generate_schema.dart` (gera `lib/domain/schema.g.dart`
  a partir do DBML; função pura `renderSchemaDart` reutilizada em teste),
  `lib/domain/schema.g.dart` (gerado), `lib/domain/finance_module.dart`
  (reescrito: `FinanceField`/`FinanceModule` preservados + overlay Dart de
  labels/ícones/`managed`), novo `test/schema_generation_test.dart`, e
  `docs/roadmap-eav-relacional.md`.
- **Decisão (usuário):** labels em português e ícones ficam num **overlay Dart**
  (`_moduleUi`/`_fieldUi` em `finance_module.dart`), chaveados por
  `tabela.coluna`; o codegen gera só a estrutura (tabela/coluna/tipo/`not
  null`/default/referências) do DBML.
- **Pegadinha do parser:** a regex de colunas usava `\s*` antes do `[...]`, que
  consumia a quebra de linha e "engolia" a coluna seguinte quando a linha não
  tinha settings nem comentário à direita (ex.: `categories.icon`,
  `transactions.counterparty_name`, `import_batches.file_hash`). Corrigido para
  `[ \t]*` (não consome `\n`). O teste de sincronia garante que o arquivo
  gerado bate com o DBML.
- **Verificação:** `flutter analyze` limpo; **71 testes Dart verdes** (schema_test
  continua passando + novo teste de regeneração).

---

## Backlog — `next_id` por tabela

- **Arquivos:** `lib/application/finance_repository.dart` (`FinanceSnapshot.nextIds`
  + `saveChanges(..., nextIds, ...)`), `lib/application/finance_store.dart`
  (`_nextIds` map + `_nextIdFor`), `lib/infrastructure/finance_repository_web.dart`
  e `stub`, `backend/app/database.py` (tabela `next_ids` + migração do `state` +
  validação por tabela), os 5 repositórios de teste e `test_state_validation.py`.
- **O que:** IDs agora são sequenciais **por tabela** (podem repetir entre
  tabelas; a chave do backend já é composta `(table_name, record_id)`). O
  front troca `int _nextId` por `Map<String, int> _nextIds` + `_nextIdFor(table)`.
  O contrato HTTP passa a carregar `next_ids` (mapa) em vez de `next_id`. No
  backend, `state` guarda só `revision` e uma nova tabela `next_ids` guarda os
  contadores (upsert monotônico). `load_state` autocorrige contadores com base
  no maior id da tabela. Migração idempotente remove o `next_id` global do
  `state`.
- **Bônus:** corrigido o mesmo bug de regex (`\s*` comendo quebra de linha) na
  extração de `COLUMNS` do backend — campos sem settings/comentário (ex.:
  `categories.icon`, `transactions.counterparty_name`) não eram validados.
- **Verificação:** backend 21 testes OK (+3 por tabela); `flutter analyze`
  limpo; **72 testes Dart verdes** (+1 de ids por tabela).
- **Nota:** o backend em execução precisa reiniciar (o `state` foi migrado
  pelos testes e o processo antigo ainda lê `next_id`).

---

## HANDOFF — retomada em novo contexto

**Como validar (importante):**
- Backend: `cd backend && .venv/bin/python -m unittest discover -s tests -v` (13 testes).
- Dart: `flutter analyze --no-pub` e `flutter test --no-pub` (66 testes).
- O SDK Flutter fica fora do workspace e o sandbox torna o cache dele read-only;
  `flutter analyze`/`test` exigem **aprovar o acesso ampliado** pedido pelo agente.

**Design da Etapa 3 (persistência incremental) — já pensado, não refazer:**
- Novo `FinanceChange` (`table`, `id`, `record`) em `lib/application/finance_repository.dart`
  e método `Future<int> saveChanges(int revision, int nextId, List<FinanceChange> changes)`
  na interface `FinanceRepository`.
- No `FinanceStore`: log append-only `_changeLog` + contador `_sentChanges`. `save()` anexa
  um `FinanceChange`; `flush()` envia `_changeLog.sublist(_sentChanges)`, captura
  `sentCount = _changeLog.length` **antes** do `await`, e após sucesso faz
  `_sentChanges = sentCount` (assim edições que chegarem durante o await não são perdidas).
  O seed (`initialize` com `initialized:false`) continua usando `save(_snapshot())` (estado completo).
- Converter o cascade de `credit_card_details` em `delete('accounts')` para **soft delete**
  (via `save(..., {'deleted_at': ...})`), para que toda mudança seja um upsert e não haja
  operação de "delete" no contrato.
- Backend `database.py`: `StateUpdate` passa a aceitar `tables` (seed) XOR `changes`
  (incremental); `save_state` aplica `changes` com upsert atômico (`INSERT ... ON CONFLICT UPDATE`).
- Testes afetados: `MemoryRepository`/`CardRepository` precisam implementar `saveChanges`,
  e as asserções de `repository.saves` mudam de `tables` para `changes`.

**Atenção (pegadinha já mapeada):** `List.unmodifiable(x)` sem tipo retorna `List<dynamic>`
e quebra o cast de `FinanceSnapshot.tables`; use `List<FinanceRecord>.unmodifiable(...)`.
