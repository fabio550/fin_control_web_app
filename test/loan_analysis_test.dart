import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/loan_analysis.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FinanceStore store;
  late FinanceRecord loan;
  final now = DateTime(2026, 11, 14);
  FinanceRecord installment(
    int number,
    String due, {
    String? payment,
    String status = 'pending',
  }) => store.save('loan_installments', {
    'loan_id': loan['id']!,
    'installment_number': '$number',
    'due_date': due,
    'total_amount_cents': '11000',
    'principal_amount_cents': '10000',
    'interest_amount_cents': '1000',
    'status': status,
    'transaction_id': ?payment,
  });
  FinanceRecord payment({
    String amount = '11000',
    String date = '2026-11-10',
    String type = 'expense',
    String account = '1',
  }) => store.save('transactions', {
    'amount_cents': amount,
    'date': date,
    'type': type,
    'account_id': account,
    'description': 'Parcela do empréstimo',
  });
  LoanSummary summary() => LoanAnalysis(store, now: now).summarize(loan);
  setUp(() {
    store = FinanceStore();
    loan = store.save('loan_contracts', {
      'name': 'Empréstimo',
      'account_id': '1',
      'total_amount_cents': '30000',
      'total_installments': '3',
    });
  });
  tearDown(() => store.dispose());

  test('totals separate principal from interest and identify each paid installment', () {
    final paid = payment();
    installment(1, '2026-10-10', payment: paid['id']);
    installment(2, '2026-11-10');
    installment(3, '2026-12-10');
    final result = summary();
    expect(result.paidCount, 1);
    expect(result.remainingCount, 2);
    expect(result.overdueCount, 1);
    expect(result.paidCents, 11000);
    expect(result.amortizedCents, 10000);
    expect(result.interestPaidCents, 1000);
    expect(result.principalRemaining, 20000);
    expect(result.scheduledRemaining, 22000);
    expect(result.totalInterest, 3000);
    expect(result.nextPending!.number, 2);
    expect(result.installments.first.paid, isTrue);
    expect(result.status, 'Em atraso');
  });

  test('missing schedule does not fabricate installment amounts or future interest', () {
    expect(summary().missingCount, 3);
    expect(summary().scheduledRemaining, isNull);
    expect(summary().totalInterest, isNull);
    expect(summary().paidCount, 0);
    expect(summary().status, 'Detalhamento incompleto');
  });

  test(
    'fully paid only when schedule is complete and every payment is evidenced',
    () {
      for (var i = 1; i <= 3; i++) {
        installment(i, '2026-11-10', payment: payment()['id']);
      }
      expect(summary().status, 'Quitado');
      expect(summary().principalRemaining, 0);
      expect(summary().scheduledRemaining, 0);
      expect(summary().nextPending, isNull);
    },
  );

  test('due today is pending and prior day is overdue', () {
    installment(1, '2026-11-14');
    installment(2, '2026-11-13');
    expect(summary().installments.first.status, 'Pendente');
    expect(summary().overdueCount, 1);
  });

  test('manual paid status without a transaction needs review', () {
    installment(1, '2026-11-10', status: 'paid');
    expect(summary().paidCount, 0);
    expect(summary().reviewCount, 1);
  });

  test(
    'historical installments count as paid without creating transactions',
    () {
      final service = LoanService(store);
      service.saveInstallment(loan, {
        'installment_number': '1',
        'due_date': '2025-01-10',
        'total_amount_cents': '11000',
        'principal_amount_cents': '0',
        'interest_amount_cents': '0',
        'status': 'historical_paid',
      });
      service.saveInstallment(loan, {
        'installment_number': '2',
        'due_date': '2026-11-10',
        'total_amount_cents': '11000',
        'principal_amount_cents': '0',
        'interest_amount_cents': '0',
        'status': 'pending',
      });
      final result = summary();
      expect(result.historicalCount, 1);
      expect(result.paidCount, 1);
      expect(result.paidCents, 0);
      expect(result.principalRemaining, isNull);
      expect(result.installments.first.status, 'Pagamento histórico informado');
      expect(store.rows('transactions'), isEmpty);
      service.setHistoricalPayment(
        result.installments.first.record['id']!,
        historical: false,
      );
      expect(summary().historicalCount, 0);
    },
  );

  test('duplicated links never double count a payment', () {
    final transaction = payment();
    installment(1, '2026-10-10', payment: transaction['id']);
    installment(2, '2026-11-10', payment: transaction['id']);
    expect(summary().paidCents, 0);
    expect(summary().reviewCount, 2);
  });

  test(
    'changed, future, missing and non-expense payments are not treated as paid',
    () {
      final transaction = payment();
      installment(1, '2026-11-10', payment: transaction['id']);
      expect(summary().paidCount, 1);
      for (final change in [
        {'amount_cents': '5000'},
        {'amount_cents': '11000', 'type': 'income'},
        {'type': 'expense', 'date': '2026-12-10'},
        {'date': '2026-11-10', 'deleted_at': '2026-11-12'},
      ]) {
        store.save('transactions', change, id: transaction['id']);
        expect(summary().paidCount, 0);
        expect(summary().reviewCount, 1);
      }
    },
  );

  test('suggestions require amount, account and nearby date; manual search allows another account', () {
    final row = installment(1, '2026-11-10');
    final match = payment();
    final otherAccount = payment(account: '2');
    final early = payment(date: '2026-10-10');
    payment(type: 'income');
    payment(amount: '9999');
    payment(date: '2026-12-10');
    final analysis = LoanAnalysis(store, now: now);
    expect(analysis.candidates(loan, row).map((row) => row['id']), [
      match['id'],
    ]);
    expect(
      analysis
          .candidates(loan, row, suggestedOnly: false)
          .map((row) => row['id']),
      containsAll([match['id'], otherAccount['id'], early['id']]),
    );
    expect(row['transaction_id'], isNull);
  });

  test(
    'service rejects duplicate numbering and inconsistent monetary breakdown',
    () {
      final row = installment(1, '2026-11-10');
      final service = LoanService(store);
      expect(
        () =>
            service.saveInstallment(loan, {...row, 'installment_number': '1'}),
        throwsFormatException,
      );
      expect(
        () => service.saveInstallment(loan, {
          ...row,
          'installment_number': '2',
          'interest_amount_cents': '0',
        }),
        throwsFormatException,
      );
      expect(store.rows('loan_installments'), hasLength(1));
    },
  );

  test(
    'link revalidation prevents reuse and unlink preserves the transaction',
    () {
      final first = installment(1, '2026-11-10');
      final second = installment(2, '2026-11-10');
      final transaction = payment(date: '2020-01-01');
      final service = LoanService(store);
      service.linkPayment(first['id']!, transaction['id']!);
      expect(
        () => service.linkPayment(second['id']!, transaction['id']!),
        throwsFormatException,
      );
      service.unlinkPayment(first['id']!);
      expect(store.recordById('transactions', transaction['id']), isNotNull);
      expect(
        store.recordById('loan_installments', first['id'])!['status'],
        'pending',
      );
      service.linkPayment(second['id']!, transaction['id']!);
      expect(
        store.recordById('loan_installments', second['id'])!['transaction_id'],
        transaction['id'],
      );
    },
  );
}
