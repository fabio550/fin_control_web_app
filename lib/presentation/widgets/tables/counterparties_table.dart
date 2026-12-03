import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../../../application/finance_store.dart';
import 'paginated_finance_table.dart';
import '../inline_record_cell.dart';
import '../category_label.dart';
import '../inline_edit_cell.dart';

class CounterpartiesTable extends StatefulWidget {
  const CounterpartiesTable({
    super.key,
    required this.rows,
    required this.store,
    required this.onEdit,
    required this.onDelete,
    this.selected = const {},
    this.onSelected,
    this.onSelectAll,
  });
  final List<FinanceRecord> rows;
  final FinanceStore store;
  final ValueChanged<FinanceRecord> onEdit;
  final ValueChanged<FinanceRecord> onDelete;

  final Set<String> selected;
  final void Function(FinanceRecord, bool)? onSelected;
  final void Function(List<FinanceRecord>, bool)? onSelectAll;

  @override
  State<CounterpartiesTable> createState() => _CounterpartiesTableState();
}

class _CounterpartiesTableState extends State<CounterpartiesTable> {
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
        cellBuilder: (index, column, child) {
          final row = rows[index];
          if (column == 4) return child;
          if (column == 3) {
            final aliases = widget.store
                .rows('counterparty_aliases')
                .where((alias) => alias['counterparty_id'] == row['id'])
                .toList();
            return InlineEditCell(
              key: ValueKey('${row['id']}-aliases'),
              value: aliases.map((alias) => alias['alias'] ?? '').join('; '),
              child: child,
              onCommit: (text) async {
                final names = text
                    .split(';')
                    .map((name) => name.trim())
                    .where((name) => name.isNotEmpty)
                    .toSet();
                for (final alias in aliases.where(
                  (alias) => !names.contains(alias['alias']),
                )) {
                  widget.store.delete('counterparty_aliases', alias['id']!);
                }
                for (final name in names.where(
                  (name) => !aliases.any((alias) => alias['alias'] == name),
                )) {
                  widget.store.save('counterparty_aliases', {
                    'counterparty_id': row['id']!,
                    'alias': name,
                  });
                }
                await widget.store.flush();
              },
            );
          }
          return InlineRecordCell(
            store: widget.store,
            table: 'counterparties',
            record: row,
            field: column == 0 ? 'name' : 'default_category_id',
            categoryPart: column == 1
                ? 'category'
                : column == 2
                ? 'subcategory'
                : null,
            child: child,
          );
        },
        itemLabel: 'pessoas e estabelecimentos',
        emptyLabel: 'Nenhuma pessoa ou estabelecimento',
        emptyIcon: PhosphorIconsDuotone.storefront,
        emptyMessage: 'Nenhuma pessoa ou estabelecimento encontrado.',
        resetKey: Object.hashAll(rows.map((row) => row['id'])),
        onSelectAll: (start, end, value) =>
            widget.onSelectAll?.call(rows.sublist(start, end), value),
        sortColumnIndex: 0,
        sortAscending: _ascending,
        columns: [
          DataColumn(
            label: const Text('Pessoa ou estabelecimento'),
            onSort: (_, ascending) => setState(() => _ascending = ascending),
          ),
          const DataColumn(label: Text('Categoria')),
          const DataColumn(label: Text('Subcategoria')),
          const DataColumn(label: Text('Nomes alternativos')),
          const DataColumn(label: Text('Movimentações'), numeric: true),
        ],
        rowBuilder: (index) {
          final row = rows[index];
          final aliases = widget.store
              .rows('counterparty_aliases')
              .where((alias) => alias['counterparty_id'] == row['id'])
              .map((alias) => alias['alias'] ?? '')
              .where((name) => name.isNotEmpty)
              .join(', ');
          final transactions = widget.store
              .rows('transactions')
              .where(
                (transaction) => transaction['counterparty_id'] == row['id'],
              )
              .length;
          return DataRow(
            key: ValueKey(row['id']),
            selected: widget.selected.contains(row['id']),
            onSelectChanged: widget.onSelected == null
                ? null
                : (value) => widget.onSelected!(row, value ?? false),
            cells: [
              DataCell(
                Text(
                  row['name'] ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DataCell(
                CategoryLabel(
                  store: widget.store,
                  value: row['default_category_id'],
                ),
              ),
              DataCell(
                CategoryLabel(
                  store: widget.store,
                  value: row['default_category_id'],
                  subcategory: true,
                ),
              ),
              DataCell(
                Tooltip(
                  message: aliases,
                  child: Text(
                    aliases.isEmpty ? '—' : aliases,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              DataCell(Text('$transactions')),
            ],
          );
        },
      ),
    );
  }
}
