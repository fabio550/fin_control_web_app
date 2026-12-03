import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../application/loan_analysis.dart';
import '../../../domain/brazilian_bank.dart';
import '../../../domain/production_section.dart';
import '../../../domain/transaction_period.dart';
import '../../../infrastructure/bank_catalog.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_shapes.dart';
import 'paginated_finance_table.dart';
import '../banks/bank_logo.dart';

/// One row per contract. Financial indicators come from the existing loan
/// analysis; unavailable contract terms remain explicitly unknown.
class LoansTable extends StatefulWidget {
  const LoansTable({
    super.key,
    required this.rows,
    required this.store,
    required this.onDetails,
  });

  final List<FinanceRecord> rows;
  final FinanceStore store;
  final ValueChanged<FinanceRecord> onDetails;

  @override
  State<LoansTable> createState() => _LoansTableState();
}

class _LoansTableState extends State<LoansTable> {
  int _sortColumn = 0;
  bool _ascending = true;
  late final Future<List<BrazilianBank>> _catalog = BankCatalog.load();

  String _date(String? value) {
    final date = parseTransactionDate(value);
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${(date.year % 100).toString().padLeft(2, '0')}';
  }

  double? _monthlyRate(FinanceRecord row) {
    if (row['interest_type'] != 'monthly') return null;
    return double.tryParse((row['interest_rate'] ?? '').replaceAll(',', '.'));
  }

  String _rate(FinanceRecord row) {
    final value = _monthlyRate(row);
    if (value == null) return '—';
    return '${value.toStringAsFixed(2).replaceAll('.', ',')}%';
  }

  int? _installmentAmount(LoanSummary summary) {
    if (summary.count <= 0 ||
        summary.missingCount != 0 ||
        summary.installments.length != summary.count ||
        summary.reviewCount != 0) {
      return null;
    }
    final amount = summary.installments.first.amount;
    return summary.installments.every((item) => item.amount == amount)
        ? amount
        : null;
  }

  String _status(LoanSummary summary) {
    if (summary.contract['status'] == 'renegotiated') return 'Renegociado';
    if (summary.contract['status'] == 'paid_off' ||
        summary.count > 0 &&
            summary.missingCount == 0 &&
            summary.paidCount == summary.count) {
      return 'Quitado';
    }
    return summary.overdueCount > 0 ? 'Em atraso' : 'Ativo';
  }

  Widget _money(int? cents) =>
      Text(cents == null ? '—' : formatMoney('$cents'), softWrap: false);

  Widget _nameCell(FinanceRecord row) {
    final name = row['name'] ?? '';
    final bankName = (row['bank_name'] ?? '').trim().toLowerCase();
    FinanceRecord? account;
    if (bankName.isNotEmpty) {
      for (final candidate in widget.store.rows('accounts')) {
        if ((candidate['bank_name'] ?? '').trim().toLowerCase() == bankName) {
          account = candidate;
          break;
        }
      }
    }
    account ??= widget.store.recordById('accounts', row['account_id']);
    final fallback = accountBankLogo(account);

    return FutureBuilder<List<BrazilianBank>>(
      future: _catalog,
      builder: (context, snapshot) {
        final banks = snapshot.data;
        var asset = fallback.asset;
        var url = fallback.url;
        if (bankName.isNotEmpty && banks != null) {
          final bank = banks
              .where(
                (b) =>
                    b.fullName.toLowerCase() == bankName ||
                    b.name.toLowerCase() == bankName ||
                    b.displayName.toLowerCase() == bankName,
              )
              .firstOrNull;
          if (bank != null) {
            asset = bank.logoAsset ?? '';
            url = bank.logoUrl;
          }
        }
        return BankNameLabel(name: name, asset: asset, url: url, size: 20);
      },
    );
  }

