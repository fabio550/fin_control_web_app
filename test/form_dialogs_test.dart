import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:fin_control_web_app/domain/production_section.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/finance_entry_dialog.dart';
import 'package:fin_control_web_app/presentation/widgets/money_input_formatter.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/record_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Bank-style money entry', () {
    const formatter = MoneyInputFormatter();
    TextEditingValue edit(
      String old,
      String next, {
      MoneyInputFormatter mask = formatter,
    }) => mask.formatEditUpdate(
      TextEditingValue(text: old),
      TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      ),
    );

    test(
      'digits shift from cents to reais and backspace reverses the shift',
      () {
        var value = '';
        for (final entry in [
          ('1', '0,01'),
          ('2', '0,12'),
          ('3', '1,23'),
          ('4', '12,34'),
          ('5', '123,45'),
          ('6', '1.234,56'),
        ]) {
          final result = edit(value, '$value${entry.$1}');
          expect(result.text, entry.$2);
          expect(result.selection.baseOffset, result.text.length);
          value = result.text;
        }
        expect(edit(value, '1.234,5').text, '123,45');
        expect(edit('0,01', '0,0').text, '0,00');
        expect(edit(value, '').text, '');
      },
    );

    test('paste, replacement, sign, invalid input and precision limit', () {
      expect(edit('', 'R\$ 1.234,56').text, '1.234,56');
      expect(edit('1.234,56', '9').text, '0,09');
      expect(edit('12,34', 'abc').text, '12,34');
      expect(edit('', '-1234').text, '');
      const signed = MoneyInputFormatter(allowNegative: true);
      expect(edit('', '-1234', mask: signed).text, '-12,34');
      expect(edit('', '-', mask: signed).text, '-0,00');
      expect(edit('-0,00', '-0,005', mask: signed).text, '-0,05');
      expect(edit('12,34', '1234567890123456').text, '12,34');
      expect(MoneyInputFormatter.fromCents('-123456'), '-1.234,56');
    });
  });

  Future<void> open(
    WidgetTester tester,
    Widget dialog,
    ValueChanged<dynamic> result,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result(
                await showDialog<dynamic>(
                  context: context,
                  builder: (_) => dialog,
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'required errors update while typing and money saves exact cents',
    (tester) async {
      final store = FinanceStore();
      addTearDown(store.dispose);
      FinanceRecord? result;
      await open(
        tester,
        RecordEditor(
          section: productionSections.singleWhere((s) => s.table == 'accounts'),
          store: store,
          initialValues: const {'type': 'checking'},
        ),
        (value) => result = value as FinanceRecord?,
      );
      final name = find.widgetWithText(TextFormField, 'Nome');
      final balance = find.widgetWithText(TextFormField, 'Saldo inicial');
      expect(find.text('Preencha Nome'), findsNothing);
      await tester.enterText(name, 'a');
      await tester.enterText(name, '');
      await tester.pumpAndSettle();
      expect(find.text('Preencha Nome'), findsOneWidget);
      await tester.enterText(name, 'Conta teste');
      await tester.pumpAndSettle();
      expect(find.text('Preencha Nome'), findsNothing);
      await tester.enterText(balance, '123456');
      expect(
        tester.widget<TextFormField>(balance).controller!.text,
        '1.234,56',
      );
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(result?['initial_balance_cents'], '123456');
      expect(result?['name'], 'Conta teste');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'amount validation appears before submit and clears on correction',
    (tester) async {
      final store = FinanceStore();
      addTearDown(store.dispose);
      await open(
        tester,
        RecordEditor(
          section: const ProductionSection(
            'transactions',
            'Movimentações',
            'movimentação',
            '',
            Icons.edit,
            ['amount_cents'],
          ),
          store: store,
        ),
        (_) {},
      );
      final amount = find.byType(TextFormField);
      await tester.enterText(amount, '0');
      await tester.pumpAndSettle();
      expect(find.text('Informe um valor maior que zero'), findsOneWidget);
      await tester.enterText(amount, '1');
      await tester.pumpAndSettle();
      expect(find.text('Informe um valor maior que zero'), findsNothing);
      expect(tester.widget<TextFormField>(amount).controller!.text, '0,01');
    },
  );

  testWidgets('development dialog formats stored amounts and returns cents', (
    tester,
  ) async {
    const module = FinanceModule('example', 'Exemplo', '', Icons.edit, [
      FinanceField(
        'amount_cents',
        'Valor (centavos)',
        'bigint',
        required: true,
      ),
    ]);
    List<String>? result;
    await open(
      tester,
      const FinanceEntryDialog(
        module: module,
        record: {'amount_cents': '123456'},
      ),
      (value) => result = value as List<String>?,
    );
    final field = find.byType(TextFormField);
    expect(tester.widget<TextFormField>(field).controller!.text, '1.234,56');
    await tester.enterText(field, '789');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(result, ['789']);
  });

  testWidgets('long form fits narrow screens and keeps actions reachable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FinanceStore();
    addTearDown(store.dispose);
    await open(
      tester,
      RecordEditor(section: productionSections.first, store: store),
      (_) {},
    );
    expect(find.text('Salvar').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(RecordEditor), findsNothing);
  });
}
