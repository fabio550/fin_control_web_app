import 'transaction_period.dart';

String? validateRecurrenceValues(Map<String, String> values) {
  if ((values['description'] ?? '').trim().isEmpty) {
    return 'Informe a descrição.';
  }
  if (!{'income', 'expense'}.contains(values['type'])) {
    return 'Selecione receita ou despesa.';
  }
  final amount = int.tryParse(values['amount_cents'] ?? '');
  if (amount == null || amount <= 0) return 'Informe um valor maior que zero.';
  if (!{'weekly', 'monthly', 'yearly'}.contains(values['frequency'])) {
    return 'Selecione a frequência.';
  }
  final next = parseTransactionDate(values['next_due_date']);
  if (next == null) return 'Informe o próximo vencimento.';
  final endText = values['end_date'] ?? '';
  if (endText.isNotEmpty) {
    final end = parseTransactionDate(endText);
    if (end == null || (values['is_active'] != 'false' && end.isBefore(next))) {
      return 'A data final deve ser igual ou posterior ao próximo vencimento.';
    }
  }
  return null;
}

Map<String, String> recurrenceFromTransaction(
  Map<String, String> transaction, {
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final source = parseTransactionDate(transaction['date']) ?? today;
  DateTime inMonth(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, source.day.clamp(1, last));
  }

  var next = inMonth(source.year, source.month + 1);
  if (next.isBefore(today)) {
    next = inMonth(today.year, today.month);
    if (next.isBefore(today)) next = inMonth(today.year, today.month + 1);
  }
  return {
    for (final key in [
      'description',
      'amount_cents',
      'type',
      'account_id',
      'category_id',
      'counterparty_id',
    ])
      key: transaction[key] ?? '',
    'frequency': 'monthly',
    'next_due_date': next.toIso8601String().substring(0, 10),
    'end_date': '',
    'is_active': 'true',
  };
}
