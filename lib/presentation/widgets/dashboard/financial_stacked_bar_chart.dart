import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/money.dart';
import '../../theme/app_tokens.dart';
import 'financial_combined_chart.dart' show FinancialBarSeries;

/// Colunas empilhadas (§9.3): cada coluna soma as séries visíveis, de modo que
/// a altura total representa `soma(amortização, juros, encargos, …)`.
///
/// Renderizador próprio encapsulando `fl_chart` (§18.4). Não altera os valores
/// nem os contratos — apenas a composição visual. O tooltip mostra a abertura
/// completa do período.
class FinancialStackedBarChart extends StatelessWidget {
  const FinancialStackedBarChart({
    super.key,
    required this.xLabels,
    required this.series,
    this.totalLabel = 'Total',
  });

  final List<String> xLabels;
  final List<FinancialBarSeries> series;

  /// Rótulo do total no tooltip.
  final String totalLabel;

  static const _leftSize = 52.0;
  static const _bottomSize = 28.0;

  @override
  Widget build(BuildContext context) {
    final visible = series.where((s) => s.visible).toList();
    if (xLabels.isEmpty || visible.isEmpty) return const SizedBox.shrink();

    var maxCents = 0;
    for (var i = 0; i < xLabels.length; i++) {
      var total = 0;
      for (final s in visible) {
        total += s.valuesCents[i];
      }
      if (total > maxCents) maxCents = total;
    }
    final maxY = maxCents > 0 ? (maxCents / 100) * 1.15 + 1 : 1.0;

    return BarChart(
      BarChartData(
        minY: 0,
        maxY: maxY,
        barGroups: [
          for (var i = 0; i < xLabels.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                for (var s = 0; s < visible.length; s++)
                  BarChartRodData(
                    fromY: _bottom(visible, i, s),
                    toY: _bottom(visible, i, s) +
                        visible[s].valuesCents[i] / 100,
                    color: visible[s].color,
                    width: 18,
                    borderRadius: BorderRadius.zero,
                  ),
              ],
            ),
        ],
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: DashboardColors.gridLine,
            strokeWidth: 1,
          ),
        ),
        borderData: FlBorderData(show: false),
        titlesData: _titles(),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipItem: (group, groupIndex, rod, rodIndex) {
              var total = 0;
              final rows = <String>[
                for (final s in visible)
                  if (s.valuesCents[group.x] != 0) ...[
                    '${s.label}: ${formatMoney('${s.valuesCents[group.x]}')}',
                  ],
              ];
              for (final s in visible) {
                total += s.valuesCents[group.x];
              }
              rows.add('$totalLabel: ${formatMoney('$total')}');
              return BarTooltipItem(
                rows.join('\n'),
                const TextStyle(fontSize: 12, color: Colors.white),
              );
            },
          ),
        ),
      ),
    );
  }

  double _bottom(List<FinancialBarSeries> visible, int index, int seriesIndex) {
    var bottom = 0.0;
    for (var s = 0; s < seriesIndex; s++) {
      bottom += visible[s].valuesCents[index] / 100;
    }
    return bottom;
  }

  FlTitlesData _titles() {
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: _leftSize,
          getTitlesWidget: (value, meta) => Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              _compactMoney(value),
              style: const TextStyle(fontSize: 10),
            ),
          ),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          interval: 1,
          reservedSize: _bottomSize,
          getTitlesWidget: (value, meta) {
            final index = value.toInt();
            if (index < 0 || index >= xLabels.length) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(xLabels[index], style: const TextStyle(fontSize: 10)),
            );
          },
        ),
      ),
    );
  }

  static String _compactMoney(double reais) {
    if (reais >= 1000) return 'R\$ ${(reais / 1000).toStringAsFixed(0)}k';
    if (reais <= -1000) return 'R\$ ${(reais / 1000).toStringAsFixed(0)}k';
    return 'R\$ ${reais.toStringAsFixed(0)}';
  }
}
