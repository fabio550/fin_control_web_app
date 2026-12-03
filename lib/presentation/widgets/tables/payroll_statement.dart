import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../horizontal_table_scroll.dart';

/// Common document layout for the import preview and the archived payslip.
class PayrollStatement extends StatelessWidget {
  const PayrollStatement({
    super.key,
    required this.sheet,
    required this.store,
    this.onEdit,
  });

  final Map<String, dynamic> sheet;
  final FinanceStore store;
  final ValueChanged<Map<String, dynamic>>? onEdit;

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

  Widget _field(String label, String value, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _small.copyWith(color: _muted, fontSize: 10)),
          const SizedBox(height: 3),
          Text(
            value,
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
        // Narrow documents keep paired fields side by side, wrapping long values.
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

  Widget _description(Map<String, dynamic> item) {
    final alias = (item['alias'] ?? '') as String;
    final details = [
      if (alias.isNotEmpty) item['label'],
      if ((item['category_id'] ?? '') != '')
        store.categoryLabel(item['category_id']),
      if ((item['loan_id'] ?? '') != '')
        store.referenceLabel('loan_contracts', item['loan_id']),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(alias.isEmpty ? item['label'] : alias, style: _small),
          if (details.isNotEmpty)
            Text(
              details.join(' · '),
              style: _small.copyWith(color: _muted, fontSize: 10),
            ),
        ],
      ),
    );
  }

  Widget _table(BuildContext context) {
    const widths = <(String, double?, bool)>[
      ('Código', 77, false),
      ('Denominação', null, false),
      ('Nat.', 47, false),
      ('Qtde.', 66, true),
      ('Unidade', 72, false),
      ('Período', 106, false),
      ('Vencimentos', 106, true),
      ('Descontos', 100, true),
    ];
    final rows = (sheet['items'] as List).cast<Map<String, dynamic>>();
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
        final minWidth = 820.0 * scale;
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
              for (final item in rows)
                DataRow(
                  onSelectChanged: onEdit == null ? null : (_) => onEdit!(item),
                  cells: [
                    DataCell(Text(item['code'])),
                    DataCell(_description(item)),
                    DataCell(Text(item['nature'])),
                    DataCell(Text(item['quantity'])),
                    DataCell(Text(item['unit'])),
                    DataCell(
                      Text(
                        (item['period'] as String).replaceAll(
                          RegExp(r'\s+(?=\d{2}/\d{2}/)'),
                          '\n',
                        ),
                      ),
                    ),
                    for (final side in ['income', 'expense'])
                      DataCell(
                        Text(
                          item['side'] == side
                              ? formatMoney(item['amount'].toString())
                                    .replaceFirst(r'R$ ', '')
                              : '',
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
    String money(String key) => formatMoney(sheet[key].toString());
    final month = (sheet['month'] as String).split('-').reversed.join('/');
    final date = (sheet['pay_date'] as String).split('-').reversed.join('/');
    return Material(
      color: Colors.white,
      shape: const Border.fromBorderSide(BorderSide(color: _rule)),
      child: LayoutBuilder(
        builder: (context, c) => Padding(
          padding: EdgeInsets.all(c.maxWidth >= 700 ? 22 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                sheet['employer'],
                style: _heading.copyWith(color: _muted, letterSpacing: .7),
              ),
              const SizedBox(height: 3),
              const Text(
                'Demonstrativo de pagamento',
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 16),
              _fields([
                _field('Tipo da folha', sheet['kind']),
                _field('Matrícula', sheet['registration']),
                _field('Competência', month),
                _field('Pagamento', date),
              ]),
              const SizedBox(height: 16),
              _table(context),
              const SizedBox(height: 16),
              _fields([
                _field('Total de vencimentos', money('gross')),
                _field('Total de descontos', money('discounts')),
                ColoredBox(
                  color: _tint,
                  child: _field(
                    'Líquido a receber',
                    money('net'),
                    strong: true,
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
