import 'dart:async';

import 'package:flutter/foundation.dart';

import 'finance_repository.dart';

import '../domain/finance_module.dart';
import '../domain/default_categories.dart';
import '../domain/recurrence.dart';

// Compatibilidade: mantém `formatMoney`/`parseMoney` disponíveis para os
// imports existentes de finance_store.dart. Novos usos devem importar
// `domain/money.dart` diretamente.
export '../domain/money.dart';

typedef FinanceRecord = Map<String, String>;

/// UI cache synchronized with the local SQLite repository.
class FinanceStore extends ChangeNotifier {
  FinanceStore() {
    for (final group in defaultCategories) {
      final parent = save('categories', {
        'name': group.name,
        'type': group.type,
      });
      _defaultCategoryIds[group.key] = parent['id']!;
      for (final child in group.children.entries) {
        final record = save('categories', {
          'name': child.value,
          'type': group.type,
          'parent_id': parent['id']!,
        });
        _defaultCategoryIds['${group.key}.${child.key}'] = record['id']!;
      }
    }
  }

  FinanceRepository? _repository;
  bool isReady = false;
  bool isLoading = false;
  bool isSaving = false;
  String? persistenceError;
  int _revision = 0;
  final List<FinanceChange> _changeLog = [];
  int _sentChanges = 0;
  bool _saveScheduled = false;
  bool _disposed = false;
  bool _batchingChanges = false;
  Completer<bool>? _pendingSave;

