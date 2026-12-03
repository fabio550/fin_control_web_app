import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../domain/production_section.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import '../category_label.dart';
import 'paginated_finance_table.dart';

class RecurrencesTable extends StatelessWidget {
  const RecurrencesTable({
    super.key,
    required this.rows,
    required this.store,
    required this.onEdit,
    required this.selected,
    required this.onSelected,
    required this.onSelectAll,
  });
  final List<FinanceRecord> rows;
  final FinanceStore store;
  final ValueChanged<FinanceRecord> onEdit;
  final Set<String> selected;
  final void Function(FinanceRecord, bool) onSelected;
  final void Function(List<FinanceRecord>, bool) onSelectAll;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: PaginatedFinanceTable(
      rowCount: rows.length,
      itemLabel: 'recorrências',
      emptyLabel: 'Nenhuma recorrência',
      emptyMessage:
          'Adicione uma recorrência ou marque Sim em uma movimentação.',
      emptyIcon: PhosphorIconsDuotone.calendarDots,
      resetKey: Object.hashAll(rows.map((row) => row['id'])),
      onRowTap: (index) => onEdit(rows[index]),
      onSelectAll: (start, end, value) =>
          onSelectAll(rows.sublist(start, end), value),
      columns: const [
        DataColumn(label: Text('Descrição')),
        DataColumn(label: Text('Valor'), numeric: true),
        DataColumn(label: Text('Tipo')),
        DataColumn(label: Text('Frequência')),
        DataColumn(label: Text('Próximo vencimento')),
        DataColumn(label: Text('Data final')),
        DataColumn(label: Text('Conta')),
        DataColumn(label: Text('Categoria')),
        DataColumn(label: Text('Ativa')),
        DataColumn(label: Text('Ações')),
      ],
      rowBuilder: (index) {
        final row = rows[index];
        final next = parseTransactionDate(row['next_due_date']);
        final end = parseTransactionDate(row['end_date']);
        return DataRow(
          key: ValueKey(row['id']),
          selected: selected.contains(row['id']),
          onSelectChanged: (value) => onSelected(row, value ?? false),
          cells: [
            DataCell(Text(row['description'] ?? '')),
            DataCell(Text(formatMoney(row['amount_cents']))),
            DataCell(Text(row['type'] == 'income' ? 'Receita' : 'Despesa')),
            DataCell(
              Text(
                fieldOptions(
                      'recurring_transactions',
                      'frequency',
                    )[row['frequency']] ??
                    'Não informada',
              ),
            ),
            DataCell(Text(next == null ? 'Não informado' : formatDate(next))),
            DataCell(Text(end == null ? 'Sem data final' : formatDate(end))),
            DataCell(Text(store.referenceLabel('accounts', row['account_id']))),
            DataCell(
              CategoryLabel(
                store: store,
                value: row['category_id'],
                fullPath: true,
              ),
            ),
            DataCell(Text(row['is_active'] == 'true' ? 'Sim' : 'Não')),
            DataCell(
              IconButton(
                tooltip: 'Editar recorrência',
                onPressed: () => onEdit(row),
                icon: const PhosphorIcon(
                  PhosphorIconsRegular.pencilSimple,
                  size: 18,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}
