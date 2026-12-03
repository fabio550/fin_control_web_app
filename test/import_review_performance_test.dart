import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/statement_import.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/import_review_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Large reviews paginate lazily and preserve selection across pages',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FinanceStore();
      addTearDown(store.dispose);
      final lines = List.generate(
        182,
        (i) => ImportLine(
          line: i + 1,
          description: 'Compra ${i + 1}',
          date: '2026-11-14',
          cents: 1000 + i,
          type: 'expense',
        ),
      );
      final selected = lines.map((line) => line.line).toSet();
      final categories = <int, String>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, update) => ImportReviewTable(
                  lines: List.of(lines),
                  store: store,
                  selected: selected,
                  categories: categories,
                  duplicates: const {},
                  onSelected: (line, value) => update(() {
                    if (value) {
                      selected.add(line.line);
                    } else {
                      selected.remove(line.line);
                    }
                  }),
                  onSelectAll: (page, value) => update(() {
                    for (final line in page) {
                      if (value) {
                        selected.add(line.line);
                      } else {
                        selected.remove(line.line);
                      }
                    }
                  }),
                  onCategoryChanged: (line, value) =>
                      update(() => categories[line.line] = value),
                  onEdit: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      DataTable table() => tester.widget<DataTable>(find.byType(DataTable));
      expect(find.text('Recorrência'), findsOneWidget);
      expect(find.text('Conta / cartão'), findsOneWidget);
      // 182 linhas: apenas a página atual (10) é construída.
      expect(table().rows, hasLength(10));
      await tester.tap(find.byTooltip('Próxima página'));
      await tester.pumpAndSettle();
      expect(find.text('2 de 19'), findsOneWidget);
      expect(find.text('Compra 11'), findsOneWidget);
      // Desmarca a primeira linha da página 2; a seleção da página 1 persiste.
      table().rows.first.onSelectChanged!(false);
      await tester.pumpAndSettle();
      expect(selected, hasLength(181));
      expect(selected.contains(1), isTrue);
      expect(selected.contains(11), isFalse);
      expect(find.text('2 de 19'), findsOneWidget);
      expect(table().rows, hasLength(10));
    },
  );
}