  Widget _progress(LoanSummary summary) {
    final total = summary.count;
    if (total <= 0) return const Text('—');
    final paid = summary.paidCount.clamp(0, total);
    final fraction = paid / total;
    final percentage = (fraction * 100).toStringAsFixed(1).replaceAll('.', ',');
    return Tooltip(
      message: '$paid de $total parcelas pagas ($percentage%)',
      child: SizedBox(
        width: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '$paid/$total',
              textAlign: TextAlign.center,
              maxLines: 1,
              softWrap: false,
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: fraction,
              minHeight: 4,
              borderRadius: appBorderRadius,
              color: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLabel(LoanSummary summary) {
    final status = _status(summary);
    final colors = Theme.of(context).colorScheme;
    final warning = status == 'Em atraso';
    final background = warning
        ? colors.errorContainer
        : colors.primaryContainer;
    final foreground = warning
        ? colors.onErrorContainer
        : colors.onPrimaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: appBorderRadius,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          status,
          softWrap: false,
          style: TextStyle(color: foreground),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final analysis = LoanAnalysis(widget.store);
    final entries = [
      for (final row in widget.rows)
        (row: row, summary: analysis.summarize(row)),
    ];
    String name(FinanceRecord row) => (row['name'] ?? '').toLowerCase();
    String type(FinanceRecord row) =>
        (fieldOptions('loan_contracts', 'type')[row['type']] ?? '')
            .toLowerCase();
    int number(FinanceRecord row, String key) =>
        int.tryParse(row[key] ?? '') ?? 0;
    int compare(
      ({FinanceRecord row, LoanSummary summary}) a,
      ({FinanceRecord row, LoanSummary summary}) b,
    ) {
      final first = a.row, second = b.row;
      return switch (_sortColumn) {
        1 => type(first).compareTo(type(second)),
        2 => (first['bank_name'] ?? '')
            .toLowerCase()
            .compareTo((second['bank_name'] ?? '').toLowerCase()),
        3 => (first['start_date'] ?? '').compareTo(second['start_date'] ?? ''),
        4 => number(
          first,
          'total_amount_cents',
        ).compareTo(number(second, 'total_amount_cents')),
        5 => (_monthlyRate(first) ?? -1).compareTo(_monthlyRate(second) ?? -1),
        6 => (_installmentAmount(a.summary) ?? -1).compareTo(
          _installmentAmount(b.summary) ?? -1,
        ),
        7 => a.summary.count.compareTo(b.summary.count),
        8 =>
          a.summary.count <= 0 || b.summary.count <= 0
              ? a.summary.count.compareTo(b.summary.count)
              : (a.summary.paidCount * b.summary.count).compareTo(
                  b.summary.paidCount * a.summary.count,
                ),
        9 =>
          (a.summary.historicalCount > 0 ? -1 : a.summary.paidCents).compareTo(
            b.summary.historicalCount > 0 ? -1 : b.summary.paidCents,
          ),
        10 =>
          (a.summary.completeSchedule ? a.summary.principalRemaining ?? -1 : -1)
              .compareTo(
                b.summary.completeSchedule
                    ? b.summary.principalRemaining ?? -1
                    : -1,
              ),
        11 => (a.summary.scheduledRemaining ?? -1).compareTo(
          b.summary.scheduledRemaining ?? -1,
        ),
        12 => _status(a.summary).compareTo(_status(b.summary)),
        _ => name(first).compareTo(name(second)),
      };
    }

    entries.sort((a, b) {
      final result = compare(a, b);
      if (result != 0) return _ascending ? result : -result;
      return name(a.row).compareTo(name(b.row));
    });
    void sort(int column, bool ascending) => setState(() {
      _sortColumn = column;
      _ascending = ascending;
    });
    DataColumn column(int index, String label, {bool numeric = false}) =>
        DataColumn(
          label: Text(
            label,
            textAlign: {7, 8, 12}.contains(index) ? TextAlign.center : null,
          ),
          numeric: numeric,
          headingRowAlignment: {7, 8, 12}.contains(index)
              ? MainAxisAlignment.center
              : null,
          onSort: (_, ascending) => sort(index, ascending),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: PaginatedFinanceTable(
        rowCount: entries.length,
        cellBuilder: (_, column, child) =>
            {7, 8, 12}.contains(column) ? Center(child: child) : child,
        itemLabel: 'empréstimos',
        emptyLabel: 'Nenhum empréstimo',
        emptyMessage: 'Cadastre um empréstimo para acompanhar suas parcelas.',
        emptyIcon: PhosphorIconsDuotone.handshake,
        resetKey: Object.hashAll(entries.map((entry) => entry.row['id'])),
        onRowTap: (index) => widget.onDetails(entries[index].row),
        sortColumnIndex: _sortColumn,
        sortAscending: _ascending,
        columns: [
          column(0, 'Nome'),
          column(1, 'Tipo'),
          column(2, 'Banco'),
          column(3, 'Contratação'),
          column(4, 'Principal', numeric: true),
          column(5, 'Juros a.m.', numeric: true),
          column(6, 'Prestação', numeric: true),
          column(7, 'Prazo', numeric: true),
          column(8, 'Pagas'),
          column(9, 'Total pago', numeric: true),
          column(10, 'Saldo estimado', numeric: true),
          column(11, 'Restante nominal', numeric: true),
          column(12, 'Situação'),
        ],
        rowBuilder: (index) {
          final entry = entries[index];
          final row = entry.row;
          final summary = entry.summary;
          return DataRow(
            key: ValueKey(row['id']),
            cells: [
              DataCell(_nameCell(row)),
              DataCell(
                Text(
                  fieldOptions('loan_contracts', 'type')[row['type']] ??
                      'Não informado',
                ),
              ),
              DataCell(
                Text(
                  (row['bank_name'] ?? '').isEmpty
                      ? '—'
                      : row['bank_name']!,
                  softWrap: false,
                ),
              ),
              DataCell(Text(_date(row['start_date']), softWrap: false)),
              DataCell(_money(int.tryParse(row['total_amount_cents'] ?? ''))),
              DataCell(Text(_rate(row), softWrap: false)),
              DataCell(_money(_installmentAmount(summary))),
              DataCell(Text(summary.count > 0 ? '${summary.count}' : '—')),
              DataCell(_progress(summary)),
              DataCell(
                _money(summary.historicalCount > 0 ? null : summary.paidCents),
              ),
              DataCell(
                _money(
                  summary.completeSchedule ? summary.principalRemaining : null,
                ),
              ),
              DataCell(_money(summary.scheduledRemaining)),
              DataCell(_statusLabel(summary)),
            ],
          );
        },
      ),
    );
  }
}
