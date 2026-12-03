import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:flutter_test/flutter_test.dart';

class CardRepository implements FinanceRepository {
  final saves = <List<FinanceChange>>[];
  FinanceSnapshot state = const FinanceSnapshot(
    tables: {},
    nextIds: {},
    revision: 0,
    initialized: true,
  );
  @override
  Future<FinanceSnapshot> load() async => state;
  @override
  Future<int> save(FinanceSnapshot snapshot) async {
    state = FinanceSnapshot(
      tables: snapshot.tables,
      nextIds: snapshot.nextIds,
      revision: snapshot.revision + 1,
      initialized: true,
    );
    return state.revision;
  }
  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async {
    saves.add(changes);
    final tables = <String, List<Map<String, String>>>{
      for (final entry in state.tables.entries)
        entry.key: List.of(entry.value),
    };
    for (final change in changes) {
      final rows = tables.putIfAbsent(change.table, () => []);
      final index = rows.indexWhere((row) => row['id'] == change.id);
      if (index < 0) {
        rows.add(change.record);
      } else {
        rows[index] = change.record;
      }
    }
    state = FinanceSnapshot(
      tables: tables,
      nextIds: Map.of(nextIds),
      revision: revision + 1,
      initialized: true,
    );
    return state.revision;
  }
}

void main() {
  const details = {
    'closing_day': '28',
    'due_day': '5',
    'credit_limit_cents': '123456',
  };

  test('account and details persist together and survive reloading', () async {
    final repository = CardRepository();
    final store = FinanceStore();
    addTearDown(store.dispose);
    await store.initialize(repository);
    var incompleteNotifications = 0;
    store.addListener(() {
      for (final account in store.rows('accounts')) {
        if (store.creditCardDetails(account['id']) == null) {
          incompleteNotifications++;
        }
      }
    });
    final card = store.saveCreditCard({
      'name': 'Cartão',
      'bank_name': 'Banco',
    }, details);
    expect(await store.flush(), isTrue);
    expect(incompleteNotifications, 0);
    expect(repository.saves, hasLength(1));
    expect(
      repository.saves.single.where((change) => change.table == 'accounts'),
      hasLength(1),
    );
    expect(
      repository.saves.single.where(
        (change) => change.table == 'credit_card_details',
      ),
      hasLength(1),
    );
    final restored = FinanceStore();
    addTearDown(restored.dispose);
    await restored.initialize(repository);
    expect(restored.recordById('accounts', card['id'])!['type'], 'credit_card');
    expect(
      restored.creditCardDetails(card['id'])!['credit_limit_cents'],
      '123456',
    );
    expect(restored.creditCardDetails(card['id'])!['due_day'], '5');
  });

  test(
    'editing legacy cards preserves balance and upserts a single details row',
    () {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final card = store.save('accounts', {
        'name': 'Legado',
        'type': 'credit_card',
        'initial_balance_cents': '-12345',
        'currency': 'BRL',
      });
      store.saveCreditCard({'name': 'Atualizado'}, details, id: card['id']);
      final detailId = store.creditCardDetails(card['id'])!['id'];
      store.saveCreditCard(
        {'name': 'Atualizado'},
        {...details, 'credit_limit_cents': ''},
        id: card['id'],
      );
      expect(store.rows('accounts'), hasLength(1));
      expect(store.rows('credit_card_details'), hasLength(1));
      expect(store.creditCardDetails(card['id'])!['id'], detailId);
      expect(store.creditCardDetails(card['id'])!['credit_limit_cents'], '');
      expect(
        store.recordById('accounts', card['id'])!['initial_balance_cents'],
        '-12345',
      );
    },
  );

  test('invalid details cause no partial account creation', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    for (final invalid in [
      {...details, 'closing_day': '0'},
      {...details, 'due_day': '32'},
      {...details, 'due_day': ''},
      {...details, 'credit_limit_cents': '-1'},
    ]) {
      expect(
        () => store.saveCreditCard({'name': 'Inválido'}, invalid),
        throwsArgumentError,
      );
    }
    expect(store.rows('accounts'), isEmpty);
    expect(store.rows('credit_card_details'), isEmpty);
  });

  test(
    'owned details cascade but financial references block card deletion',
    () {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final card = store.saveCreditCard({'name': 'Cartão'}, details);
      final transaction = store.save('transactions', {
        'account_id': card['id']!,
        'amount_cents': '100',
      });
      expect(store.delete('accounts', card['id']!), isNotNull);
      expect(store.creditCardDetails(card['id']), isNotNull);
      store.delete('transactions', transaction['id']!);
      expect(store.delete('accounts', card['id']!), isNull);
      expect(store.rows('accounts'), isEmpty);
      expect(store.rows('credit_card_details'), isEmpty);
    },
  );
}
