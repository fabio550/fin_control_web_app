import 'finance_store.dart';

class ExpenseProjectionMonth {
  const ExpenseProjectionMonth(
    this.month,
    this.loansCents,
    this.purchasesCents,
    this.recurringCents, {
    this.consignedLoansCents = 0,
    this.atacadaoPurchasesCents = 0,
  });

  final DateTime month;
  final int loansCents;
  final int purchasesCents;
  final int recurringCents;
  final int consignedLoansCents;
  final int atacadaoPurchasesCents;

  int get totalCents =>
      visibleTotalCents(includeConsigned: true, includeAtacadao: true);

  int visibleTotalCents({
    required bool includeConsigned,
    bool includeAtacadao = true,
  }) =>
      loansCents +
      purchasesCents +
      recurringCents +
      (includeConsigned ? consignedLoansCents : 0) +
      (includeAtacadao ? atacadaoPurchasesCents : 0);
}

class ExpenseProjection {
  const ExpenseProjection(this.months);

  final List<ExpenseProjectionMonth> months;

  int get totalCents => months.fold(0, (sum, month) => sum + month.totalCents);
}

ExpenseProjection projectExpenses(
  FinanceStore store, {
  DateTime? now,
  int monthCount = 12,
}) {
  assert(monthCount > 0);
  final today = now ?? DateTime.now();
  final firstMonth = DateTime(today.year, today.month);
  final end = DateTime(firstMonth.year, firstMonth.month + monthCount);
  final loans = List<int>.filled(monthCount, 0);
  final consignedLoans = List<int>.filled(monthCount, 0);
  final purchases = List<int>.filled(monthCount, 0);
  final atacadaoPurchases = List<int>.filled(monthCount, 0);
  final recurring = List<int>.filled(monthCount, 0);

  int? monthIndex(DateTime due, {bool carryOverdue = false}) {
    if (due.isBefore(firstMonth)) return carryOverdue ? 0 : null;
    if (!due.isBefore(end)) return null;
    return (due.year - firstMonth.year) * 12 + due.month - firstMonth.month;
  }

  DateTime? date(String? value) {
    if (value == null || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  bool hasPayment(FinanceRecord row) {
    final id = row['transaction_id'];
    return id != null &&
        id.isNotEmpty &&
        store.recordById('transactions', id) != null;
  }

  final activeLoans = {
    for (final row in store.rows('loan_contracts')) row['id']: row,
  };
  for (final row in store.rows('loan_installments')) {
    final loan = activeLoans[row['loan_id']];
    if (loan == null || row['status'] == 'historical_paid' || hasPayment(row)) {
      continue;
    }
    final due = date(row['due_date']);
    final amount = int.tryParse(row['total_amount_cents'] ?? '') ?? 0;
    if (due == null || amount <= 0) continue;
    final index = monthIndex(due, carryOverdue: true);
    if (index != null) {
      if (loan['type'] == 'consigned_loan') {
        consignedLoans[index] += amount;
      } else {
        loans[index] += amount;
      }
    }
  }

  final activePurchases = {
    for (final row in store.rows('installment_purchases')) row['id']: row,
  };
  for (final row in store.rows('purchase_installments')) {
    final purchase = activePurchases[row['purchase_id']];
    if (purchase == null ||
        row['status'] == 'historical_paid' ||
        hasPayment(row)) {
      continue;
    }
    final due = date(row['due_date']);
    final amount = int.tryParse(row['amount_cents'] ?? '') ?? 0;
    if (due == null || amount <= 0) continue;
    final index = monthIndex(due, carryOverdue: true);
    if (index != null) {
      if (purchase['projection_group'] == 'atacadao') {
        atacadaoPurchases[index] += amount;
      } else {
        purchases[index] += amount;
      }
    }
  }

  DateTime monthFrom(DateTime anchor, int offset) {
    final month = DateTime(anchor.year, anchor.month + offset);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, anchor.day.clamp(1, lastDay));
  }

  DateTime yearFrom(DateTime anchor, int offset) {
    final year = anchor.year + offset;
    final lastDay = DateTime(year, anchor.month + 1, 0).day;
    return DateTime(year, anchor.month, anchor.day.clamp(1, lastDay));
  }

  final paidRecurringMonths = <(String, int, int), int>{};
  for (final transaction in store.rows('transactions')) {
    final recurringId = transaction['recurring_id'];
    final paidAt = date(transaction['date']);
    if (transaction['type'] != 'expense' ||
        recurringId == null ||
        recurringId.isEmpty ||
        paidAt == null) {
      continue;
    }
    final key = (recurringId, paidAt.year, paidAt.month);
    paidRecurringMonths[key] = (paidRecurringMonths[key] ?? 0) + 1;
  }

  for (final row in store.rows('recurring_transactions')) {
    if (row['type'] != 'expense' || row['is_active'] == 'false') continue;
    final anchor = date(row['next_due_date']);
    final last = date(row['end_date']);
    final amount = int.tryParse(row['amount_cents'] ?? '') ?? 0;
    if (anchor == null ||
        amount <= 0 ||
        (last != null && last.isBefore(firstMonth))) {
      continue;
    }
    final frequency = row['frequency'];
    if (!{'monthly', 'weekly', 'yearly'}.contains(frequency)) continue;
    var occurrence = 0;
    while (true) {
      final due = switch (frequency) {
        'weekly' => anchor.add(Duration(days: occurrence * 7)),
        'yearly' => yearFrom(anchor, occurrence),
        _ => monthFrom(anchor, occurrence),
      };
      if (!due.isBefore(end) || (last != null && due.isAfter(last))) break;
      final index = monthIndex(due);
      if (index != null) {
        final key = (row['id']!, due.year, due.month);
        final paidCount = paidRecurringMonths[key] ?? 0;
        if (paidCount > 0) {
          paidRecurringMonths[key] = paidCount - 1;
        } else {
          recurring[index] += amount;
        }
      }
      occurrence++;
      // Protect against malformed dates without affecting the 12-month horizon.
      if (occurrence > 1200) break;
    }
  }

  return ExpenseProjection([
    for (var i = 0; i < monthCount; i++)
      ExpenseProjectionMonth(
        DateTime(firstMonth.year, firstMonth.month + i),
        loans[i],
        purchases[i],
        recurring[i],
        consignedLoansCents: consignedLoans[i],
        atacadaoPurchasesCents: atacadaoPurchases[i],
      ),
  ]);
}
