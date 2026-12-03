import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../domain/production_section.dart';
import '../../theme/app_icons.dart';
import '../../../domain/brazilian_bank.dart';
import '../../../infrastructure/bank_catalog.dart';
import '../inline_edit_cell.dart';
import '../banks/bank_logo.dart';
import '../inline_record_cell.dart';
import 'paginated_finance_table.dart';

class AccountsTable extends StatefulWidget {
  const AccountsTable({
    super.key,
    required this.rows,
    required this.cards,
    required this.store,
    required this.selected,
    required this.onSelected,
    required this.onSelectAll,
    this.cardDetails = const {},
  });

  final List<FinanceRecord> rows;
  final bool cards;
  final FinanceStore store;
  final Map<String, FinanceRecord> cardDetails;
  final Set<String> selected;
  final void Function(FinanceRecord, bool) onSelected;
  final void Function(List<FinanceRecord>, bool) onSelectAll;

  @override
  State<AccountsTable> createState() => _AccountsTableState();
}

class _AccountsTableState extends State<AccountsTable> {
  late final _catalog = BankCatalog.load();

  Widget _institution(FinanceRecord row, Widget child) =>
      FutureBuilder<List<BrazilianBank>>(
        future: _catalog,
        builder: (context, snapshot) {
          final banks = snapshot.data;
          if (banks == null) return child;
          final ispb = row['bank_ispb'] ?? '';
          final name =
              row['bank_name'] ?? (row['type'] == 'payroll' ? 'MPSP' : '');
          final current = ispb.isEmpty && name.isNotEmpty ? 'legacy' : ispb;
          return InlineEditCell(
            key: ValueKey(row['id']),
            value: current,
            options: {
              '': 'Sem instituição',
              if (current.isNotEmpty) current: name.isEmpty ? current : name,
              for (final bank in banks)
                bank.ispb: bank.code.isEmpty
                    ? bank.displayName
                    : '${bank.displayName} (${bank.code})',
            },
            onCommit: (id) async {
              final values = banks
                  .where((bank) => bank.ispb == id)
                  .firstOrNull
                  ?.accountValues;
              widget.store.save('accounts', {
                for (final field in [
                  'bank_ispb',
                  'bank_code',
                  'bank_name',
                  'bank_logo_url',
                  'bank_logo_asset',
                ])
                  field: values?[field] ?? '',
              }, id: row['id']);
              if (!await widget.store.flush())
                throw const FormatException('Falha ao gravar no banco local.');
            },
            child: child,
          );
        },
      );

  bool _ascending = true;

