import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../horizontal_table_scroll.dart';
import '../category_label.dart';
import '../banks/bank_logo.dart';
import '../../theme/app_shapes.dart';

/// Compact rows with a page size derived from the available viewport height.
class PaginatedFinanceTable extends StatefulWidget {
  const PaginatedFinanceTable({
    super.key,
    required this.rowCount,
    required this.columns,
    required this.rowBuilder,
    this.resetKey,
    this.onSelectAll,
    this.onRowTap,
    this.cellBuilder,
    this.selectionNote,
    this.sortColumnIndex,
    this.sortAscending = true,
    this.pageSizeOverride,
    this.compactGrid = false,
    this.itemLabel = 'lançamentos',
    this.emptyLabel = 'Nenhum lançamento',
    this.emptyIcon = PhosphorIconsDuotone.receipt,
    this.emptyMessage = 'Nenhum lançamento neste período.',
  });
  final int rowCount;
  final String itemLabel;
  final String emptyLabel;
  final Object emptyIcon;
  final String emptyMessage;
  final List<DataColumn> columns;
  final DataRow Function(int index) rowBuilder;
  final Object? resetKey;
  final void Function(int start, int end, bool selected)? onSelectAll;
  final ValueChanged<int>? onRowTap;
  final Widget Function(int row, int column, Widget child)? cellBuilder;
  final String? selectionNote;
  final int? sortColumnIndex;
  final bool sortAscending;
  final int? pageSizeOverride;
  final bool compactGrid;
  @override
  State<PaginatedFinanceTable> createState() => _PaginatedFinanceTableState();
}

class _PaginatedFinanceTableState extends State<PaginatedFinanceTable> {
  static const _rowHeight = 44.0;
  static const _headingHeight = 44.0;
  // Reserve room for the scrollbar, pager, page padding and two lines of
  // selection actions on narrower layouts.
  static const _footerHeight = 166.0;
  int _page = 0;
  int _pageSize = 1;
  double? _bodyBudget;
  bool _measurementScheduled = false;
  final Map<String, double> _columnWidths = {};

  String _columnKey(int index) {
    final label = widget.columns[index].label;
    return label is Text ? (label.data ?? '$index') : '$index';
  }

