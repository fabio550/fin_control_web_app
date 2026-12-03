import 'dart:convert';

import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/liabilities_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'exports only active liabilities with typed amounts and linked payments',
    () {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final account = store.save('accounts', {
        'name': 'Conta principal',
        'type': 'checking',
      });
      final category = store
          .rows('categories')
          .firstWhere((row) => row['type'] == 'expense');
      final loan = store.save('loan_contracts', {
        'name': 'Alfa',
        'type': 'consigned_loan',
        'account_id': account['id']!,
        'total_amount_cents': '120000',
        'total_installments': '12',
      });
      final payment = store.save('transactions', {
        'description': 'Parcela paga',
        'date': '2026-11-10',
        'amount_cents': '10000',
        'type': 'expense',
        'account_id': account['id']!,
      });
      store.save('loan_installments', {
        'loan_id': loan['id']!,
        'installment_number': '1',
        'due_date': '2026-11-10',
        'total_amount_cents': '10000',
        'status': 'paid',
        'transaction_id': payment['id']!,
      });
      final purchase = store.save('installment_purchases', {
        'description': 'Atacadão III',
        'payer_name': 'Tia',
        'category_id': category['id']!,
        'total_amount_cents': '30000',
        'total_installments': '3',
        'projection_group': 'atacadao',
      });
      store.save('purchase_installments', {
        'purchase_id': purchase['id']!,
        'installment_number': '2',
        'due_date': '2026-12-20',
        'amount_cents': '10000',
        'status': 'pending',
      });
      store.save('recurring_transactions', {
        'description': 'Internet',
        'type': 'expense',
        'frequency': 'monthly',
        'amount_cents': '8990',
        'account_id': account['id']!,
        'category_id': category['id']!,
        'next_due_date': '2026-12-10',
        'is_active': 'true',
      });
      store.save('transactions', {
        'description': 'Movimentação fora do escopo',
        'date': '2026-11-12',
        'amount_cents': '999999',
        'type': 'expense',
      });

      final json = buildLiabilitiesExportJson(
        store,
        now: DateTime.utc(2026, 11, 15),
      );
      final data = jsonDecode(json) as Map<String, dynamic>;
      expect(data['format'], 'fin_control_liabilities');
      expect(data['amount_unit'], 'cents');
      final loans = data['loans'] as List;
      final exportedLoan = loans.single as Map<String, dynamic>;
      expect(exportedLoan['type_label'], 'Consignado');
      expect(exportedLoan['total_amount_cents'], 120000);
      final exportedPayment =
          (exportedLoan['installments'] as List).single['payment'];
      expect(exportedPayment['amount_cents'], 10000);
      expect(exportedPayment['account_name'], 'Conta principal');
      final exportedPurchase = (data['installment_purchases'] as List).single;
      expect(exportedPurchase['projection_group'], 'atacadao');
      expect(exportedPurchase['installments'].single['installment_number'], 2);
      final exportedRecurring = (data['recurring_transactions'] as List).single;
      expect(exportedRecurring['amount_cents'], 8990);
      expect(exportedRecurring['frequency_label'], 'Mensal');
      expect(json, isNot(contains('Movimentação fora do escopo')));
    },
  );
}
