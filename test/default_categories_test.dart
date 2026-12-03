import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/domain/default_categories.dart';
import 'package:flutter_test/flutter_test.dart';

class _LegacyRepository implements FinanceRepository {
  _LegacyRepository() {
    const childCounts = <String, int>{
      'food': 4,
      'housing': 5,
      'transportation': 5,
      'health': 4,
      'education': 3,
      'entertainment': 3,
      'shopping': 3,
      'subscriptions': 3,
      'salary': 1,
      'freelance': 1,
      'investment': 3,
      'other_income': 1,
    };
    var id = 1;
    for (final group in defaultCategories.where(
      (group) => childCounts.containsKey(group.key),
    )) {
      final parentId = '${id++}';
      categories.add({'id': parentId, 'name': group.name, 'type': group.type});
      for (final name in group.children.values.take(childCounts[group.key]!)) {
        categories.add({
          'id': '${id++}',
          'name': name,
          'parent_id': parentId,
          'type': group.type,
        });
      }
    }
  }

  final categories = <Map<String, String>>[];
  final writes = <FinanceChange>[];

  @override
  Future<FinanceSnapshot> load() async => FinanceSnapshot(
    tables: {'categories': categories},
    nextIds: const {'categories': 49},
    revision: 1,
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
    writes.addAll(changes);
    return revision + 1;
  }
}

void main() {
  test('Legacy catalog is expanded without changing existing IDs', () async {
    final repository = _LegacyRepository();
    expect(repository.categories, hasLength(48));
    final store = FinanceStore();
    addTearDown(store.dispose);
    await store.initialize(repository);
    expect(store.isReady, isTrue);
    expect(store.defaultCategoryId('food.market'), '2');
    expect(store.defaultCategoryId('fitness.gym'), isNotNull);
    expect(store.defaultCategoryId('app_work.uber'), isNotNull);
    expect(store.defaultCategoryId('app_work.99'), isNotNull);
    expect(repository.writes, isNotEmpty);
    expect(
      repository.writes.every((change) => change.table == 'categories'),
      isTrue,
    );
    expect(store.rows('categories').length, greaterThan(48));
  });

  test('Default categories and subcategories have correct parents/types', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final rows = store.rows('categories');
    final expectedCount = defaultCategories.fold<int>(
      0,
      (count, group) => count + 1 + group.children.length,
    );
    expect(rows, hasLength(expectedCount));
    expect(
      rows.where((r) => r['parent_id'] == null),
      hasLength(defaultCategories.length),
    );
    for (final group in defaultCategories) {
      final parent = rows.singleWhere(
        (row) => row['id'] == store.defaultCategoryId(group.key),
      );
      expect(parent['name'], group.name);
      expect(parent['type'], group.type);
      for (final child in group.children.entries) {
        final record = rows.singleWhere(
          (row) =>
              row['id'] == store.defaultCategoryId('${group.key}.${child.key}'),
        );
        expect(record['name'], child.value);
        expect(record['parent_id'], parent['id']);
        expect(record['type'], group.type);
      }
    }
    expect(
      store.defaultCategoryId('subscriptions.services'),
      isNot(store.defaultCategoryId('freelance.services')),
    );
  });

  test('Custom categories and subcategories coexist with defaults and support CRUD', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final initialCount = store.rows('categories').length;
    final parent = store.save('categories', {
      'name': 'Animais',
      'type': 'expense',
    });
    final child = store.save('categories', {
      'name': 'Ração',
      'type': 'expense',
      'parent_id': parent['id']!,
    });
    expect(store.categoryLabel(child['id']), 'Animais › Ração');
    expect(store.rows('categories'), hasLength(initialCount + 2));
    store.save('categories', {
      'name': 'Alimentação dos animais',
    }, id: child['id']);
    expect(
      store.categoryLabel(child['id']),
      'Animais › Alimentação dos animais',
    );
    expect(store.delete('categories', parent['id']!), isNotNull);
    expect(store.delete('categories', child['id']!), isNull);
    expect(store.delete('categories', parent['id']!), isNull);
    expect(store.rows('categories'), hasLength(initialCount));
  });

  test('Parent selection prevents self-reference and descendant cycles', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final food = store.defaultCategoryId('food')!;
    final market = store.defaultCategoryId('food.market')!;
    expect(store.canUseCategoryParent(food, food), isFalse);
    expect(store.canUseCategoryParent(food, market), isFalse);
    expect(store.canUseCategoryParent(market, food), isTrue);
    expect(store.categoryLabel(market), 'Alimentação › Mercado');
  });
}
