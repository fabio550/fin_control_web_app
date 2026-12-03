import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/domain/production_section.dart';
import 'package:fin_control_web_app/domain/recurrence.dart';
import 'package:fin_control_web_app/presentation/pages/records_page.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/record_editor.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/recurrences_table.dart';
import 'package:fin_control_web_app/presentation/widgets/transaction_recurrence_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class RecurrenceRepository implements FinanceRepository {
  FinanceSnapshot state = const FinanceSnapshot(
    tables: {},
    nextIds: {},
    revision: 0,
    initialized: true,
  );
  final saves = <List<FinanceChange>>[];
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
  test('default monthly date respects month ends and historical imports', () {
    expect(
      recurrenceFromTransaction({
        'date': '2028-01-31',
      }, now: DateTime(2028, 1, 31))['next_due_date'],
      '2028-02-29',
    );
    expect(
      recurrenceFromTransaction({
        'date': '2026-01-31',
      }, now: DateTime(2026, 1, 31))['next_due_date'],
      '2026-02-28',
    );
    expect(
      recurrenceFromTransaction({
        'date': '2020-01-10',
      }, now: DateTime(2026, 11, 14))['next_due_date'],
      '2026-12-10',
    );
  });

  test(
    'recurrence and link are persisted atomically, restored and not duplicated',
    () async {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final repository = RecurrenceRepository();
      await store.initialize(repository);
      final account = store.save('accounts', {'name': 'Conta'});
      final category = store.save('categories', {
        'name': 'Assinaturas',
        'type': 'expense',
      });
      final transaction = store.save('transactions', {
        'description': 'Assinatura',
        'amount_cents': '8900',
        'type': 'expense',
        'account_id': account['id']!,
        'category_id': category['id']!,
        'date': '2026-11-14',
        'source_origin': 'pdf_statement',
      });
      await store.flush();
      repository.saves.clear();
      var incomplete = false;
      store.addListener(() {
        if (store.rows('recurring_transactions').isNotEmpty &&
            (store.recordById(
                      'transactions',
                      transaction['id'],
                    )!['recurring_id'] ??
                    '')
                .isEmpty) {
          incomplete = true;
        }
      });
      final draft = recurrenceFromTransaction(transaction);
      final recurrence = store.saveRecurrenceForTransaction(
        transaction['id']!,
        draft,
      );
      expect(await store.flush(), isTrue);
      expect(incomplete, isFalse);
      expect(repository.saves, hasLength(1));
      expect(
        () => store.saveRecurrenceForTransaction(transaction['id']!, draft),
        throwsFormatException,
      );
      final restored = FinanceStore();
      addTearDown(restored.dispose);
      await restored.initialize(repository);
      expect(
        restored.recordById('transactions', transaction['id'])!['recurring_id'],
        recurrence['id'],
      );
      expect(restored.rows('recurring_transactions'), hasLength(1));
      expect(
        restored.rows('recurring_transactions').single['amount_cents'],
        '8900',
      );
      final another = store.save('transactions', {
        ...transaction,
        'recurring_id': '',
      });
      expect(
        () => store.saveRecurrenceForTransaction(another['id']!, {
          ...draft,
          'next_due_date': 'invalid',
        }),
        throwsFormatException,
      );
      expect(store.rows('recurring_transactions'), hasLength(1));
    },
  );

  testWidgets(
    'imported movement starts No, cancellation does not create and Yes opens prefilled form',
    (tester) async {
      tester.view.physicalSize = const Size(1800, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FinanceStore();
      addTearDown(store.dispose);
      final account = store.save('accounts', {'name': 'Conta principal'});
      final category = store
          .rows('categories')
          .firstWhere((row) => row['type'] == 'expense');
      final transaction = store.save('transactions', {
        'description': 'Assinatura de teste',
        'amount_cents': '8900',
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'type': 'expense',
        'account_id': account['id']!,
        'category_id': category['id']!,
        'source_origin': 'pdf_statement',
        'recurring_id': '',
      });
      Widget page(String table) => MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: store,
            builder: (_, _) => RecordsPage(
              key: ValueKey(table),
              section: productionSections.singleWhere(
                (section) => section.table == table,
              ),
              store: store,
            ),
          ),
        ),
      );
      await tester.pumpWidget(page('transactions'));
      await tester.pumpAndSettle();
      final toggle = find.descendant(
        of: find.byType(TransactionRecurrenceToggle),
        matching: find.byType(SegmentedButton<bool>),
      );
      expect(tester.widget<SegmentedButton<bool>>(toggle).selected, {false});
      await tester.ensureVisible(toggle);
      await tester.tap(find.descendant(of: toggle, matching: find.text('Sim')));
      await tester.pumpAndSettle();
      expect(find.byType(RecordEditor), findsOneWidget);
      expect(find.text('Adicionar recorrência'), findsOneWidget);
      final description = find.widgetWithText(TextFormField, 'Descrição');
      expect(
        tester.widget<TextFormField>(description).controller!.text,
        'Assinatura de teste',
      );
      expect(
        tester
            .widget<TextFormField>(find.widgetWithText(TextFormField, 'Valor'))
            .controller!
            .text,
        '89,00',
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(store.rows('recurring_transactions'), isEmpty);
      expect(tester.widget<SegmentedButton<bool>>(toggle).selected, {false});
      await tester.tap(find.descendant(of: toggle, matching: find.text('Sim')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.rows('recurring_transactions'), hasLength(1));
      final recurrence = store.rows('recurring_transactions').single;
      expect(
        store.recordById('transactions', transaction['id'])!['recurring_id'],
        recurrence['id'],
      );
      expect(tester.widget<SegmentedButton<bool>>(toggle).selected, {true});
      await tester.pumpWidget(page('recurring_transactions'));
      await tester.pumpAndSettle();
      expect(find.byType(RecurrencesTable), findsOneWidget);
      expect(find.text('Assinatura de teste'), findsOneWidget);
      expect(find.text('R\$ 89,00'), findsOneWidget);
      await tester.pumpWidget(page('transactions'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(toggle);
      await tester.tap(find.descendant(of: toggle, matching: find.text('Não')));
      await tester.pumpAndSettle();
      expect(tester.widget<SegmentedButton<bool>>(toggle).selected, {false});
      expect(store.rows('recurring_transactions'), hasLength(1));
      expect(store.rows('transactions'), hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}
