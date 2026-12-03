import 'dart:convert';

import '../domain/production_section.dart';
import '../domain/schema.g.dart';
import 'finance_store.dart';

Map<String, Object?> buildLiabilitiesExport(
  FinanceStore store, {
  DateTime? now,
}) {
  final exportedAt = (now ?? DateTime.now()).toUtc().toIso8601String();

  Map<String, Object?> typedRecord(String table, FinanceRecord row) {
    final columns = {
      for (final column in schemaTables[table] ?? const <SchemaColumn>[])
        column.key: column,
    };
    final result = <String, Object?>{};
    for (final entry in row.entries) {
      if (entry.value.isEmpty || entry.key == 'deleted_at') continue;
      final type = columns[entry.key]?.type ?? '';
      result[entry.key] = switch (type) {
        'integer' || 'bigint' => int.tryParse(entry.value) ?? entry.value,
        'boolean' => entry.value == 'true',
        _ when type.startsWith('decimal') =>
          num.tryParse(entry.value.replaceAll(',', '.')) ?? entry.value,
        _ => entry.value,
      };
    }
    return result;
  }

  List<String> categoryPath(String? id) => [
    for (final category in store.categoryPath(id)) category['name'] ?? '',
  ];

  Map<String, Object?>? linkedPayment(String? id) {
    final payment = store.recordById('transactions', id);
    if (payment == null) return null;
    return {
      for (final key in [
        'id',
        'date',
        'description',
        'amount_cents',
        'type',
        'account_id',
        'payment_method',
      ])
        if ((payment[key] ?? '').isNotEmpty)
          key: typedRecord('transactions', payment)[key],
      'account_name': store.referenceLabel('accounts', payment['account_id']),
    };
  }

  final loanInstallments = store.rows('loan_installments');
  final purchaseInstallments = store.rows('purchase_installments');
  List<FinanceRecord> sortedInstallments(List<FinanceRecord> rows) =>
      rows.toList()..sort(
        (a, b) => (int.tryParse(a['installment_number'] ?? '') ?? 0).compareTo(
          int.tryParse(b['installment_number'] ?? '') ?? 0,
        ),
      );

  final loans = [
    for (final loan in store.rows('loan_contracts'))
      {
        ...typedRecord('loan_contracts', loan),
        'type_label':
            fieldOptions('loan_contracts', 'type')[loan['type']] ??
            loan['type'],
        'account_name': store.referenceLabel('accounts', loan['account_id']),
        'installments': [
          for (final row in sortedInstallments(
            loanInstallments
                .where((row) => row['loan_id'] == loan['id'])
                .toList(),
          ))
            {
              ...typedRecord('loan_installments', row),
              'payment': linkedPayment(row['transaction_id']),
            },
        ],
      },
  ];
  final purchases = [
    for (final purchase in store.rows('installment_purchases'))
      {
        ...typedRecord('installment_purchases', purchase),
        'category_path': categoryPath(purchase['category_id']),
        'installments': [
          for (final row in sortedInstallments(
            purchaseInstallments
                .where((row) => row['purchase_id'] == purchase['id'])
                .toList(),
          ))
            {
              ...typedRecord('purchase_installments', row),
              'payment': linkedPayment(row['transaction_id']),
            },
        ],
      },
  ];
  final recurring = [
    for (final row in store.rows('recurring_transactions'))
      {
        ...typedRecord('recurring_transactions', row),
        'account_name': store.referenceLabel('accounts', row['account_id']),
        'category_path': categoryPath(row['category_id']),
        if ((row['counterparty_id'] ?? '').isNotEmpty)
          'counterparty_name': store.referenceLabel(
            'counterparties',
            row['counterparty_id'],
          ),
        'frequency_label':
            fieldOptions(
              'recurring_transactions',
              'frequency',
            )[row['frequency']] ??
            row['frequency'],
      },
  ];

  return {
    'format': 'fin_control_liabilities',
    'format_version': 1,
    'exported_at': exportedAt,
    'currency': 'BRL',
    'amount_unit': 'cents',
    'date_format': 'YYYY-MM-DD',
    'notes': [
      'Valores monetários são inteiros em centavos; divida por 100 para obter reais.',
      'Parcelas com status historical_paid foram informadas como pagas sem movimentação vinculada.',
      'O campo payment contém somente a movimentação vinculada à parcela; outras movimentações não fazem parte deste arquivo.',
      'Recorrências são planos de lançamentos e não comprovantes de pagamentos futuros.',
    ],
    'record_counts': {
      'loans': loans.length,
      'loan_installments': loanInstallments.length,
      'installment_purchases': purchases.length,
      'purchase_installments': purchaseInstallments.length,
      'recurring_transactions': recurring.length,
    },
    'loans': loans,
    'installment_purchases': purchases,
    'recurring_transactions': recurring,
  };
}

String buildLiabilitiesExportJson(FinanceStore store, {DateTime? now}) =>
    '${const JsonEncoder.withIndent('  ').convert(buildLiabilitiesExport(store, now: now))}\n';
