import 'package:fin_control_web_app/domain/transaction_period.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Month boundaries include leap day and exclude the next month', () {
    final period = TransactionPeriodSelection(
      TransactionPeriod.month,
      DateTime(2024, 2, 15),
    );
    expect(period.contains('2024-02-01'), isTrue);
    expect(period.contains('2024-02-29'), isTrue);
    expect(period.contains('2024-03-01'), isFalse);
    expect(period.contains('2024-02-30'), isFalse);
    expect(period.move(-1).label, 'Janeiro de 2024');
    expect(
      TransactionPeriodSelection(
        TransactionPeriod.month,
        DateTime(2026, 12, 31),
      ).move(1).label,
      'Janeiro de 2027',
    );
  });

  test('Weeks run Monday through Sunday across year boundaries', () {
    final period = TransactionPeriodSelection(
      TransactionPeriod.week,
      DateTime(2027, 1, 1),
    );
    expect(period.label, '28/12/2026 a 03/01/2027');
    expect(period.contains('2026-12-28'), isTrue);
    expect(period.contains('2027-01-03'), isTrue);
    expect(period.contains('2027-01-04'), isFalse);
    expect(period.move(1).start, DateTime(2027, 1, 4));
  });

  test('Day filter excludes other dates; all retains undated candidates for correction', () {
    final day = TransactionPeriodSelection(
      TransactionPeriod.day,
      DateTime(2026, 11, 14),
    );
    expect(day.contains('2026-11-14'), isTrue);
    expect(day.contains('2026-11-13'), isFalse);
    expect(day.contains(null), isFalse);
    expect(
      TransactionPeriodSelection(
        TransactionPeriod.all,
        day.anchor,
      ).contains(''),
      isTrue,
    );
  });
}
