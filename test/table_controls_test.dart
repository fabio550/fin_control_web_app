import 'package:fin_control_web_app/application/finance_repository.dart';
import 'package:fin_control_web_app/presentation/pages/home_page.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/paginated_finance_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryRepository implements FinanceRepository {
  @override
  Future<FinanceSnapshot> load() async => const FinanceSnapshot(
    tables: {},
    nextIds: {},
    revision: 0,
    initialized: false,
  );

  @override
  Future<int> save(FinanceSnapshot snapshot) async => snapshot.revision + 1;

  @override
  Future<int> saveChanges(
    int revision,
    Map<String, int> nextIds,
    List<FinanceChange> changes,
  ) async => revision + 1;
}

void main() {
  testWidgets('Table paginates rows and navigates pages', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PaginatedFinanceTable(
            rowCount: 61,
            pageSizeOverride: 25,
            columns: const [DataColumn(label: Text('Nome'))],
            rowBuilder: (index) => DataRow(
              cells: [DataCell(Text('Registro $index'))],
            ),
          ),
        ),
      ),
    );
    DataTable table() => tester.widget<DataTable>(find.byType(DataTable));
    expect(find.byTooltip('Próxima página'), findsOneWidget);
    expect(find.text('1 de 3'), findsOneWidget);
    expect(table().rows, hasLength(25));
    await tester.tap(find.byTooltip('Próxima página'));
    await tester.pumpAndSettle();
    expect(find.text('2 de 3'), findsOneWidget);
    expect(table().rows, hasLength(25));
    await tester.tap(find.byTooltip('Última página'));
    await tester.pumpAndSettle();
    expect(find.text('3 de 3'), findsOneWidget);
    expect(table().rows, hasLength(11));
  });

  testWidgets('Sidebar collapses to icons and continues navigating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: HomePage(repository: MemoryRepository())),
      ),
    );
    await tester.tap(find.byTooltip('Recolher menu'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Expandir menu'), findsOneWidget);
    await tester.tap(find.byTooltip('Importar documentos'));
    await tester.pumpAndSettle();
    expect(find.text('Extrato bancário'), findsOneWidget);
    await tester.tap(find.byTooltip('Expandir menu'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Recolher menu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
