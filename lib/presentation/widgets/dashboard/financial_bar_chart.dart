import 'package:flutter/material.dart';

import '../../../domain/money.dart';
import 'dashboard_shared.dart';

/// Barra horizontal do ranking de categorias (§5.4).
///
/// Renderizador próprio (não `fl_chart`): barras proporcionais simples e
/// acessíveis, mantendo os totais monetários em centavos.
class FinancialBarChart extends StatelessWidget {
  const FinancialBarChart({
    super.key,
    required this.items,
    this.onItemTap,
  });

  /// (rótulo, total em centavos, percentual).
  final List<(String, int, double)> items;
  final ValueChanged<String>? onItemTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final maxCents = items.map((i) => i.$2).reduce((a, b) => a > b ? a : b);
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final (label, cents, percent) = items[index];
        final fraction = maxCents == 0 ? 0.0 : cents / maxCents;
        return InkWell(
          onTap: onItemTap == null ? null : () => onItemTap!(label),
          borderRadius: BorderRadius.circular(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    formatMoney('$cents'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: moneyFontFeatures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 8,
                        backgroundColor: DashboardColors.gridLine,
                        color: expenseColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 48,
                    child: Text(
                      '${percent.toStringAsFixed(0)}%',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).disabledColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
