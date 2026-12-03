import 'dart:convert';
import 'dart:io';

import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/domain/production_section.dart';
import 'package:fin_control_web_app/presentation/pages/records_page.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/accounts_table.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/record_editor.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/credit_card_editor.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/bank_picker_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter/services.dart';

import 'package:fin_control_web_app/presentation/widgets/inline_edit_cell.dart';

import 'finance_store_test.dart' show MemoryRepository;

void main() {
  Future<FinanceStore> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = FinanceStore();
    addTearDown(store.dispose);
    await store.initialize(MemoryRepository());
    store.save('accounts', {
      'name': 'Conta corrente teste',
      'type': 'checking',
      'initial_balance_cents': '123456',
    });
    store.save('accounts', {'name': 'Carteira teste', 'type': 'cash'});
    store.save('accounts', {
      'name': 'Investimento teste',
      'type': 'investment',
    });
    store.save('accounts', {'name': 'Cartão teste', 'type': 'credit_card'});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: store,
            builder: (_, _) => RecordsPage(
              section: productionSections.singleWhere(
                (s) => s.table == 'accounts',
              ),
              store: store,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('Instituição pesquisa o catálogo e preserva o nome da conta', (
    tester,
  ) async {
    final catalog =
        jsonDecode(File('assets/data/banks.json').readAsStringSync()) as Map;
    final bank = (catalog['banks'] as List).singleWhere(
      (bank) => bank['ispb'] == '00000000',
    );
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'banks': [bank],
        }),
      ),
    );
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      if (utf8.decode(
            message!.buffer.asUint8List(
              message.offsetInBytes,
              message.lengthInBytes,
            ),
          ) ==
          'assets/data/banks.json') {
        return ByteData.sublistView(bytes);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    final store = await start(tester);
    final row = store
        .rows('accounts')
        .singleWhere((r) => r['name'] == 'Carteira teste');
    expect(
      find.ancestor(
        of: find.text('Sem instituição').first,
        matching: find.byType(InlineEditCell),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Sem instituição').first);
    await tester.pumpAndSettle();
    final editor = find.descendant(
      of: find.byType(AccountsTable),
      matching: find.byType(TextField),
    );
    await tester.enterText(editor, 'Banco do Brasil');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Banco do Brasil (001)').last);
    await tester.pumpAndSettle();
    final saved = store.recordById('accounts', row['id'])!;
    expect(saved['bank_ispb'], '00000000');
    expect(saved['bank_code'], '001');
    expect(saved['bank_logo_asset'], isNotEmpty);
    expect(saved['name'], row['name']);
    expect(saved['type'], row['type']);
    await tester.tap(find.text(saved['bank_name']!));
    await tester.pumpAndSettle();
    final clear = find.descendant(
      of: find.byType(CompositedTransformFollower),
      matching: find.text('Sem instituição'),
    );
    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(store.recordById('accounts', row['id'])!['bank_code'], '');
  });

  testWidgets('toggle separates accounts and cards and clears selection', (
    tester,
  ) async {
    final store = await start(tester);
    expect(find.text('Conta corrente teste'), findsOneWidget);
    expect(find.text('Carteira teste'), findsOneWidget);
    expect(find.text('Investimento teste'), findsOneWidget);
    expect(find.text('Cartão teste'), findsNothing);
    expect(find.text('R\$ 1.234,56'), findsOneWidget);
    final table = tester.widget<AccountsTable>(find.byType(AccountsTable));
    table.onSelected(store.rows('accounts').first, true);
    await tester.pumpAndSettle();
    expect(
      tester.widget<AccountsTable>(find.byType(AccountsTable)).selected,
      hasLength(1),
    );
    await tester.tap(find.text('Cartões'));
    await tester.pumpAndSettle();
    expect(find.text('Cartão teste'), findsOneWidget);
    expect(find.text('Conta corrente teste'), findsNothing);
    expect(
      tester.widget<AccountsTable>(find.byType(AccountsTable)).selected,
      isEmpty,
    );
    expect(find.byTooltip('Adicionar cartão'), findsOneWidget);
    expect(find.byTooltip('Editar cartão'), findsNothing);
    await tester.tap(find.text('Contas'));
    await tester.pumpAndSettle();
    expect(find.text('Conta corrente teste'), findsOneWidget);
    expect(find.text('Cartão teste'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'card form opens directly, validates days, saves and edits details',
    (tester) async {
      final store = await start(tester);
      await tester.tap(find.text('Cartões'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Adicionar cartão'));
      await tester.pumpAndSettle();
      expect(find.byType(CreditCardEditor), findsOneWidget);
      expect(find.byType(BankPickerDialog), findsNothing);
      expect(find.byType(RecordEditor), findsNothing);
      final name = find.widgetWithText(TextFormField, 'Nome do cartão');
      final limit = find.widgetWithText(
        TextFormField,
        'Limite de crédito (opcional)',
      );
      final closing = find.widgetWithText(TextFormField, 'Dia de fechamento');
      final due = find.widgetWithText(TextFormField, 'Dia de vencimento');
      await tester.enterText(name, 'Novo cartão');
      await tester.enterText(limit, '1234567');
      await tester.enterText(closing, '32');
      await tester.enterText(due, '0');
      await tester.pumpAndSettle();
      expect(find.text('Informe um dia entre 1 e 31'), findsNWidgets(2));
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.rows('accounts'), hasLength(4));
      expect(store.rows('credit_card_details'), isEmpty);
      await tester.enterText(closing, '31');
      await tester.enterText(due, '5');
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      final card = store
          .rows('accounts')
          .singleWhere((row) => row['name'] == 'Novo cartão');
      expect(card['type'], 'credit_card');
      final details = store.creditCardDetails(card['id'])!;
      expect(details['credit_limit_cents'], '1234567');
      expect(details['closing_day'], '31');
      expect(details['due_day'], '5');
      expect(find.text('R\$ 12.345,67'), findsOneWidget);
      expect(find.text('Dia 31'), findsOneWidget);
      expect(find.text('Dia 5'), findsOneWidget);
      await tester.tap(find.text('Novo cartão'));
      await tester.pumpAndSettle();
      expect(find.byType(CreditCardEditor), findsNothing);
      final editor = find.descendant(
        of: find.byType(AccountsTable),
        matching: find.byType(TextField),
      );
      expect(editor, findsOneWidget);
      await tester.enterText(editor, 'Cartão atualizado');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(
        store.recordById('accounts', card['id'])!['name'],
        'Cartão atualizado',
      );
      expect(store.creditCardDetails(card['id'])!['closing_day'], '31');
      for (final edit in {r'R$ 12.345,67': '500,00', 'Dia 5': '12'}.entries) {
        await tester.tap(find.text(edit.key));
        await tester.pumpAndSettle();
        await tester.enterText(editor, edit.value);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
      }
      expect(store.rows('accounts'), hasLength(5));
      expect(store.rows('credit_card_details'), hasLength(1));
      expect(store.creditCardDetails(card['id'])!['id'], details['id']);
      expect(find.text('R\$ 500,00'), findsOneWidget);
      expect(find.text('Dia 12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'accounts retain their own form and cancelling a card writes nothing',
    (tester) async {
      final store = await start(tester);
      await tester.tap(find.byTooltip('Adicionar conta'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BankPickerDialog), findsOneWidget);
      await tester.tap(find.text('Outra conta ou carteira'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordEditor), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Saldo inicial'),
        findsOneWidget,
      );
      expect(find.byType(CreditCardEditor), findsNothing);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cartões'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Adicionar cartão'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nome do cartão'),
        'Cancelado',
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(store.rows('accounts'), hasLength(4));
      expect(store.rows('credit_card_details'), isEmpty);
    },
  );
}
