import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/loan_analysis.dart';
import 'package:fin_control_web_app/domain/production_section.dart';
import 'package:fin_control_web_app/presentation/pages/records_page.dart';
import 'package:fin_control_web_app/presentation/widgets/dialogs/loan_details_dialog.dart';
import 'package:fin_control_web_app/presentation/widgets/tables/loans_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'loan table opens installments, confirms a suggested payment and refreshes totals',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FinanceStore();
      addTearDown(store.dispose);
      final account = store.save('accounts', {'name': 'Conta principal'});
      final loan = store.save('loan_contracts', {
        'name': 'Meu empréstimo',
        'total_amount_cents': '20000',
        'total_installments': '2',
        'account_id': account['id']!,
      });
      final date = DateTime.now()
          .subtract(const Duration(days: 2))
          .toIso8601String()
          .substring(0, 10);
      final installment = store.save('loan_installments', {
        'loan_id': loan['id']!,
        'installment_number': '1',
        'due_date': date,
        'total_amount_cents': '11000',
        'principal_amount_cents': '10000',
        'interest_amount_cents': '1000',
      });
      store.save('transactions', {
        'account_id': account['id']!,
        'date': date,
        'type': 'expense',
        'amount_cents': '11000',
        'description': 'Pagamento confirmado pelo extrato',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: store,
              builder: (_, _) => RecordsPage(
                section: productionSections.singleWhere(
                  (s) => s.table == 'loan_contracts',
                ),
                store: store,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoansTable), findsOneWidget);
      expect(find.text('0/2'), findsOneWidget);
      await tester.tap(find.text('Meu empréstimo'));
      await tester.pumpAndSettle();
      expect(find.byType(LoanDetailsDialog), findsOneWidget);
      await tester.ensureVisible(find.widgetWithText(TextButton, '1'));
      await tester.tap(find.widgetWithText(TextButton, '1'));
      await tester.pumpAndSettle();
      expect(find.text('Parcela 1 de 2'), findsOneWidget);
      expect(
        find.text('1 possível(is) pagamento(s) encontrado(s)'),
        findsOneWidget,
      );
      await tester.tap(find.text('Vincular pagamento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pagamento confirmado pelo extrato'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar vínculo'));
      await tester.pumpAndSettle();
      expect(find.text('Paga'), findsOneWidget);
      expect(find.text('1 de 2 parcelas pagas'), findsOneWidget);
      expect(LoanAnalysis(store).summarize(loan).paidCents, 11000);
      await tester.ensureVisible(find.widgetWithText(TextButton, '1'));
      await tester.tap(find.widgetWithText(TextButton, '1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Desvincular pagamento'));
      await tester.pumpAndSettle();
      expect(
        store.recordById(
          'loan_installments',
          installment['id'],
        )!['transaction_id'],
        '',
      );
      expect(store.rows('transactions'), hasLength(1));
      expect(find.text('0 de 2 parcelas pagas'), findsOneWidget);
      await tester.tap(find.text('Fechar'));
      await tester.pumpAndSettle();
      expect(find.text('0/2'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'installment form accepts zero interest and persists the schedule',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = FinanceStore();
      addTearDown(store.dispose);
      final loan = store.save('loan_contracts', {
        'name': 'Sem juros',
        'total_amount_cents': '10000',
        'total_installments': '1',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LoanDetailsDialog(store: store, loanId: loan['id']!),
          ),
        ),
      );
      await tester.tap(find.text('Adicionar parcela'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextFormField, 'Vencimento'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Valor total'),
        '10000',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amortização'),
        '10000',
      );
      await tester.tap(find.text('Salvar'));
      await tester.pumpAndSettle();
      expect(store.rows('loan_installments'), hasLength(1));
      expect(
        store.rows('loan_installments').single['interest_amount_cents'],
        '0',
      );
      expect(LoanAnalysis(store).summarize(loan).scheduledRemaining, 10000);
      expect(tester.takeException(), isNull);
    },
  );
}
