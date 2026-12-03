import 'package:fin_control_web_app/application/expense_projection.dart';
import 'package:fin_control_web_app/presentation/widgets/charts/expense_projection_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('keeps the fixed 7000 real axis when both filters change', (
    tester,
  ) async {
    final projection = ExpenseProjection([
      for (var month = 1; month <= 12; month++)
        ExpenseProjectionMonth(
          DateTime(2027, month),
          100000,
          100000,
          100000,
          consignedLoansCents: 300000,
          atacadaoPurchasesCents: 300000,
        ),
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExpenseProjectionChart(projection: projection),
          ),
        ),
      ),
    );
    expect(find.text('R\$ 7.000,00'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Mostrar consignados'));
    await tester.pump();
    await tester.tap(find.text('Mostrar Atacadão I–III'));
    await tester.pump();
    expect(find.text('R\$ 7.000,00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