  void _measureAvailableHeight() {
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final scrollOffset = Scrollable.maybeOf(context)?.position.pixels ?? 0;
      final top = box.localToGlobal(Offset.zero).dy + scrollOffset;
      final media = MediaQuery.of(context);
      final available = math.max(
        _rowHeight,
        media.size.height -
            media.padding.bottom -
            top -
            _headingHeight -
            _footerHeight,
      );
      if (_bodyBudget == null || (_bodyBudget! - available).abs() > 1) {
        setState(() => _bodyBudget = available);
      }
    });
  }

  void _goToPage(int page) => setState(() => _page = page);

  @override
  void didUpdateWidget(covariant PaginatedFinanceTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetKey != widget.resetKey ||
        oldWidget.rowCount != widget.rowCount) {
      _page = 0;
    }
  }

  Widget _controls(int start, int end, int pages) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: DefaultTextStyle.merge(
      style: Theme.of(context).textTheme.bodySmall!
          .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            shape: appControlShape,
            iconSize: 18,
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.rowCount == 0
                        ? widget.emptyLabel
                        : '${start + 1}–$end de ${widget.rowCount} ${widget.itemLabel}',
                  ),
                  if (widget.selectionNote != null) Text(widget.selectionNote!),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Primeira página',
                  onPressed: _page == 0 ? null : () => _goToPage(0),
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.caretDoubleLeft,
                  ),
                ),
                IconButton(
                  tooltip: 'Página anterior',
                  onPressed: _page == 0 ? null : () => _goToPage(_page - 1),
                  icon: const PhosphorIcon(PhosphorIconsRegular.caretLeft),
                ),
                Text('${_page + 1} de $pages'),
                IconButton(
                  tooltip: 'Próxima página',
                  onPressed: _page + 1 >= pages
                      ? null
                      : () => _goToPage(_page + 1),
                  icon: const PhosphorIcon(PhosphorIconsRegular.caretRight),
                ),
                IconButton(
                  tooltip: 'Última página',
                  onPressed: _page + 1 >= pages
                      ? null
                      : () => _goToPage(pages - 1),
                  icon: const PhosphorIcon(
                    PhosphorIconsRegular.caretDoubleRight,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  final Map<(String, TextStyle), double> _textWidths = {};

  double _textWidth(String text, TextStyle style) {
    final cached = _textWidths[(text, style)];
    if (cached != null) return cached;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    _textWidths[(text, style)] = width;
    return width;
  }

  double _contentWidth(Widget child, TextStyle style) {
    if (child is Row) {
      return child.children.fold<double>(
        0,
        (width, item) => width + _contentWidth(item, style),
      );
    }
    if (child is Flexible) return _contentWidth(child.child, style);
    if (child is BankLogo) return child.size;
    if (child is PhosphorIcon) return child.size ?? 24;
    if (child is SizedBox && child.width != null) return child.width!;
    if (child is Text) {
      return _textWidth(
        child.data ?? child.textSpan?.toPlainText() ?? '',
        style.merge(child.style),
      );
    }
    if (child is SizedBox && child.child != null) {
      return _contentWidth(child.child!, style);
    }
    if (child is Tooltip) {
      return _contentWidth(child.child ?? const SizedBox.shrink(), style);
    }
    if (child is Semantics && child.child != null) {
      return _contentWidth(child.child!, style);
    }
    if (child is CategoryLabel) {
      final label = child.fullPath
          ? child.store.categoryLabel(child.value)
          : child.subcategory
          ? child.store.subcategoryName(child.value)
          : child.store.categoryName(child.value);
      return 24 + _textWidth(label, style);
    }
    return 80;
  }

  double _minimumColumnWidth(int index) {
    final column = widget.columns[index];
    final style =
        DataTableTheme.of(context).headingTextStyle ??
        Theme.of(context).textTheme.titleSmall!;
    final width = _contentWidth(column.label, style);
    // Include cell padding, the resize handle and the sorting affordance.
    return math
        .max(
          56.0,
          width +
              16 +
              (column.onSort == null
                  ? 0
                  : column.headingRowAlignment == MainAxisAlignment.center
                  ? 36
                  : 28),
        )
        .ceilToDouble();
  }

  double _columnWidth(int index, List<DataRow> rows) {
    final theme = DataTableTheme.of(context);
    final bodyStyle =
        theme.dataTextStyle ?? Theme.of(context).textTheme.bodyMedium!;
    var contentWidth = 0.0;
    for (final row in rows) {
      contentWidth = math.max(
        contentWidth,
        _contentWidth(row.cells[index].child, bodyStyle),
      );
    }
    // Long values stay ellipsized until the user widens the column.
    final content = math.min(contentWidth, 180.0);
    return math.max(_minimumColumnWidth(index), content + 16).ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    _textWidths.clear();
    _measureAvailableHeight();
    final budget = _bodyBudget ?? MediaQuery.sizeOf(context).height * 0.48;
    final pageSize = widget.pageSizeOverride == null
        ? math.max(1, (budget / _rowHeight).floor())
        : math.max(1, widget.pageSizeOverride!);
    if (pageSize != _pageSize) {
      final firstRow = _page * _pageSize;
      _pageSize = pageSize;
      _page = firstRow ~/ _pageSize;
    }
    final pages = math.max(1, (widget.rowCount / _pageSize).ceil());
    _page = _page.clamp(0, pages - 1);
    final start = _page * _pageSize;
    final end = math.min(start + _pageSize, widget.rowCount);
    final rows = [
      for (var index = start; index < end; index++) widget.rowBuilder(index),
    ];
    final selectable = rows
        .where((row) => row.onSelectChanged != null)
        .toList();
    final showSelection = widget.onSelectAll != null || selectable.isNotEmpty;
    final allSelected =
        selectable.isNotEmpty && selectable.every((row) => row.selected);
    final someSelected = selectable.any((row) => row.selected);
    final bodyHeight = widget.compactGrid && rows.isNotEmpty
        ? rows.length * _rowHeight
        : _pageSize * _rowHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final widths = [
              if (showSelection) 56.0,
              for (var i = 0; i < widget.columns.length; i++)
                _columnWidths[_columnKey(i)] ?? _columnWidth(i, rows),
            ];
            final totalWidth = widths.fold<double>(
              0,
              (sum, width) => sum + width,
            );
            final firstDataColumn = showSelection ? 1 : 0;
            if (constraints.hasBoundedWidth &&
                totalWidth < constraints.maxWidth &&
                widget.columns.isNotEmpty) {
              final extra =
                  (constraints.maxWidth - totalWidth) / widget.columns.length;
              for (var i = firstDataColumn; i < widths.length; i++) {
                widths[i] += extra;
              }
            }
            final edges = <double>[];
            var edge = 0.0;
            for (final width in widths) {
              edge += width;
              edges.add(edge);
            }
            final columns = [
              if (showSelection)
                DataColumn(
                  columnWidth: FixedColumnWidth(widths.first),
                  label: Checkbox(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    tristate: true,
                    value: allSelected
                        ? true
                        : someSelected
                        ? null
                        : false,
                    onChanged: selectable.isEmpty
                        ? null
                        : (_) {
                            final selected = !allSelected;
                            if (widget.onSelectAll != null) {
                              widget.onSelectAll!(start, end, selected);
                            } else {
                              for (final row in selectable) {
                                row.onSelectChanged!(selected);
                              }
                            }
                          },
                  ),
                ),
              for (var i = 0; i < widget.columns.length; i++)
                DataColumn(
                  label: Expanded(
                    child: DefaultTextStyle.merge(
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: widget.columns[i].label,
                    ),
                  ),
                  numeric: widget.columns[i].numeric,
                  headingRowAlignment: widget.columns[i].headingRowAlignment,
                  tooltip: widget.columns[i].tooltip,
                  onSort: widget.columns[i].onSort == null
                      ? null
                      : (_, ascending) =>
                            widget.columns[i].onSort!(i, ascending),
                  columnWidth: FixedColumnWidth(
                    widths[i + (showSelection ? 1 : 0)],
                  ),
                ),
            ];
            return Stack(
              children: [
                HorizontalTableScroll(
                  child: SizedBox(
                    width: widths.fold<double>(0, (sum, width) => sum + width),
                    height: _headingHeight + bodyHeight,
                    child: Stack(
                      children: [
                        Align(
                          alignment: Alignment.topLeft,
                          child: DataTable(
                            showCheckboxColumn: false,
                            horizontalMargin: 6,
                            columnSpacing: 8,
                            headingRowHeight: _headingHeight,
                            dataRowMinHeight: _rowHeight,
                            dataRowMaxHeight: _rowHeight,
                            headingRowColor: WidgetStatePropertyAll(
                              Theme.of(context).colorScheme.secondaryContainer,
                            ),
                            columns: columns,
                            sortColumnIndex: widget.sortColumnIndex == null
                                ? null
                                : widget.sortColumnIndex! +
                                      (showSelection ? 1 : 0),
                            sortAscending: widget.sortAscending,
                            rows: [
                              for (final (rowIndex, row) in rows.indexed)
                                DataRow(
                                  key: row.key,
                                  selected: row.selected,
                                  color: row.color,
                                  onSelectChanged: row.onSelectChanged,
                                  onLongPress: row.onLongPress,
                                  cells: [
                                    if (showSelection)
                                      DataCell(
                                        Checkbox(
                                          materialTapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          value: row.selected,
                                          onChanged: row.onSelectChanged,
                                        ),
                                      ),
                                    for (final (columnIndex, cell)
                                        in row.cells.indexed)
                                      DataCell(
                                        ClipRect(
                                          child: DefaultTextStyle.merge(
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            child:
                                                widget.cellBuilder?.call(
                                                  start + rowIndex,
                                                  columnIndex,
                                                  cell.child,
                                                ) ??
                                                cell.child,
                                          ),
                                        ),
                                        placeholder: cell.placeholder,
                                        showEditIcon: cell.showEditIcon,
                                        onTap: widget.onRowTap == null
                                            ? (cell.onTap ?? () {})
                                            : () => widget.onRowTap!(
                                                start + rowIndex,
                                              ),
                                        onDoubleTap: cell.onDoubleTap,
                                        onLongPress: cell.onLongPress,
                                        onTapDown: cell.onTapDown,
                                        onTapCancel: cell.onTapCancel,
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                        for (var i = firstDataColumn; i < widths.length; i++)
                          Positioned(
                            left: edges[i] - 4,
                            top: 0,
                            bottom: widget.compactGrid ? null : 0,
                            height: widget.compactGrid ? _headingHeight : null,
                            width: 8,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.resizeColumn,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onHorizontalDragStart: (_) {
                                  setState(() {
                                    for (
                                      var column = 0;
                                      column < widget.columns.length;
                                      column++
                                    ) {
                                      _columnWidths[_columnKey(column)] =
                                          widths[column +
                                              (showSelection ? 1 : 0)];
                                    }
                                  });
                                },
                                onHorizontalDragUpdate: (details) {
                                  final key = _columnKey(
                                    i - (showSelection ? 1 : 0),
                                  );
                                  setState(() {
                                    _columnWidths[key] =
                                        (_columnWidths[key]! + details.delta.dx)
                                            .clamp(
                                              _minimumColumnWidth(
                                                i - (showSelection ? 1 : 0),
                                              ),
                                              1200.0,
                                            );
                                  });
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (rows.isEmpty)
                  Positioned(
                    top: _headingHeight,
                    left: 0,
                    right: 0,
                    height: bodyHeight,
                    child: IgnorePointer(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                PhosphorIcon(
                                  widget.emptyIcon,
                                  size: 40,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  widget.emptyMessage,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        ColoredBox(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: _controls(start, end, pages),
        ),
      ],
    );
  }
}
