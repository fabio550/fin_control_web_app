import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../../../application/finance_store.dart';
import '../../../application/statement_import.dart';
import '../../../domain/transaction_period.dart';
import 'paginated_finance_table.dart';
import '../inline_record_cell.dart';
import '../category_label.dart';

class ImportReviewTable extends StatefulWidget {
  const ImportReviewTable({
    super.key,
    required this.lines,
    required this.store,
    required this.selected,
    required this.duplicates,
    required this.categories,
    this.accountId,
    required this.onSelected,
    required this.onSelectAll,
    required this.onCategoryChanged,
    required this.onEdit,
    this.onLineChanged,
  });
  final List<ImportLine> lines;
  final FinanceStore store;
  final Set<int> selected;
  final Set<String> duplicates;
  final Map<int, String> categories;
  final String? accountId;
  final void Function(ImportLine, bool) onSelected;
  final void Function(List<ImportLine>, bool) onSelectAll;
  final void Function(ImportLine, String) onCategoryChanged;
  final ValueChanged<ImportLine> onEdit;
  final Future<void> Function(ImportLine, FinanceRecord)? onLineChanged;

  @override
  State<ImportReviewTable> createState() => _ImportReviewTableState();
}

class _ImportReviewTableState extends State<ImportReviewTable> {
  bool _eligible(ImportLine line) =>
      line.error == null && !widget.duplicates.contains('${line.line}');

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: PaginatedFinanceTable(
      rowCount: widget.lines.length,
      pageSizeOverride: 10,
      cellBuilder: (index, column, child) {
        if ({5, 7, 11}.contains(column) || widget.onLineChanged == null) {
          return child;
        }
        const fields = [
          'date',
          'counterparty_name',
          'category_id',
          'category_id',
          'amount_cents',
          '',
          'payment_method',
          '',
          'description',
          'type',
          'product_name',
          '',
        ];
        final line = widget.lines[index];
        return InlineRecordCell(
          store: widget.store,
          table: 'transactions',
          record: {
            ...line.toRecord('', ''),
            'id': '${line.line}',
            'category_id': widget.categories[line.line] ?? line.categoryId,
          },
          field: fields[column],
          categoryPart: column == 2
              ? 'category'
              : column == 3
              ? 'subcategory'
              : null,
          onSave: (patch) => widget.onLineChanged!(line, patch),
          child: child,
        );
      },
      emptyIcon: PhosphorIconsDuotone.uploadSimple,
      emptyMessage: 'Nenhum lançamento neste período.',
      resetKey: Object.hashAll(widget.lines),
      onSelectAll: (start, end, value) => widget.onSelectAll(
        widget.lines.sublist(start, end).where(_eligible).toList(),
        value,
      ),
      columns: const [
        DataColumn(label: Text('Data')),
        DataColumn(label: Text('Pessoa ou estabelecimento')),
        DataColumn(label: Text('Categoria')),
        DataColumn(label: Text('Subcategoria')),
        DataColumn(label: Text('Valor'), numeric: true),
        DataColumn(label: Text('Recorrência')),
        DataColumn(label: Text('Forma da transação')),
        DataColumn(label: Text('Conta / cartão')),
        DataColumn(label: Text('Descrição')),
        DataColumn(label: Text('Tipo')),
        DataColumn(label: Text('Produto')),
        DataColumn(label: Text('Conferência')),
      ],
      rowBuilder: (index) => _row(widget.lines[index]),
    ),
  );

  DataRow _row(ImportLine line) {
    final category = widget.categories[line.line] ?? line.categoryId;
    return DataRow(
      key: ValueKey(line.line),
      selected: widget.selected.contains(line.line) && _eligible(line),
      onSelectChanged: !_eligible(line)
          ? null
          : (value) => widget.onSelected(line, value ?? false),
      cells: [
        DataCell(
          Text(
            parseTransactionDate(line.date) == null
                ? 'Corrigir data'
                : formatDate(DateTime.parse(line.date)),
          ),
        ),
        DataCell(
          Text(
            line.counterpartyName.isEmpty
                ? 'Não informado'
                : line.counterpartyName,
          ),
        ),
        DataCell(CategoryLabel(store: widget.store, value: category)),
        DataCell(
          CategoryLabel(
            store: widget.store,
            value: category,
            subcategory: true,
          ),
        ),
        DataCell(Text(formatMoney('${line.cents}'))),
        const DataCell(Text('—')),
        DataCell(
          Text(
            line.paymentMethod.isEmpty ? 'Não informado' : line.paymentMethod,
          ),
        ),
        DataCell(
          Text(widget.store.referenceLabel('accounts', widget.accountId)),
        ),
        DataCell(
          Text(line.description, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        DataCell(
          Text(
            line.type == 'expense'
                ? 'Despesa'
                : line.type == 'income'
                ? 'Receita'
                : 'Corrigir tipo',
          ),
        ),
        DataCell(Text(line.productName.isEmpty ? '—' : line.productName)),
        DataCell(
          Text(
            line.error ??
                (widget.duplicates.contains('${line.line}')
                    ? 'Possível duplicata'
                    : 'Pronto para conferir'),
            maxLines: 2,
          ),
        ),
      ],
    );
  }
}
