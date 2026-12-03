import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/presentation/pages/trash_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Trash lists deleted records and restores them', (tester) async {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final account = store.save('accounts', {'name': 'Conta excluída'});
    store.delete('accounts', account['id']!);
    expect(store.deletedRows('accounts'), hasLength(1));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: store,
            builder: (_, _) => TrashPage(store: store),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lixeira'), findsOneWidget);
    expect(find.text('Conta excluída'), findsOneWidget);
    expect(find.text('Restaurar'), findsOneWidget);

    await tester.tap(find.text('Restaurar'));
    await tester.pumpAndSettle();

    expect(store.rows('accounts'), hasLength(1));
    expect(store.deletedRows('accounts'), isEmpty);
  });

  testWidgets('Empty trash shows a friendly message', (tester) async {
    final store = FinanceStore();
    addTearDown(store.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: store,
            builder: (_, _) => TrashPage(store: store),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A lixeira está vazia'), findsOneWidget);
    expect(find.text('Restaurar'), findsNothing);
  });
}
