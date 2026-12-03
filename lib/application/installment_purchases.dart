import 'finance_store.dart';

class InstallmentPurchases {
  InstallmentPurchases(this.store);

  final FinanceStore store;

  List<FinanceRecord> installments(String purchaseId) =>
      store
          .rows('purchase_installments')
          .where((row) => row['purchase_id'] == purchaseId)
          .toList()
        ..sort(
          (a, b) =>
              int.parse(a['installment_number']!)
                  .compareTo(int.parse(b['installment_number']!)),
        );

  bool isPaid(FinanceRecord installment) =>
      installment['status'] == 'historical_paid' ||
      ((installment['transaction_id'] ?? '').isNotEmpty &&
          store.recordById('transactions', installment['transaction_id']) !=
              null);

  static DateTime monthlyDue(DateTime first, int offset) {
    final month = DateTime(first.year, first.month + offset, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, first.day.clamp(1, lastDay));
  }

  FinanceRecord create({
    required String description,
    required String payerName,
    required String categoryId,
    required DateTime purchaseDate,
    required DateTime firstDue,
    required int totalCents,
    required int count,
    required int nextNumber,
  }) {
    if (description.trim().isEmpty || payerName.trim().isEmpty) {
      throw const FormatException('Informe a compra e a pessoa a reembolsar.');
    }
    if (store.recordById('categories', categoryId)?['type'] != 'expense') {
      throw const FormatException('Selecione uma categoria de despesa.');
    }
    final purchaseDay = DateTime(
      purchaseDate.year,
      purchaseDate.month,
      purchaseDate.day,
    );
    final firstDueDay = DateTime(firstDue.year, firstDue.month, firstDue.day);
    if (totalCents < 1 ||
        count < 2 ||
        count > 120 ||
        totalCents < count ||
        nextNumber < 1 ||
        nextNumber > count + 1 ||
        firstDueDay.isBefore(purchaseDay)) {
      throw const FormatException(
        'Confira valor, datas e número das parcelas.',
      );
    }
    String iso(DateTime date) => date.toIso8601String().substring(0, 10);
    final purchase = store.save('installment_purchases', {
      'description': description.trim(),
      'payer_name': payerName.trim(),
      'category_id': categoryId,
      'purchase_date': iso(purchaseDate),
      'total_amount_cents': '$totalCents',
      'total_installments': '$count',
    });
    final base = totalCents ~/ count;
    final remainder = totalCents % count;
    for (var number = 1; number <= count; number++) {
      store.save('purchase_installments', {
        'purchase_id': purchase['id']!,
        'installment_number': '$number',
        'due_date': iso(monthlyDue(firstDue, number - 1)),
        'amount_cents': '${base + (number <= remainder ? 1 : 0)}',
        'status': number < nextNumber ? 'historical_paid' : 'pending',
        'transaction_id': '',
      });
    }
    return purchase;
  }

