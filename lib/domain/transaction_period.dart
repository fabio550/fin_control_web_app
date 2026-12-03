enum TransactionPeriod { all, month, week, day }

class TransactionPeriodSelection {
  const TransactionPeriodSelection(this.period, this.anchor);
  final TransactionPeriod period;
  final DateTime anchor;

  DateTime get start => switch (period) {
    TransactionPeriod.month => DateTime(anchor.year, anchor.month),
    TransactionPeriod.week => DateTime(
      anchor.year,
      anchor.month,
      anchor.day - anchor.weekday + 1,
    ),
    _ => DateTime(anchor.year, anchor.month, anchor.day),
  };

  DateTime get end => switch (period) {
    TransactionPeriod.month => DateTime(anchor.year, anchor.month + 1),
    TransactionPeriod.week => DateTime(start.year, start.month, start.day + 7),
    _ => DateTime(anchor.year, anchor.month, anchor.day + 1),
  };

  bool contains(String? value) {
    if (period == TransactionPeriod.all) return true;
    final date = parseTransactionDate(value);
    if (date == null) return false;
    return !date.isBefore(start) && date.isBefore(end);
  }

  TransactionPeriodSelection move(int direction) =>
      TransactionPeriodSelection(period, switch (period) {
        TransactionPeriod.month => DateTime(
          anchor.year,
          anchor.month + direction,
        ),
        TransactionPeriod.week => DateTime(
          anchor.year,
          anchor.month,
          anchor.day + 7 * direction,
        ),
        _ => DateTime(anchor.year, anchor.month, anchor.day + direction),
      });

  String get label {
    const months = [
      'Janeiro',
      'Fevereiro',
      'Março',
      'Abril',
      'Maio',
      'Junho',
      'Julho',
      'Agosto',
      'Setembro',
      'Outubro',
      'Novembro',
      'Dezembro',
    ];
    return switch (period) {
      TransactionPeriod.all => 'Todo o período',
      TransactionPeriod.month =>
        '${months[anchor.month - 1]} de ${anchor.year}',
      TransactionPeriod.week =>
        '${formatDate(start)} a ${formatDate(DateTime(end.year, end.month, end.day - 1))}',
      TransactionPeriod.day => formatDate(anchor),
    };
  }
}

String formatDate(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

DateTime? parseTransactionDate(String? value) {
  if (value == null || value.length != 10) return null;
  final date = DateTime.tryParse(value);
  if (date == null || date.toIso8601String().substring(0, 10) != value) {
    return null;
  }
  return date;
}
