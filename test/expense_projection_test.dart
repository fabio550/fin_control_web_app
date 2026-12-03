import 'package:fin_control_web_app/application/expense_projection.dart';
import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('projects monthly unpaid liabilities and active recurring expenses', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final loan = store.save('loan_contracts', {'name': 'Banco'});
    final consignedLoan = store.save('loan_contracts', {
      'name': 'Consignado',
      'type': 'consigned_loan',
    });
    final purchase = store.save('installment_purchases', {
      'description': 'Compra',
    });
    final atacadao = store.save('installment_purchases', {
      'description': 'Parcelamento de fatura',
      'projection_group': 'atacadao',
    });
    final paidTransaction = store.save('transactions', {
      'description': 'Pagamento',
      'date': '2026-10-10',
      'type': 'expense',
      'amount_cents': '3000',
    });
    store.save('loan_installments', {
      'loan_id': loan['id']!,
      'due_date': '2026-10-20',
      'total_amount_cents': '9000',
      'status': 'pending',
    });
    store.save('loan_installments', {
      'loan_id': loan['id']!,
      'due_date': '2026-12-20',
      'total_amount_cents': '10000',
      'status': 'pending',
    });
    store.save('loan_installments', {
      'loan_id': consignedLoan['id']!,
      'due_date': '2026-12-20',
      'total_amount_cents': '7000',
      'status': 'pending',
    });
    store.save('loan_installments', {
      'loan_id': loan['id']!,
      'due_date': '2026-11-20',
      'total_amount_cents': '2000',
      'status': 'historical_paid',
    });
    store.save('loan_installments', {
      'loan_id': loan['id']!,
      'due_date': '2026-11-20',
      'total_amount_cents': '3000',
      'status': 'paid',
      'transaction_id': paidTransaction['id']!,
    });
    store.save('purchase_installments', {
      'purchase_id': purchase['id']!,
      'due_date': '2026-11-25',
      'amount_cents': '5000',
      'status': 'pending',
    });
    store.save('purchase_installments', {
      'purchase_id': purchase['id']!,
      'due_date': '2027-01-25',
      'amount_cents': '6000',
      'status': 'pending',
    });
    store.save('purchase_installments', {
      'purchase_id': atacadao['id']!,
      'due_date': '2026-12-25',
      'amount_cents': '3000',
      'status': 'pending',
    });
    store.save('recurring_transactions', {
      'description': 'Conta fixa',
      'type': 'expense',
      'frequency': 'monthly',
      'next_due_date': '2026-11-10',
      'end_date': '2027-01-10',
      'amount_cents': '2000',
      'is_active': 'true',
    });
    store.save('recurring_transactions', {
      'description': 'Cancelada',
      'type': 'expense',
      'frequency': 'monthly',
      'next_due_date': '2026-11-10',
      'amount_cents': '50000',
      'is_active': 'false',
    });
    final alreadyPaid = store.save('recurring_transactions', {
      'description': 'Conta já paga',
      'type': 'expense',
      'frequency': 'monthly',
      'next_due_date': '2026-11-10',
      'end_date': '2026-11-10',
      'amount_cents': '1000',
      'is_active': 'true',
    });
    store.save('transactions', {
      'date': '2026-11-10',
      'recurring_id': alreadyPaid['id']!,
    }, id: paidTransaction['id']);

    final projection = projectExpenses(store, now: DateTime(2026, 11, 15));
    expect(projection.months, hasLength(12));
    expect(projection.months[0].loansCents, 9000);
    expect(projection.months[0].purchasesCents, 5000);
    expect(projection.months[0].recurringCents, 2000);
    expect(projection.months[1].loansCents, 10000);
    expect(projection.months[1].consignedLoansCents, 7000);
    expect(projection.months[1].atacadaoPurchasesCents, 3000);
    expect(projection.months[1].totalCents, 22000);
    expect(
      projection.months[1].visibleTotalCents(includeConsigned: false),
      15000,
    );
    expect(
      projection.months[1].visibleTotalCents(
        includeConsigned: true,
        includeAtacadao: false,
      ),
      19000,
    );
    expect(
      projection.months[1].visibleTotalCents(
        includeConsigned: false,
        includeAtacadao: false,
      ),
      12000,
    );
    expect(projection.months[2].totalCents, 8000);
    expect(projection.months[3].totalCents, 0);
    expect(projection.totalCents, 46000);
  });
}