  FinanceRecord update(
    FinanceRecord purchase, {
    required String description,
    required String payerName,
    required String categoryId,
    required DateTime purchaseDate,
    required DateTime firstDue,
    required int totalCents,
    required int count,
    required Set<int> historicalNumbers,
  }) {
    if (store.recordById('installment_purchases', purchase['id']) == null) {
      throw const FormatException('Compra parcelada não encontrada.');
    }
    if (description.trim().isEmpty || payerName.trim().isEmpty) {
      throw const FormatException('Informe a compra e a pessoa a reembolsar.');
    }
    if (store.recordById('categories', categoryId)?['type'] != 'expense') {
      throw const FormatException('Selecione uma categoria de despesa.');
    }
    final purchaseDay = DateTime(
      purchaseDate.year,
      purchaseDate.month,
      purchaseDate.day,
    );
    final dueDay = DateTime(firstDue.year, firstDue.month, firstDue.day);
    if (totalCents < count ||
        count < 2 ||
        count > 120 ||
        dueDay.isBefore(purchaseDay)) {
      throw const FormatException(
        'Confira valor, datas e número das parcelas.',
      );
    }
    final existing = installments(purchase['id']!);
    final hasPayments = existing.any(
      (row) =>
          (row['transaction_id'] ?? '').isNotEmpty &&
          store.recordById('transactions', row['transaction_id']) != null,
    );
    if (hasPayments &&
        (totalCents != int.parse(purchase['total_amount_cents']!) ||
            count != int.parse(purchase['total_installments']!))) {
      throw const FormatException(
        'O valor total e a quantidade de parcelas não podem mudar após um repasse. Edite os dados e vencimentos restantes.',
      );
    }
    String iso(DateTime date) => date.toIso8601String().substring(0, 10);
    final updated = store.save('installment_purchases', {
      'description': description.trim(),
      'payer_name': payerName.trim(),
      'category_id': categoryId,
      'purchase_date': iso(purchaseDate),
      'total_amount_cents': '$totalCents',
      'total_installments': '$count',
    }, id: purchase['id']);
    final byNumber = {
      for (final row in existing) int.parse(row['installment_number']!): row,
    };
    final base = totalCents ~/ count;
    final remainder = totalCents % count;
    for (var number = 1; number <= count; number++) {
      final previous = byNumber[number];
      final transactionId = previous?['transaction_id'] ?? '';
      final linked =
          transactionId.isNotEmpty &&
          store.recordById('transactions', transactionId) != null;
      store.save('purchase_installments', {
        'purchase_id': updated['id']!,
        'installment_number': '$number',
        'due_date': iso(monthlyDue(firstDue, number - 1)),
        'amount_cents': '${base + (number <= remainder ? 1 : 0)}',
        'status': linked
            ? 'paid'
            : historicalNumbers.contains(number)
            ? 'historical_paid'
            : 'pending',
        'transaction_id': linked ? transactionId : '',
      }, id: previous?['id']);
      if (linked) {
        store.save('transactions', {
          'description':
              '${updated['description']} ($number/$count) — repasse para ${updated['payer_name']}',
          'category_id': categoryId,
          'counterparty_name': updated['payer_name']!,
        }, id: transactionId);
      }
    }
    final timestamp = DateTime.now().toUtc().toIso8601String();
    for (final previous in existing.where(
      (row) => int.parse(row['installment_number']!) > count,
    )) {
      store.save('purchase_installments', {
        'deleted_at': timestamp,
      }, id: previous['id']);
    }
    return updated;
  }

  void setHistorical(FinanceRecord installment, bool historical) {
    if ((installment['transaction_id'] ?? '').isNotEmpty) {
      throw const FormatException(
        'Esta parcela já tem uma movimentação vinculada.',
      );
    }
    store.save('purchase_installments', {
      'status': historical ? 'historical_paid' : 'pending',
    }, id: installment['id']);
  }

  FinanceRecord pay(
    FinanceRecord purchase,
    FinanceRecord installment, {
    required String accountId,
    required DateTime date,
  }) {
    if (isPaid(installment)) {
      throw const FormatException('Esta parcela já está quitada.');
    }
    final account = store.recordById('accounts', accountId);
    if (account == null || account['type'] == 'credit_card') {
      throw const FormatException('Selecione a conta usada no repasse.');
    }
    final number = installment['installment_number']!;
    final total = purchase['total_installments']!;
    final transaction = store.save('transactions', {
      'date': date.toIso8601String().substring(0, 10),
      'description':
          '${purchase['description']} ($number/$total) — repasse para ${purchase['payer_name']}',
      'amount_cents': installment['amount_cents']!,
      'type': 'expense',
      'account_id': accountId,
      'category_id': purchase['category_id']!,
      'counterparty_name': purchase['payer_name']!,
      'payment_method': 'Repasse de compra parcelada',
      'purchase_group_id': 'installment_purchase:${purchase['id']}',
      'installment_number': number,
      'installment_total': total,
      'source_origin': 'manual',
    });
    store.save('purchase_installments', {
      'status': 'paid',
      'transaction_id': transaction['id']!,
    }, id: installment['id']);
    return transaction;
  }

  void delete(FinanceRecord purchase) {
    final timestamp = DateTime.now().toUtc().toIso8601String();
    for (final installment in installments(purchase['id']!)) {
      store.save('purchase_installments', {
        'deleted_at': timestamp,
      }, id: installment['id']);
    }
    store.save('installment_purchases', {
      'deleted_at': timestamp,
    }, id: purchase['id']);
  }
}
