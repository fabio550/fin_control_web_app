# Revisão de código — 14/11/2026

## Alterações

- `FinanceStore`: snapshots imutáveis reutilizados por tabela; índice de registros por ID invalidado nas alterações e na carga inicial. Consultas de contas e hierarquias de categorias deixam de copiar e percorrer listas a cada chamada.
- Inclusões sem ID não fazem busca linear por um registro anterior.
- Gravações reutilizam os snapshots imutáveis, evitando copiar todos os campos dos registros. Alterações posteriores continuam isoladas da gravação em andamento.
- `flush()` sem alterações pendentes não grava nem notifica a interface. Uma store descartada não inicia novas iterações de gravação.
- Tabelas: índices explícitos de linha e coluna substituem `indexOf`; células que compartilham o mesmo objeto preservam seu destino de edição.
- Medições repetidas do mesmo texto e estilo são reutilizadas durante a construção. O cache é limpo na construção seguinte para respeitar mudanças de escala, tema e direção.
- Reserva de altura ampliada para acomodar duas linhas de ações; corrigido o estouro observado no teste da tabela vazia.
- Diálogos verificam também o contexto antes de fechar após uma operação assíncrona.
- Correções mecânicas dos avisos de análise estática.

## Evidência

- `flutter analyze --no-pub`: nenhuma pendência na análise executada.
- 19 testes direcionados passaram: store, tabela vazia, layout, índices de edição, movimentações, categorias e importação de extrato.
- Os cinco testes da store foram repetidos após a otimização dos snapshots de gravação e passaram.
- Benchmark reproduzível: `flutter test --no-pub test/finance_store_performance_test.dart`.
- Uma execução com 5.000 registros e 10.000 consultas: busca anterior com cópia e varredura, 1.194.247 µs; busca indexada, 5.973 µs. Resultado sintético local; não representa a latência total da interface ou do banco. O teste compara os resultados, sem impor um limite de tempo dependente da máquina.

## Limites e próximos pontos

- A revisão concentrou-se no fluxo de dados e nas tabelas; não foi uma auditoria integral de todos os módulos.
- O protocolo de persistência ainda envia o estado completo ao backend; atualizações incrementais exigiriam uma alteração própria de API e controle de concorrência.
- `table_controls_test.dart` e `import_review_performance_test.dart` ainda têm expectativas antigas de 25 linhas fixas e dois paginadores. Precisam ser migrados para a paginação por altura e os controles atuais antes de usar a suíte inteira como critério de aprovação.
- A reserva vertical da tabela continua conservadora e fixa; uma futura revisão pode medir os controles efetivamente renderizados para aproveitar melhor telas pequenas e escalas de texto maiores.
