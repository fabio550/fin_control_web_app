import 'package:fin_control_web_app/presentation/widgets/transaction_period_filter.dart';
import 'package:fin_control_web_app/application/document_extraction.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/statement_import.dart';
import 'package:fin_control_web_app/domain/production_section.dart';
import 'package:fin_control_web_app/presentation/pages/import_page.dart';
import 'package:fin_control_web_app/presentation/pages/records_page.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/transactions_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'finance_store_test.dart' show MemoryRepository;

void main() {
  Future<void> selectPeriod(WidgetTester tester, String period) async {
    final button = find.descendant(
      of: find.byType(TransactionPeriodFilter),
      matching: find.byType(OutlinedButton),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, period));
    await tester.pumpAndSettle();
  }

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'Editar mantém a largura das colunas e a apresentação da movimentação',
    (tester) async {
      desktop(tester);
      final store = FinanceStore();
      addTearDown(store.dispose);
      await store.initialize(MemoryRepository());
      final row = store.save('transactions', {
        'description': 'Mercado',
        'type': 'expense',
        'amount_cents': '123456',
        'date': '2026-11-17',
        'status': 'pending',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TransactionsTable(
              rows: [row],
              store: store,
              onEdit: (_) {},
              onDelete: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      List<double> widths() => tester
          .widget<DataTable>(find.byType(DataTable))
          .columns
          .map((column) => (column.columnWidth as FixedColumnWidth).value)
          .toList();
      final before = widths();
      await tester.ensureVisible(find.text('Mercado'));
      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Feira');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        store.recordById('transactions', row['id'])!['description'],
        'Feira',
      );
      expect(
        store.recordById('transactions', row['id'])!['amount_cents'],
        '123456',
      );
      final edit = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Editar',
      );
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      expect(find.text('Editar movimentação'), findsOneWidget);
      final amount = find.widgetWithText(TextField, 'Valor');
      await tester.enterText(amount, '999');
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(widths(), before);
      expect(find.text(r'R$ 1.234,56'), findsOneWidget);
    },
  );

  testWidgets(
    'Movements use one row each and period controls filter the table',
    (tester) async {
      desktop(tester);
      final store = FinanceStore();
      addTearDown(store.dispose);
      final today = DateTime.now();
      String iso(DateTime day) => day.toIso8601String().substring(0, 10);
      for (final entry in [
        ('Hoje', today),
        (
          'Outro dia',
          DateTime(today.year, today.month, today.day == 1 ? 2 : 1),
        ),
        ('Mês anterior', DateTime(today.year, today.month - 1, 1)),
      ]) {
        store.save('transactions', {
          'description': entry.$1,
          'date': iso(entry.$2),
          'type': 'expense',
          'amount_cents': '1000',
        });
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RecordsPage(section: productionSections.first, store: store),
          ),
        ),
      );
      DataTable table() => tester.widget<DataTable>(find.byType(DataTable));
      expect(table().rows, hasLength(2));
      await selectPeriod(tester, 'Dia');
      expect(table().rows, hasLength(1));
      expect(find.text('Hoje'), findsOneWidget);
      await selectPeriod(tester, 'Todos');
      expect(table().rows, hasLength(3));
      await selectPeriod(tester, 'Mês');
      await tester.tap(find.byTooltip('Período anterior'));
      await tester.pumpAndSettle();
      expect(table().rows, hasLength(1));
      expect(find.text('Mês anterior'), findsOneWidget);
    },
  );

  testWidgets(
    'Import confirmation only saves selected rows in the visible period',
    (tester) async {
      desktop(tester);
      final store = FinanceStore();
      addTearDown(store.dispose);
      store.save('accounts', {'name': 'Conta de teste', 'type': 'checking'});
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ImportPage(
              store: store,
              chooseFile: () async =>
                  const SelectedImportFile(name: 'extrato.csv'),
              extractFile: (_, _, {String password = ''}) async =>
                  DocumentExtraction(
                    fileHash: 'csv-hash',
                    text: 'CSV de teste',
                    ocrPages: 0,
                    warnings: const [],
                    lines: [
                      ImportLine(
                        line: 2,
                        description: 'Compra de outubro',
                        date: '2026-10-15',
                        cents: 1000,
                        type: 'expense',
                      ),
                      ImportLine(
                        line: 3,
                        description: 'Compra de novembro',
                        date: '2026-11-14',
                        cents: 2000,
                        type: 'expense',
                      ),
                    ],
                  ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conta de teste').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selecionar documento'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<DataTable>(find.byType(DataTable)).rows,
        hasLength(2),
      );
      await selectPeriod(tester, 'Mês');
      expect(
        tester.widget<DataTable>(find.byType(DataTable)).rows,
        hasLength(1),
      );
      final confirm = find.text('Confirmar');
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(store.rows('transactions'), hasLength(1));
      expect(
        store.rows('transactions').single['description'],
        'Compra de novembro',
      );
      await selectPeriod(tester, 'Todos');
      expect(
        tester.widget<DataTable>(find.byType(DataTable)).rows,
        hasLength(1),
      );
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(store.rows('transactions'), hasLength(2));
    },
  );
}
