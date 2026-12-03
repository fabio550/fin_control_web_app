import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../category_label.dart';
import '../horizontal_table_scroll.dart';
import '../inline_record_cell.dart';

/// Documento comum para a prévia de importação e para a fatura arquivada.
class InvoiceStatement extends StatelessWidget {
  const InvoiceStatement({
    super.key,
    required this.header,
    required this.items,
    required this.store,
  });

  /// `card_name`, `reference_month`, `due_date`, `closing_date`, `total_cents`.
  final Map<String, dynamic> header;

  /// Lançamentos (transactions) da fatura. Itens sem `id` (prévia) apenas
  /// exibem a categoria; itens salvos permitem edição de categoria/subcategoria.
  final List<FinanceRecord> items;
  final FinanceStore store;

  static final PageStorageBucket _bucket = PageStorageBucket();

  static const _ink = Color(0xff222831);
  static const _muted = Color(0xff505a67);
  static const _rule = Color(0xffcfd4da);
  static const _tint = Color(0xfff3f5f7);
  static const _small = TextStyle(
    fontSize: 11,
    height: 1.4,
    color: _ink,
    fontFeatures: [FontFeature.tabularFigures()],
  );
  static const _heading = TextStyle(
    fontSize: 10.5,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: _ink,
  );

  String _money(int cents) => formatMoney('$cents');

  String _date(String value) =>
      value.split('-').length == 3 ? value.split('-').reversed.join('/') : value;

  String _month(String value) {
    final parts = value.split('-');
    return parts.length == 2 ? '${parts[1]}/${parts[0]}' : value;
  }

  Widget _field(String label, String value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _small.copyWith(color: _muted, fontSize: 10)),
          const SizedBox(height: 3),
          Text(
            value.isEmpty ? '—' : value,
            style: _small.copyWith(
              fontSize: strong ? 14 : 12,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _fields(List<Widget> cells) {
    return LayoutBuilder(
      builder: (context, c) {
        final count = c.maxWidth < 340
            ? 1
            : c.maxWidth < 550
            ? 2
            : cells.length;
        return DecoratedBox(
          decoration: BoxDecoration(border: Border.all(color: _rule)),
          child: Wrap(
            children: [
              for (final cell in cells)
                SizedBox(width: c.maxWidth / count, child: cell),
            ],
          ),
        );
      },
    );
  }

  Widget _description(FinanceRecord item) {
    final installment = item['installment_number'] ?? '';
    final total = item['installment_total'] ?? '';
    final parcel = installment.isNotEmpty && total.isNotEmpty
        ? ' · $installment/$total'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Text('${item['description']}$parcel', style: _small),
    );
  }

  Widget _categoryCell(FinanceRecord item, {required bool subcategory}) {
    final editable = (item['id'] ?? '').isNotEmpty;
    if (editable) {
      return InlineRecordCell(
        store: store,
        table: 'transactions',
        record: item,
        field: 'category_id',
        categoryPart: subcategory ? 'subcategory' : 'category',
        child: const SizedBox.shrink(),
      );
    }
    return CategoryLabel(
      store: store,
      value: item['category_id'],
      subcategory: subcategory,
    );
  }

  Widget _table(BuildContext context) {
    const widths = <(String, double?, bool)>[
      ('Data', 88, false),
      ('Descrição', null, false),
      ('Categoria', null, false),
      ('Subcategoria', null, false),
      ('Valor', 110, true),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
        final minWidth = 760.0 * scale;
        final scroll = c.maxWidth < minWidth;
        final table = SizedBox(
          width: scroll ? minWidth : c.maxWidth,
          child: DataTable(
            showCheckboxColumn: false,
            border: TableBorder.all(color: _rule, width: .7),
            headingRowColor: const WidgetStatePropertyAll(_tint),
            headingRowHeight: 35 * scale,
            dataRowMinHeight: 32 * scale,
            dataRowMaxHeight: double.infinity,
            headingTextStyle: _heading,
            dataTextStyle: _small,
            horizontalMargin: 10,
            columnSpacing: 18,
            columns: [
              for (final (label, width, numeric) in widths)
                DataColumn(
                  label: Text(label),
                  numeric: numeric,
                  columnWidth: width == null
                      ? const FlexColumnWidth()
                      : FixedColumnWidth(width * scale),
                ),
            ],
            rows: [
              for (final item in items)
                DataRow(
                  cells: [
                    DataCell(Text(_date(item['date'] ?? ''))),
                    DataCell(_description(item)),
                    DataCell(_categoryCell(item, subcategory: false)),
                    DataCell(_categoryCell(item, subcategory: true)),
                    DataCell(
                      Text(
                        formatMoney(item['amount_cents'] ?? '0'),
                        softWrap: false,
                        maxLines: 1,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          color: (item['type'] ?? '') == 'income'
                              ? (Theme.of(context).brightness ==
                                      Brightness.light
                                  ? Colors.green.shade800
                                  : Colors.green.shade200)
                              : Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
        return scroll ? HorizontalTableScroll(child: table) : table;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = (header['total_cents'] ?? 0) as int;
    return PageStorage(
      bucket: _bucket,
      child: Material(
      color: Colors.white,
      shape: const Border.fromBorderSide(BorderSide(color: _rule)),
      child: LayoutBuilder(
        builder: (context, c) => Padding(
          padding: EdgeInsets.all(c.maxWidth >= 700 ? 22 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                (header['card_name'] ?? '') as String,
                style: _heading.copyWith(color: _muted, letterSpacing: .7),
              ),
              const SizedBox(height: 3),
              const Text(
                'Fatura de cartão',
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 16),
              _fields([
                _field('Mês de referência', _month((header['reference_month'] ?? '') as String)),
                _field('Fechamento', _date((header['closing_date'] ?? '') as String)),
                _field('Vencimento', _date((header['due_date'] ?? '') as String)),
                ColoredBox(
                  color: _tint,
                  child: _field(
                    'Total da fatura',
                    total > 0 ? _money(total) : '',
                    strong: true,
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              _table(context),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
