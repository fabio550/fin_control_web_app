import 'package:fin_control_web_app/presentation/widgets/expandable_search.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/paginated_finance_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Search starts square and expands with focus and filtering', (
    tester,
  ) async {
    var query = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: ExpandableSearch(
              maxWidth: 360,
              onChanged: (value) => query = value,
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(ExpandableSearch)), const Size(32, 32));
    await tester.tap(find.byTooltip('Pesquisar'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ExpandableSearch)), const Size(360, 32));
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
    await tester.enterText(find.byType(TextField), 'Pix');
    expect(query, 'Pix');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Columns fill the viewport and cannot shrink past their headings',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PaginatedFinanceTable(
              rowCount: 1,
              columns: const [
                DataColumn(label: Text('Pessoa ou estabelecimento')),
                DataColumn(label: Text('Forma da transação')),
              ],
              rowBuilder: (_) => const DataRow(
                cells: [DataCell(Text('Pessoa')), DataCell(Text('Pix'))],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(DataTable)).width, 800);
      // The divider occupies eight pixels centered on the column edge.
      final table = tester.widget<DataTable>(find.byType(DataTable));
      final firstWidth =
          (table.columns.first.columnWidth! as FixedColumnWidth).value;
      final origin = tester.getTopLeft(find.byType(DataTable));
      await tester.dragFrom(
        origin + Offset(firstWidth - 1, 20),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      final resized = tester.widget<DataTable>(find.byType(DataTable));
      final width =
          (resized.columns.first.columnWidth! as FixedColumnWidth).value;
      final headingContext = tester.element(
        find.text('Pessoa ou estabelecimento'),
      );
      final painter = TextPainter(
        text: TextSpan(
          text: 'Pessoa ou estabelecimento',
          style: DefaultTextStyle.of(headingContext).style,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      expect(width, greaterThanOrEqualTo(painter.width + 24));
      painter.dispose();
      expect(tester.getSize(find.byType(DataTable)).width, 800);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Repeated cell objects keep their own edit column', (
    tester,
  ) async {
    final coordinates = <(int, int)>{};
    const shared = DataCell(Text('Same value'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaginatedFinanceTable(
            rowCount: 1,
            columns: const [
              DataColumn(label: Text('First')),
              DataColumn(label: Text('Second')),
            ],
            rowBuilder: (_) => const DataRow(cells: [shared, shared]),
            cellBuilder: (row, column, child) {
              coordinates.add((row, column));
              return child;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(coordinates, {(0, 0), (0, 1)});
    expect(tester.takeException(), isNull);
  });
}