  @override
  Widget build(BuildContext context) {
    final rows = [...widget.rows]
      ..sort((a, b) {
        final compared = (a['name'] ?? '').toLowerCase().compareTo(
          (b['name'] ?? '').toLowerCase(),
        );
        return _ascending ? compared : -compared;
      });
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: PaginatedFinanceTable(
        rowCount: rows.length,
        itemLabel: widget.cards ? 'cartões' : 'contas',
        emptyLabel: widget.cards ? 'Nenhum cartão' : 'Nenhuma conta',
        emptyMessage: widget.cards
            ? 'Nenhum cartão encontrado.'
            : 'Nenhuma conta encontrada.',
        emptyIcon: widget.cards
            ? PhosphorIconsDuotone.creditCard
            : PhosphorIconsDuotone.wallet,
        resetKey: Object.hash(
          widget.cards,
          Object.hashAll(rows.map((row) => row['id'])),
        ),
        cellBuilder: (index, column, child) {
          final row = rows[index];
          final fields = [
            'name',
            'bank_name',
            if (widget.cards) ...[
              'credit_limit_cents',
              'closing_day',
              'due_day',
            ] else ...[
              'type',
              'initial_balance_cents',
            ],
            'currency',
          ];
          if (column == 1) return _institution(row, child);
          final field = fields[column];
          final cardDetail = widget.cards && column >= 2 && column <= 4;
          final details = widget.cardDetails[row['id']];
          return InlineRecordCell(
            store: widget.store,
            table: cardDetail ? 'credit_card_details' : 'accounts',
            record: cardDetail ? details ?? {'account_id': row['id']!} : row,
            field: field,
            onSave: (patch) async {
              if (cardDetail) {
                final value = int.tryParse(patch[field] ?? '');
                if (field.endsWith('_day') &&
                    (value == null || value < 1 || value > 31)) {
                  throw const FormatException('Informe um dia entre 1 e 31.');
                }
                if (field == 'credit_limit_cents' && (value ?? 0) < 0) {
                  throw const FormatException(
                    'Informe um limite maior ou igual a zero.',
                  );
                }
                widget.store.save('credit_card_details', {
                  'account_id': row['id']!,
                  ...patch,
                }, id: details?['id']);
              } else {
                widget.store.save('accounts', patch, id: row['id']);
              }
              if (!await widget.store.flush())
                throw const FormatException('Falha ao gravar no banco local.');
            },
            child: child,
          );
        },
        onSelectAll: (start, end, selected) =>
            widget.onSelectAll(rows.sublist(start, end), selected),
        sortColumnIndex: 0,
        sortAscending: _ascending,
        columns: [
          DataColumn(
            label: Text(widget.cards ? 'Cartão' : 'Conta'),
            onSort: (_, ascending) => setState(() => _ascending = ascending),
          ),
          const DataColumn(label: Text('Instituição')),
          if (!widget.cards) const DataColumn(label: Text('Tipo')),
          if (widget.cards) ...[
            const DataColumn(label: Text('Limite de crédito'), numeric: true),
            const DataColumn(label: Text('Fechamento')),
            const DataColumn(label: Text('Vencimento')),
          ] else
            const DataColumn(label: Text('Saldo inicial'), numeric: true),
          const DataColumn(label: Text('Moeda')),
        ],
        rowBuilder: (index) {
          final row = rows[index];
          final details = widget.cardDetails[row['id']];
          final payrollInstitution =
              row['type'] == 'payroll' && !row.containsKey('bank_name');
          final logo = accountBankLogo(row);
          return DataRow(
            key: ValueKey(row['id']),
            selected: widget.selected.contains(row['id']),
            onSelectChanged: (value) => widget.onSelected(row, value ?? false),
            cells: [
              DataCell(Text(row['name'] ?? '')),
              DataCell(
                Row(
                  children: [
                    BankLogo(
                      asset: logo.asset,
                      url: logo.url,
                      size: row['type'] == 'payroll' ? 36 : 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        (row['bank_name'] ?? '').isEmpty
                            ? payrollInstitution
                                  ? 'MPSP'
                                  : 'Sem instituição'
                            : row['bank_name']!,
                      ),
                    ),
                  ],
                ),
              ),
              if (!widget.cards)
                DataCell(
                  Text(
                    fieldOptions('accounts', 'type')[row['type']] ??
                        'Não informado',
                  ),
                ),
              if (widget.cards) ...[
                DataCell(
                  Text(
                    (details?['credit_limit_cents'] ?? '').isEmpty
                        ? 'Não informado'
                        : formatMoney(details!['credit_limit_cents']),
                  ),
                ),
                DataCell(
                  Text(
                    (details?['closing_day'] ?? '').isEmpty
                        ? 'Não informado'
                        : 'Dia ${details!['closing_day']}',
                  ),
                ),
                DataCell(
                  Text(
                    (details?['due_day'] ?? '').isEmpty
                        ? 'Não informado'
                        : 'Dia ${details!['due_day']}',
                  ),
                ),
              ] else
                DataCell(Text(formatMoney(row['initial_balance_cents']))),
              DataCell(Text(row['currency'] ?? 'BRL')),
            ],
          );
        },
      ),
    );
  }
}
