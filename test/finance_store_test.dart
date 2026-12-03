import 'dart:async';

import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryRepository implements FinanceRepository {
  final saves = <List<FinanceChange>>[];
  final revisions = <int>[];
  Completer<int>? nextSave;
  @override
  Future<FinanceSnapshot> load() async => const FinanceSnapshot(
    tables: {},
    nextIds: {},
    revision: 0,
    initialized: true,
  );
  @override
  Future<int> save(FinanceSnapshot snapshot) async => snapshot.revision + 1;
  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async {
    saves.add(changes);
    revisions.add(revision);
    final pending = nextSave;
    nextSave = null;
    return pending == null ? revision + 1 : await pending.future;
  }
}

void main() {
  test('New records get sequential ids scoped to their table', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    expect(store.save('accounts', {'name': 'A'})['id'], '1');
    expect(store.save('accounts', {'name': 'B'})['id'], '2');
    // `transactions` tem sequência própria, independente de `accounts`.
    expect(store.save('transactions', {'description': 'T'})['id'], '1');
  });

  test(
    'Snapshots and ID lookups follow edits without mutating previous values',
    () {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final account = store.save('accounts', {'name': 'Original'});
      final oldRows = store.rows('accounts');
      expect(store.rows('accounts'), same(oldRows));
      expect(store.recordById('accounts', account['id']), same(account));
      expect(() => account['name'] = 'Bypass', throwsUnsupportedError);
      store.save('accounts', {'name': 'Updated'}, id: account['id']);
      expect(oldRows.single['name'], 'Original');
      expect(store.referenceLabel('accounts', account['id']), 'Updated');
      store.delete('accounts', account['id']!);
      expect(store.recordById('accounts', account['id']), isNull);
      expect(store.rows('accounts'), isEmpty);
    },
  );

  test('Soft delete marks the record instead of removing it', () async {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final repository = MemoryRepository();
    await store.initialize(repository);
    final account = store.save('accounts', {'name': 'Conta'});
    await store.flush();
    expect(store.delete('accounts', account['id']!), isNull);
    expect(store.rows('accounts'), isEmpty);
    expect(store.recordById('accounts', account['id']), isNull);
    await store.flush();
    final saved = repository.saves.last.single.record;
    expect(saved['name'], 'Conta');
    expect(saved['deleted_at'], isNotEmpty);
  });

  test('Deleted records move to the trash and can be restored', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final account = store.save('accounts', {'name': 'Conta'});
    expect(store.deletedRows('accounts'), isEmpty);
    expect(store.delete('accounts', account['id']!), isNull);
    expect(store.rows('accounts'), isEmpty);
    expect(store.deletedRows('accounts'), hasLength(1));
    expect(store.restore('accounts', account['id']!), isNull);
    expect(store.rows('accounts'), hasLength(1));
    expect(store.deletedRows('accounts'), isEmpty);
  });

  test('Restoring a card account restores its credit card details too', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final card = store.saveCreditCard({'name': 'Cartão'}, const {
      'closing_day': '28',
      'due_day': '5',
      'credit_limit_cents': '123456',
    });
    expect(store.delete('accounts', card['id']!), isNull);
    expect(store.rows('credit_card_details'), isEmpty);
    expect(store.deletedRows('credit_card_details'), hasLength(1));
    expect(store.restore('accounts', card['id']!), isNull);
    expect(store.rows('credit_card_details'), hasLength(1));
    expect(store.creditCardDetails(card['id']), isNotNull);
  });

  test('Category hierarchy lookups reflect renaming and reparenting', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final root = store.save('categories', {'name': 'Root', 'type': 'expense'});
    final child = store.save('categories', {
      'name': 'Child',
      'parent_id': root['id']!,
    });
    expect(store.categoryLabel(child['id']), 'Root › Child');
    store.save('categories', {'name': 'Renamed'}, id: root['id']);
    expect(store.categoryLabel(child['id']), 'Renamed › Child');
    expect(store.canUseCategoryParent(root['id'], child['id']!), isFalse);
    store.save('categories', {'parent_id': ''}, id: child['id']);
    expect(store.categoryLabel(child['id']), 'Child');
  });

  test('Clean flush does not write or notify listeners', () async {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final repository = MemoryRepository();
    await store.initialize(repository);
    var notifications = 0;
    store.addListener(() => notifications++);
    expect(await store.flush(), isTrue);
    expect(repository.saves, isEmpty);
    expect(notifications, 0);
  });

  test(
    'Edits during a save are persisted in order with the latest revision',
    () async {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final repository = MemoryRepository();
      await store.initialize(repository);
      final pending = Completer<int>();
      repository.nextSave = pending;
      final account = store.save('accounts', {'name': 'First'});
      final saved = store.flush();
      store.save('accounts', {'name': 'Second'}, id: account['id']);
      expect(repository.saves.single.single.record['name'], 'First');
      pending.complete(1);
      expect(await saved, isTrue);
      expect(repository.saves, hasLength(2));
      expect(repository.revisions.last, 1);
      expect(repository.saves.last.single.record['name'], 'Second');
    },
  );

  test('Failed saves keep changes available for retry', () async {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final repository = MemoryRepository();
    await store.initialize(repository);
    final pending = Completer<int>();
    repository.nextSave = pending;
    store.save('accounts', {'name': 'Pending'});
    final saved = store.flush();
    // Allow the automatic flush to join this same in-flight request.
    await Future<void>.delayed(Duration.zero);
    pending.completeError(const FormatException('Offline'));
    expect(await saved, isFalse);
    expect(store.persistenceError, 'Offline');
    expect(await store.flush(), isTrue);
    expect(repository.saves.last.single.record['name'], 'Pending');
    expect(store.persistenceError, isNull);
  });
}
