import 'package:fin_control_web_app/application/finance_store.dart';
import 'package:fin_control_web_app/application/document_extraction.dart';
import 'package:fin_control_web_app/application/statement_import.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Backend result preserves OFX id and invoice installment metadata', () {
    final result = DocumentExtraction.fromJson({
      'file_hash': 'hash',
      'text': 'OFX',
      'ocr_pages': 0,
      'warnings': <String>[],
      'lines': [
        {
          'line': 1,
          'description': 'Compra 03/12',
          'date': '2026-11-13',
          'cents': 2590,
          'type': 'expense',
          'external_id': 'bank-1',
          'installment_number': 3,
          'installment_total': 12,
          'error': null,
        },
      ],
    });
    final line = result.lines.single;
    expect(line.fingerprint('1'), '1|bank-1');
    expect(line.toRecord('2', 'ofx_statement')['installment_number'], '3');
    expect(line.toRecord('2', 'ofx_statement')['installment_total'], '12');
  });

  test('Records update in place and referenced accounts cannot be deleted', () {
    final store = FinanceStore();
    final account = store.save('accounts', {
      'name': 'Conta',
      'type': 'checking',
    });
    store.save('accounts', {'name': 'Renomeada'}, id: account['id']);
    expect(store.rows('accounts'), hasLength(1));
    expect(store.rows('accounts').first['currency'], 'BRL');
    store.save('transactions', {
      'account_id': account['id']!,
      'description': 'Compra',
    });
    expect(store.delete('accounts', account['id']!), isNotNull);
    expect(store.rows('accounts'), hasLength(1));
    store.dispose();
  });

  test(
    'Money conversion keeps integer cents and rejects ambiguous precision',
    () {
      expect(parseMoney('1.234,56'), 123456);
      expect(parseMoney('-0,01'), -1);
      expect(parseMoney('1.001'), isNull);
      expect(formatMoney('-123456'), '-R\$ 1.234,56');
    },
  );
}
