import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Compare repeated reference lookups over 5000 records', () {
    final store = FinanceStore();
    addTearDown(store.dispose);
    for (var index = 0; index < 5000; index++) {
      store.save('accounts', {'name': 'Conta $index'});
    }
    final records = store.rows('accounts');
    final ids = [for (final row in records) row['id']!];
    var baselineChecksum = 0;
    final baseline = Stopwatch()..start();
    for (var index = 0; index < 10000; index++) {
      final id = ids[index % ids.length];
      // Previous implementation: copy rows, then scan for each reference.
      for (final row in List<FinanceRecord>.unmodifiable(records)) {
        if (row['id'] == id) {
          baselineChecksum += FinanceStore.recordTitle(row).length;
          break;
        }
      }
    }
    baseline.stop();
    var indexedChecksum = 0;
    final indexed = Stopwatch()..start();
    for (var index = 0; index < 10000; index++) {
      indexedChecksum += store
          .referenceLabel('accounts', ids[index % ids.length])
          .length;
    }
    indexed.stop();
    expect(indexedChecksum, baselineChecksum);
    // Informational only: timing depends on the host, so no flaky threshold.
    // ignore: avoid_print
    print(
      '10000 lookups / 5000 records: linear=${baseline.elapsedMicroseconds}us indexed=${indexed.elapsedMicroseconds}us',
    );
  });
}
