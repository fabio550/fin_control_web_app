import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/money.dart';
import '../../theme/app_tokens.dart';

/// Série de colunas do gráfico combinado (§6.2).
class FinancialBarSeries {
  const FinancialBarSeries({
    required this.label,
    required this.color,
    required this.valuesCents,
    this.visible = true,
  });

  final String label;
  final Color color;
  final List<int> valuesCents;
  final bool visible;
}

/// Série de linha do gráfico combinado.
class FinancialOverlayLine {
  const FinancialOverlayLine({
    required this.label,
    required this.color,
    required this.valuesCents,
    this.visible = true,
  });

  final String label;
  final Color color;
  final List<int> valuesCents;
  final bool visible;
}

/// Gráfico combinado (colunas + linha) do §6.2.
///
/// Renderiza colunas agrupadas (receitas/despesas) e uma linha sobreposta
/// (resultado) compartilhando o mesmo eixo monetário (§6.2). Encapsula o
/// `fl_chart` (adaptador próprio, §18.4).
class FinancialCombinedChart extends StatelessWidget {
  const FinancialCombinedChart({
    super.key,
    required this.xLabels,
    required this.bars,
    required this.line,
  });

  final List<String> xLabels;
  final List<FinancialBarSeries> bars;
  final FinancialOverlayLine line;

  static const _leftSize = 52.0;
  static const _bottomSize = 28.0;

  @override
  Widget build(BuildContext context) {
    final visibleBars = bars.where((b) => b.visible).toList();
    if (xLabels.isEmpty || visibleBars.isEmpty && !line.visible) {
      return const SizedBox.shrink();
    }
    var minCents = 0;
    var maxCents = 0;
    for (final bar in visibleBars) {
      for (final value in bar.valuesCents) {
        if (value < minCents) minCents = value;
        if (value > maxCents) maxCents = value;
      }
    }
    if (line.visible) {
      for (final value in line.valuesCents) {
        if (value < minCents) minCents = value;
        if (value > maxCents) maxCents = value;
      }
    }
    final minY = minCents < 0 ? (minCents / 100) * 1.15 : 0.0;
    final maxY = maxCents > 0 ? (maxCents / 100) * 1.15 + 1 : 1.0;

    return Stack(
      children: [
        if (visibleBars.isNotEmpty)
          BarChart(_barChartData(minY, maxY, visibleBars)),
        if (line.visible)
          LineChart(_lineChartData(minY, maxY, visibleBars)),
      ],
    );
  }

  BarChartData _barChartData(
    double minY,
    double maxY,
    List<FinancialBarSeries> visibleBars,
  ) {
    return BarChartData(
      minY: minY,
      maxY: maxY,
      barGroups: [
        for (var i = 0; i < xLabels.length; i++)
          BarChartGroupData(
            x: i,
            barsSpace: 2,
            barRods: [
              for (final bar in visibleBars)
                BarChartRodData(
                  toY: bar.valuesCents[i] / 100,
                  color: bar.color,
                  width: visibleBars.length > 1 ? 8 : 14,
                  borderRadius: BorderRadius.circular(2),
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
            final label = visibleBars[rodIndex].label;
            return BarTooltipItem(
              '$label: ${formatMoney('${visibleBars[rodIndex].valuesCents[group.x]}')}',
              const TextStyle(fontSize: 12, color: Colors.white),
            );
          },
        ),
      ),
    );
  }

  LineChartData _lineChartData(
    double minY,
    double maxY,
    List<FinancialBarSeries> visibleBars,
  ) {
    return LineChartData(
      minY: minY,
      maxY: maxY,
      lineBarsData: [
        LineChartBarData(
          spots: [
            for (var i = 0; i < xLabels.length; i++)
              FlSpot(i.toDouble(), line.valuesCents[i] / 100),
          ],
          color: line.color,
          isCurved: false,
          barWidth: 2.5,
          dotData: const FlDotData(show: true),
          belowBarData: BarAreaData(show: false),
        ),
      ],
      gridData: FlGridData(show: false),
      borderData: FlBorderData(show: false),
      titlesData: _titles(),
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipItems: (touchedSpots) {
            final index = touchedSpots.first.x.toInt();
            final rows = <String>[
              for (final bar in visibleBars)
                '${bar.label}: ${formatMoney('${bar.valuesCents[index]}')}',
              '${line.label}: ${formatMoney('${line.valuesCents[index]}')}',
            ];
            return [
              LineTooltipItem(
                rows.join('\n'),
                const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ];
          },
        ),
      ),
    );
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
    return 'R\$ ${reais.toStringAsFixed(0)}';
  }
}
