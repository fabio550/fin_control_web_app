import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/installment_purchases.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'purchase starts at 5/12 without fabricating historical account expenses',
    () {
      final store = FinanceStore();
      addTearDown(store.dispose);
      final account = store.save('accounts', {
        'name': 'Conta',
        'type': 'checking',
      });
      final category = store
          .rows('categories')
          .firstWhere((row) => row['type'] == 'expense');
      final service = InstallmentPurchases(store);

      final purchase = service.create(
        description: 'Celular',
        payerName: 'Tia',
        categoryId: category['id']!,
        purchaseDate: DateTime(2026, 7, 1),
        firstDue: DateTime(2026, 7, 31),
        totalCents: 120001,
        count: 12,
        nextNumber: 5,
      );
      final installments = service.installments(purchase['id']!);
      expect(installments.length, 12);
      expect(installments.take(4).every(service.isPaid), isTrue);
      expect(installments.skip(4).every((row) => !service.isPaid(row)), isTrue);
      expect(
        installments
            .map((row) => int.parse(row['amount_cents']!))
            .reduce((a, b) => a + b),
        120001,
      );
      expect(installments[1]['due_date'], '2026-08-31');
      expect(installments[4]['installment_number'], '5');
      expect(store.rows('transactions'), isEmpty);

      final payment = service.pay(
        purchase,
        installments[4],
        accountId: account['id']!,
        date: DateTime(2026, 11, 15),
      );
      expect(
        payment['purchase_group_id'],
        'installment_purchase:${purchase['id']}',
      );
      expect(payment['installment_number'], '5');
      expect(store.rows('transactions'), hasLength(1));
      expect(service.isPaid(service.installments(purchase['id']!)[4]), isTrue);
      expect(
        () => service.pay(
          purchase,
          service.installments(purchase['id']!)[4],
          accountId: account['id']!,
          date: DateTime(2026, 11, 15),
        ),
        throwsFormatException,
      );
    },
  );

  test('editing preserves a paid installment and its linked expense', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    final account = store.save('accounts', {'name': 'Conta', 'type': 'checking'});
    final category = store.rows('categories').firstWhere((row) => row['type'] == 'expense');
    final service = InstallmentPurchases(store);
    final purchase = service.create(
      description: 'Compra', payerName: 'Tia', categoryId: category['id']!,
      purchaseDate: DateTime(2026, 1, 1), firstDue: DateTime(2026, 1, 31),
      totalCents: 12000, count: 12, nextNumber: 1,
    );
    final payment = service.pay(purchase, service.installments(purchase['id']!).first,
      accountId: account['id']!, date: DateTime(2026, 1, 31));

    final updated = service.update(purchase,
      description: 'Notebook', payerName: 'Minha tia', categoryId: category['id']!,
      purchaseDate: DateTime(2026, 1, 1), firstDue: DateTime(2026, 2, 1),
      totalCents: 12000, count: 12, historicalNumbers: {2, 3},
    );
    final installments = service.installments(updated['id']!);
    expect(installments.first['transaction_id'], payment['id']);
    expect(installments.first['status'], 'paid');
    expect(installments[1]['status'], 'historical_paid');
    expect(installments[1]['due_date'], '2026-03-01');
    expect(store.rows('transactions'), hasLength(1));
    expect(store.recordById('transactions', payment['id'])!['description'], contains('Notebook (1/12)'));
    expect(store.recordById('transactions', payment['id'])!['counterparty_name'], 'Minha tia');
    expect(() => service.update(updated,
      description: 'Notebook', payerName: 'Minha tia', categoryId: category['id']!,
      purchaseDate: DateTime(2026, 1, 1), firstDue: DateTime(2026, 2, 1),
      totalCents: 13000, count: 12, historicalNumbers: {2, 3},
    ), throwsFormatException);
  });
}
