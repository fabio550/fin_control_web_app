import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:flutter/material.dart';

import 'paginated_finance_table.dart';

import '../selection_actions.dart';
import '../../theme/app_shapes.dart';
import '../../../application/finance_store.dart';
import '../inline_record_cell.dart';

class FinanceTable extends StatefulWidget {
  const FinanceTable({
    super.key,
    required this.module,
    required this.rows,
    this.onDeleteSelected,
    this.onEditRow,
    this.store,
  });
  final FinanceModule module;
  final List<List<String>> rows;
  final Future<void> Function(List<int>)? onDeleteSelected;
  final ValueChanged<int>? onEditRow;
  final FinanceStore? store;

  @override
  State<FinanceTable> createState() => _FinanceTableState();
}

class _FinanceTableState extends State<FinanceTable> {
  final Set<String> _selected = {};
  bool _deleting = false;
  FinanceModule get module => widget.module;
  List<List<String>> get rows => widget.rows;
  String _id(int index) {
    final column = module.columns.indexWhere((field) => field.key == 'id');
    return column < 0 ? '$index' : rows[index][column];
  }

  @override
  void didUpdateWidget(covariant FinanceTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.module.tableName != module.tableName) _selected.clear();
    _selected.retainAll({
      for (var index = 0; index < rows.length; index++) _id(index),
    });
  }

  void _select(int start, int end, bool value) => setState(() {
    for (var index = start; index < end; index++) {
      if (value) {
        _selected.add(_id(index));
      } else {
        _selected.remove(_id(index));
      }
    }
  });

  Future<void> _delete() async {
    setState(() => _deleting = true);
    try {
      await widget.onDeleteSelected!([
        for (var index = 0; index < rows.length; index++)
          if (_selected.contains(_id(index))) index,
      ]);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Card(
        margin: EdgeInsets.zero,
        shape: appControlShape,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PaginatedFinanceTable(
              rowCount: rows.length,
              cellBuilder: (index, column, child) {
                if (widget.store == null) return child;
                return InlineRecordCell(
                  store: widget.store!,
                  table: module.tableName,
                  record: {
                    for (var i = 0; i < module.columns.length; i++)
                      module.columns[i].key: rows[index][i],
                  },
                  field: module.columns[column].key,
                  child: child,
                );
              },
              emptyIcon: module.icon,
              emptyMessage: 'Nenhum registro encontrado.',
              resetKey: module.tableName,
              onSelectAll: _select,
              columns: [
                for (final field in module.columns)
                  DataColumn(label: Text(field.label)),
              ],
              rowBuilder: (index) => DataRow(
                key: ValueKey(_id(index)),
                selected: _selected.contains(_id(index)),
                onSelectChanged: (value) =>
                    _select(index, index + 1, value ?? false),
                cells: [
                  for (final value in rows[index])
                    DataCell(Text(value.isEmpty ? '—' : value)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      SelectionActions(
        selectedCount: _selected.length,
        onSelectAll: rows.isEmpty || _deleting
            ? null
            : () => _select(0, rows.length, true),
        onClear: _selected.isEmpty || _deleting
            ? null
            : () => _select(0, rows.length, false),
        onDelete:
            _selected.isEmpty || _deleting || widget.onDeleteSelected == null
            ? null
            : _delete,
      ),
    ],
  );
}
