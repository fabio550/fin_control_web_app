import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../application/installment_purchases.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import 'paginated_finance_table.dart';

class InstallmentPurchasesTable extends StatelessWidget {
  const InstallmentPurchasesTable({
    super.key,
    required this.rows,
    required this.store,
    required this.onEdit,
    required this.onDetails,
  });

  final List<FinanceRecord> rows;
  final FinanceStore store;
  final ValueChanged<FinanceRecord> onEdit;
  final ValueChanged<FinanceRecord> onDetails;

  @override
  Widget build(BuildContext context) {
    final service = InstallmentPurchases(store);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: PaginatedFinanceTable(
        rowCount: rows.length,
        itemLabel: 'compras parceladas',
        emptyLabel: 'Nenhuma compra parcelada',
        emptyMessage:
            'Adicione uma compra parcelada para acompanhar os repasses.',
        emptyIcon: PhosphorIconsDuotone.calendarDots,
        resetKey: Object.hashAll(rows.map((row) => row['id'])),
        onRowTap: (index) => onEdit(rows[index]),
        columns: const [
          DataColumn(label: Text('Compra')),
          DataColumn(label: Text('Pessoa a reembolsar')),
          DataColumn(label: Text('Categoria')),
          DataColumn(label: Text('Valor da parcela'), numeric: true),
          DataColumn(label: Text('Valor total'), numeric: true),
          DataColumn(label: Text('Restante'), numeric: true),
          DataColumn(label: Text('Parcelas')),
          DataColumn(label: Text('Próximo vencimento')),
          DataColumn(label: Text('Ações')),
        ],
        rowBuilder: (index) {
          final purchase = rows[index];
          final installments = service.installments(purchase['id']!);
          final paid = installments.where(service.isPaid).length;
          final pending = installments
              .where((row) => !service.isPaid(row))
              .toList();
          final remaining = pending.fold<int>(
            0,
            (sum, row) => sum + int.parse(row['amount_cents']!),
          );
          final next = pending.isEmpty
              ? null
              : DateTime.tryParse(pending.first['due_date'] ?? '');
          return DataRow(
            key: ValueKey(purchase['id']),
            cells: [
              DataCell(Text(purchase['description'] ?? '')),
              DataCell(Text(purchase['payer_name'] ?? '')),
              DataCell(Text(store.categoryLabel(purchase['category_id']))),
              DataCell(
                Text(
                  formatMoney(
                    pending.isNotEmpty
                        ? pending.first['amount_cents']
                        : installments.isNotEmpty
                        ? installments.last['amount_cents']
                        : null,
                  ),
                ),
              ),
              DataCell(Text(formatMoney(purchase['total_amount_cents']))),
              DataCell(Text(formatMoney('$remaining'))),
              DataCell(
                Text('$paid/${purchase['total_installments']} quitadas'),
              ),
              DataCell(Text(next == null ? 'Quitada' : formatDate(next))),
              DataCell(
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Ver parcelas',
                      onPressed: () => onDetails(purchase),
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.listBullets,
                        size: 18,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Editar compra parcelada',
                      onPressed: () => onEdit(purchase),
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.pencilSimple,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