  Future<void> initialize(FinanceRepository repository) async {
    if (isReady || isLoading) return;
    isLoading = true;
    persistenceError = null;
    notifyListeners();
    try {
      final snapshot = await repository.load();
      if (_disposed) return;
      _revision = snapshot.revision;
      if (snapshot.initialized) {
        _tables
          ..clear()
          ..addAll({
            for (final entry in snapshot.tables.entries)
              entry.key: [
                for (final row in entry.value)
                  Map<String, String>.unmodifiable(row),
              ],
          });
        _rowSnapshots.clear();
        _recordsById.clear();
        _nextIds
          ..clear()
          ..addAll(snapshot.nextIds);
        // The original catalog had 48 entries. Upgrade that catalog once for
        // existing local databases, preserving IDs and all user records.
        if (_hasOriginalCategoryCatalog()) {
          for (final group in defaultCategories) {
            var parentId = categoryIdForPath([group.name], group.type);
            if (parentId.isEmpty) {
              parentId = save('categories', {
                'name': group.name,
                'type': group.type,
              })['id']!;
            }
            for (final child in group.children.values) {
              if (categoryIdForPath([group.name, child], group.type).isEmpty) {
                save('categories', {
                  'name': child,
                  'type': group.type,
                  'parent_id': parentId,
                });
              }
            }
          }
          _revision = await repository.saveChanges(
            _revision,
            _nextIds,
            _coalesceChanges(_changeLog),
          );
        }
        _defaultCategoryIds.clear();
        for (final group in defaultCategories) {
          final parentId = categoryIdForPath([group.name], group.type);
          if (parentId.isNotEmpty) _defaultCategoryIds[group.key] = parentId;
          for (final child in group.children.entries) {
            final childId = categoryIdForPath([
              group.name,
              child.value,
            ], group.type);
            if (childId.isNotEmpty) {
              _defaultCategoryIds['${group.key}.${child.key}'] = childId;
            }
          }
        }
      } else {
        // Includes the existing live session when upgrading through hot reload.
        _revision = await repository.save(_snapshot());
      }
      if (_disposed) return;
      _repository = repository;
      // O estado carregado (ou semeado via full-state) é a fonte da verdade;
      // descarta o log construído pelo construtor ao semear as categorias.
      _changeLog.clear();
      _sentChanges = 0;
      isReady = true;
    } catch (error) {
      persistenceError = error is FormatException ? error.message.toString() : 'Não foi possível conectar ao banco local. Verifique o backend na porta 8000.';
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  FinanceSnapshot _snapshot() => FinanceSnapshot(
    initialized: true,
    revision: _revision,
    nextIds: Map.unmodifiable(_nextIds),
    // Inclui também registros com `deleted_at` para que a exclusão lógica
    // persista no banco; a exibição filtra via `rows`.
    tables: Map.unmodifiable({
      for (final table in _tables.keys)
        table: List<FinanceRecord>.unmodifiable(_tables[table]!),
    }),
  );

  void _changed() {
    if (_batchingChanges) return;
    notifyListeners();
    if (_repository == null || _saveScheduled || _disposed) return;
    _saveScheduled = true;
    scheduleMicrotask(() {
      _saveScheduled = false;
      if (!_disposed) unawaited(flush());
    });
  }

  Future<bool> flush() async {
    if (_repository == null || _disposed) return false;
    if (_pendingSave != null) return _pendingSave!.future;
    if (_sentChanges >= _changeLog.length) return true;
    final pending = Completer<bool>();
    _pendingSave = pending;
    isSaving = true;
    persistenceError = null;
    notifyListeners();
    var success = true;
    try {
      while (!_disposed && _sentChanges < _changeLog.length) {
        // Captura o tamanho antes do await: edições que chegarem durante a
        // gravação são enviadas na próxima iteração, sem perder mudanças.
        final sentCount = _changeLog.length;
        final changes = _coalesceChanges(
          _changeLog.sublist(_sentChanges, sentCount),
        );
        _revision = await _repository!.saveChanges(
          _revision,
          _nextIds,
          changes,
        );
        _sentChanges = sentCount;
      }
    } catch (error) {
      success = false;
      persistenceError = error is FormatException ? error.message.toString() : 'Alterações ainda não foram gravadas. Verifique a conexão com o backend e tente salvar novamente.';
    } finally {
      isSaving = false;
      _pendingSave = null;
      pending.complete(success);
      if (!_disposed) notifyListeners();
    }
    return success;
  }

  /// Mantém a última mudança de cada `(tabela, id)`, preservando a ordem do
  /// primeiro aparecimento. Como toda mudança é um upsert, o resultado final
  /// do backend é o mesmo, com payload menor.
  static List<FinanceChange> _coalesceChanges(List<FinanceChange> changes) {
    final latest = <String, FinanceChange>{};
    for (final change in changes) {
      latest['${change.table}\u0000${change.id}'] = change;
    }
    return latest.values.toList(growable: false);
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  final Map<String, String> _defaultCategoryIds = {};
  String? defaultCategoryId(String key) => _defaultCategoryIds[key];

  bool _hasOriginalCategoryCatalog() {
    final categories = rows('categories');
    if (categories.length != 48) return false;
    final roots = categories
        .where((row) => (row['parent_id'] ?? '').isEmpty)
        .map((row) => '${row['type']}:${row['name']}')
        .toSet();
    return roots.length == 12 &&
        roots.containsAll(const {
          'expense:Alimentação',
          'expense:Moradia',
          'expense:Transporte',
          'expense:Saúde',
          'expense:Educação',
          'expense:Entretenimento',
          'expense:Compras',
          'expense:Assinaturas',
          'income:Salário',
          'income:Trabalho autônomo',
          'income:Investimentos',
          'income:Outras receitas',
        });
  }

  bool canUseCategoryParent(String? categoryId, String parentId) {
    final visited = <String>{};
    String? current = parentId;
    while (current != null && current.isNotEmpty) {
      if (current == categoryId || !visited.add(current)) return false;
      current = recordById('categories', current)?['parent_id'];
    }
    return true;
  }

  List<FinanceRecord> categoryPath(String? id) {
    final path = <FinanceRecord>[];
    final visited = <String>{};
    var current = id;
    while (current != null && current.isNotEmpty && visited.add(current)) {
      final record = recordById('categories', current);
      if (record == null) break;
      path.insert(0, record);
      current = record['parent_id'];
    }
    return path;
  }

  String categoryLabel(String? id) {
    final names = categoryPath(id).map((row) => row['name'] ?? 'Categoria');
    return names.isEmpty ? 'Não informado' : names.join(' › ');
  }

  String categoryName(String? id) {
    final path = categoryPath(id);
    return path.isEmpty ? 'Não informado' : path.first['name'] ?? 'Categoria';
  }

  String subcategoryName(String? id) {
    final path = categoryPath(id);
    return path.length < 2
        ? '—'
        : path.skip(1).map((row) => row['name'] ?? 'Subcategoria').join(' › ');
  }

  final Map<String, List<FinanceRecord>> _tables = {};
  final Map<String, int> _nextIds = {};

  /// Próximo id da tabela, avançando o contador por tabela.
  int _nextIdFor(String table) {
    final next = _nextIds[table] ?? 1;
    _nextIds[table] = next + 1;
    return next;
  }

  // Reuse immutable snapshots until this table changes. Callers can safely
  // retain an old snapshot while editors replace records in the store.
  final Map<String, List<FinanceRecord>> _rowSnapshots = {};
  final Map<String, Map<String, FinanceRecord>> _recordsById = {};

  List<FinanceRecord> rows(String table) => _rowSnapshots.putIfAbsent(
    table,
    () => List.unmodifiable(
      (_tables[table] ?? const <FinanceRecord>[])
          .where((row) => (row['deleted_at'] ?? '').isEmpty)
          .toList(),
    ),
  );

  FinanceRecord? recordById(String table, String? id) {
    if (id == null || id.isEmpty) return null;
    final record = _recordsById.putIfAbsent(
      table,
      () => {for (final record in rows(table)) record['id']!: record},
    )[id];
    return record != null && (record['deleted_at'] ?? '').isNotEmpty
        ? null
        : record;
  }

  void _invalidateTable(String table) {
    _rowSnapshots.remove(table);
    _recordsById.remove(table);
  }

  FinanceModule _moduleFor(String table) {
    for (final module in financeModules) {
      if (module.tableName == table) return module;
    }
    throw ArgumentError('Tabela sem definição de módulo: $table.');
  }

  FinanceRecord save(String table, FinanceRecord values, {String? id}) {
    final records = _tables.putIfAbsent(table, () => []);
    final index = id == null
        ? -1
        : records.indexWhere((row) => row['id'] == id);
    final module = _moduleFor(table);
    final previousName = index >= 0 ? records[index]['name'] : null;
    final merged = <String, String>{
      for (final column in module.columns)
        if (column.defaultValue != null && !column.managed)
          column.key: column.defaultValue!,
      if (index >= 0) ...records[index],
      ...values,
      'id': id ?? '${_nextIdFor(table)}',
    };
    // Isolamento estrutural por usuário (§18.6): app single-user (user_id=1).
    if (module.columns.any((c) => c.key == 'user_id') &&
        (merged['user_id'] ?? '').isEmpty) {
      merged['user_id'] = '1';
    }
    final record = Map<String, String>.unmodifiable(merged);
    if (index < 0) {
      records.add(record);
    } else {
      if (mapEquals(records[index], record)) return records[index];
      records[index] = record;
    }
    _invalidateTable(table);
    _changeLog.add(
      FinanceChange(table: table, id: record['id']!, record: record),
    );
    if (table == 'counterparties' &&
        previousName != null &&
        previousName.trim().isNotEmpty &&
        previousName != record['name'] &&
        !rows('counterparty_aliases').any(
          (alias) =>
              alias['counterparty_id'] == record['id'] &&
              alias['alias'] == previousName,
        )) {
      final wasBatching = _batchingChanges;
      _batchingChanges = true;
      try {
        save('counterparty_aliases', {
          'counterparty_id': record['id']!,
          'alias': previousName,
        });
      } finally {
        _batchingChanges = wasBatching;
      }
    }
    _changed();
    return record;
  }

  FinanceRecord? creditCardDetails(String? accountId) {
    if (accountId == null) return null;
    final matches = rows('credit_card_details')
        .where((row) => row['account_id'] == accountId);
    return matches.isEmpty ? null : matches.first;
  }

  /// Publish and persist the account and its 1:1 details as a single change.
  FinanceRecord saveCreditCard(
    FinanceRecord accountValues,
    FinanceRecord detailValues, {
    String? id,
  }) {
    if ((accountValues['name'] ?? '').trim().isEmpty) {
      throw ArgumentError('Informe o nome do cartão.');
    }
    for (final key in ['closing_day', 'due_day']) {
      final day = int.tryParse(detailValues[key] ?? '');
      if (day == null || day < 1 || day > 31) {
        throw ArgumentError('Informe um dia entre 1 e 31.');
      }
    }
    final limit = detailValues['credit_limit_cents'] ?? '';
    if (limit.isNotEmpty &&
        (int.tryParse(limit) == null || int.parse(limit) < 0)) {
      throw ArgumentError('Informe um limite maior ou igual a zero.');
    }
    if (id != null && recordById('accounts', id)?['type'] != 'credit_card') {
      throw ArgumentError('Cartão não encontrado.');
    }
    final previousDetails = creditCardDetails(id);
    late FinanceRecord account;
    _batchingChanges = true;
    try {
      account = save('accounts', {
        ...accountValues,
        'type': 'credit_card',
      }, id: id);
      save('credit_card_details', {
        'account_id': account['id']!,
        'closing_day': '${int.parse(detailValues['closing_day']!)}',
        'due_day': '${int.parse(detailValues['due_day']!)}',
        'credit_limit_cents': limit,
      }, id: previousDetails?['id']);
    } finally {
      _batchingChanges = false;
    }
    _changed();
    return account;
  }

  FinanceRecord saveRecurrenceForTransaction(
    String transactionId,
    FinanceRecord values,
  ) {
    final transaction = recordById('transactions', transactionId);
    if (transaction == null) {
      throw const FormatException('Movimentação não encontrada.');
    }
    if ((transaction['recurring_id'] ?? '').isNotEmpty) {
      throw const FormatException(
        'Esta movimentação já possui uma recorrência.',
      );
    }
    final error = validateRecurrenceValues(values);
    if (error != null) throw FormatException(error);
    if (recordById('accounts', values['account_id']) == null ||
        recordById('categories', values['category_id']) == null) {
      throw const FormatException(
        'Selecione a conta e a categoria da recorrência.',
      );
    }
    late FinanceRecord recurrence;
    _batchingChanges = true;
    try {
      recurrence = save('recurring_transactions', values);
      save('transactions', {
        'recurring_id': recurrence['id']!,
      }, id: transactionId);
    } finally {
      _batchingChanges = false;
    }
    _changed();
    return recurrence;
  }

  String upsertCounterparty(
    String name, {
    String categoryId = '',
    String alias = '',
  }) {
    name = name.trim();
    if (name.isEmpty) return '';
    String key(String text) =>
        text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9à-ÿ]'), '');
    final aliasIds = rows('counterparty_aliases')
        .where(
          (row) =>
              key(row['alias'] ?? '') == key(name) ||
              (alias.trim().isNotEmpty &&
                  key(row['alias'] ?? '') == key(alias)),
        )
        .map((row) => row['counterparty_id'])
        .toSet();
    final matching = rows('counterparties').where(
      (row) =>
          key(row['name'] ?? '') == key(name) || aliasIds.contains(row['id']),
    );
    final existing = matching.isEmpty ? null : matching.first;
    final counterparty = save('counterparties', {
      'name': existing?['name'] ?? name,
      if (categoryId.isNotEmpty) 'default_category_id': categoryId,
    }, id: existing?['id']);
    final id = counterparty['id']!;
    if (alias.trim().isNotEmpty &&
        !rows('counterparty_aliases').any(
          (row) =>
              row['counterparty_id'] == id &&
              key(row['alias'] ?? '') == key(alias),
        )) {
      save('counterparty_aliases', {
        'counterparty_id': id,
        'alias': alias.trim(),
      });
    }
    return id;
  }

  String categoryIdForPath(List<String> path, String type) {
    final matches = rows('categories').where(
      (row) =>
          row['type'] == type &&
          listEquals(
            categoryPath(row['id']).map((item) => item['name'] ?? '').toList(),
            path,
          ),
    );
    return matches.isEmpty ? '' : matches.first['id']!;
  }

  String? delete(String table, String id) {
    final group = table == 'transactions'
        ? (recordById(table, id)?['transfer_group_id'] ?? '') : '';
    final affectedIds = <String>{id, if (group.isNotEmpty)
      ...rows(table).where((row) => row['transfer_group_id'] == group)
          .map((row) => row['id']!)};
    // Keep references intact until soft delete/cascade policies are persisted.
    for (final module in financeModules) {
      for (final column in module.columns) {
        // The schema defines these owned details with ON DELETE CASCADE.
        if (table == 'accounts' && module.tableName == 'credit_card_details') {
          continue;
        }
        if (column.references == '$table.id' &&
            rows(module.tableName).any((r) => affectedIds.contains(r[column.key]))) {
          return 'Este registro é usado em ${module.name.toLowerCase()}. '
              'Atualize os vínculos antes de excluir.';
        }
      }
    }
    if (recordById(table, id) == null) return null;
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final wasBatching = _batchingChanges;
    _batchingChanges = true;
    try {
      if (table == 'transactions') {
        final group = recordById(table, id)?['transfer_group_id'] ?? '';
        if (group.isNotEmpty) {
          for (final peer in rows(table).where((row) =>
              row['id'] != id && row['transfer_group_id'] == group).toList()) {
            save(table, {'deleted_at': timestamp}, id: peer['id']);
          }
        }
      }
      // Cascade dos detalhes 1:1 também como soft delete, para que toda
      // mudança seja um upsert (o contrato incremental não tem "delete").
      if (table == 'accounts') {
        for (final detail in rows(
          'credit_card_details',
        ).where((row) => row['account_id'] == id).toList()) {
          save('credit_card_details', {
            'deleted_at': timestamp,
          }, id: detail['id']);
        }
      }
      // Exclusão lógica: marca `deleted_at` e mantém o registro no banco.
      save(table, {'deleted_at': timestamp}, id: id);
    } finally {
      _batchingChanges = wasBatching;
    }
    _changed();
    return null;
  }

  String referenceLabel(String table, String? id) {
    if (table == 'categories') return categoryLabel(id);
    final record = recordById(table, id);
    return record == null ? 'Não informado' : recordTitle(record);
  }

  /// Registros na lixeira (com `deleted_at` preenchido) de uma tabela.
  List<FinanceRecord> deletedRows(String table) => List.unmodifiable(
    (_tables[table] ?? const <FinanceRecord>[])
        .where((row) => (row['deleted_at'] ?? '').isNotEmpty)
        .toList(),
  );

  /// Restaura um registro excluído, limpando `deleted_at`.
  String? restore(String table, String id) {
    final records = _tables[table];
    if (records == null) return null;
    final index = records.indexWhere((row) => row['id'] == id);
    if (index < 0 || (records[index]['deleted_at'] ?? '').isEmpty) return null;
    final wasBatching = _batchingChanges;
    _batchingChanges = true;
    try {
      // Restaura também os detalhes 1:1 do cartão (soft-deletados no cascade).
      if (table == 'accounts') {
        for (final detail
            in (_tables['credit_card_details'] ?? const <FinanceRecord>[])
                .where((row) => row['account_id'] == id)
                .toList()) {
          save('credit_card_details', {'deleted_at': ''}, id: detail['id']);
        }
      }
      save(table, {'deleted_at': ''}, id: id);
    } finally {
      _batchingChanges = wasBatching;
    }
    _changed();
    return null;
  }

  static String recordTitle(FinanceRecord row) =>
      row['name'] ?? row['description'] ?? row['reference_month'] ?? 'Registro';
}
