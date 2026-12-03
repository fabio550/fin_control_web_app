import 'dart:io';

import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/finance_entry_dialog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Every DBML table and column has matching metadata', () {
    final schema = File('database/financas_schema_v2.dbml').readAsStringSync();
    final tables = RegExp(r'Table (\w+) \{([\s\S]*?)\n\}').allMatches(schema);
    expect(
      financeModules.map((m) => m.tableName),
      tables.map((table) => table.group(1)),
    );
    for (final table in tables) {
      final module = financeModules.singleWhere(
        (m) => m.tableName == table.group(1),
      );
      final columns = RegExp(
        r'^  (\w+) (integer|bigint|varchar(?:\(\d+\))?|timestamp|date|boolean|text|decimal\(\d+,\d+\))(?=\s|$)',
        multiLine: true,
      ).allMatches(table.group(2)!);
      expect(
        module.columns.map((f) => f.key),
        columns.map((c) => c.group(1)),
        reason: module.tableName,
      );
    }
    final references = RegExp(r'Ref: (\w+)\.(\w+) (?:>|-) (\w+)\.(\w+)')
        .allMatches(schema);
    for (final reference in references) {
      final module = financeModules.singleWhere(
        (m) => m.tableName == reference.group(1),
      );
      final field = module.columns.singleWhere(
        (f) => f.key == reference.group(2),
      );
      expect(field.references, '${reference.group(3)}.${reference.group(4)}');
    }
  });

  test('Required fields, integer cents and calendar dates are validated', () {
    const amount = FinanceField(
      'amount_cents',
      'Valor',
      'bigint',
      required: true,
    );
    expect(validateFinanceField(amount, ''), isNotNull);
    expect(validateFinanceField(amount, '10.50'), isNotNull);
    expect(validateFinanceField(amount, '-1'), isNotNull);
    expect(validateFinanceField(amount, '1050'), isNull);
    const date = FinanceField('date', 'Data', 'date');
    expect(validateFinanceField(date, ''), isNull);
    expect(validateFinanceField(date, '2026-02-30'), isNotNull);
    expect(validateFinanceField(date, '2026-11-13'), isNull);
  });
}
