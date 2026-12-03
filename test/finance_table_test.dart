import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/finance_table.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Wide tables have an interactive scrollbar and support mouse dragging',
    (tester) async {
      final module = financeModules.singleWhere(
        (module) => module.tableName == 'transactions',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              child: FinanceTable(module: module, rows: const []),
            ),
          ),
        ),
      );
      final bar = tester.widget<Scrollbar>(find.byType(Scrollbar).first);
      expect(bar.thumbVisibility, isTrue);
      expect(bar.trackVisibility, isTrue);
      expect(bar.interactive, isTrue);
      expect(bar.controller!.position.maxScrollExtent, greaterThan(0));
      final table = find.byType(SingleChildScrollView);
      await tester.drag(
        table,
        const Offset(-250, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(bar.controller!.offset, greaterThan(0));
      expect(tester.takeException(), isNull);
    },
  );
}
