import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../domain/money.dart';
import '../../theme/app_tokens.dart';

/// Série de linha do dashboard.
class FinancialLineSeries {
  const FinancialLineSeries({
    required this.label,
    required this.color,
    required this.valuesCents,
    this.visible = true,
    this.startIndex = 0,
    this.dashed = false,
  });

  final String label;
  final Color color;
  final List<int> valuesCents;
  final bool visible;

  /// Índice-x do primeiro valor no eixo compartilhado (padrão 0). Permite
  /// desenhar séries segmentadas (histórico sólido + projeção tracejada) sobre
  /// um único eixo (§6.6).
  final int startIndex;

  /// Linha tracejada (estimativa) em vez de sólida (realizado) — §6.6.
  final bool dashed;
}

/// Gráfico de linhas do dashboard (adaptador sobre `fl_chart`, §18.4).
class FinancialLineChart extends StatelessWidget {
  const FinancialLineChart({
    super.key,
    required this.xLabels,
    required this.series,
    this.extraTooltipRows,
    this.showZeroLine = false,
  });

  final List<String> xLabels;
  final List<FinancialLineSeries> series;

  /// Linhas adicionais no tooltip (ex.: "Resultado: R$ …") — §5.3.
  final List<String> Function(int index)? extraTooltipRows;

  /// Linha de referência horizontal em y=0 (destaque de saldo negativo) — §6.6.
  final bool showZeroLine;

  @override
  Widget build(BuildContext context) {
    if (xLabels.isEmpty || series.isEmpty) return const SizedBox.shrink();
    final visible = series.where((s) => s.visible).toList();
    var maxCents = 0;
    var minCents = 0;
    for (final s in visible) {
      for (final v in s.valuesCents) {
        if (v > maxCents) maxCents = v;
        if (v < minCents) minCents = v;
      }
    }
    final maxY = (maxCents / 100) * 1.15 + 1;
    final minY = minCents < 0 ? (minCents / 100) * 1.15 - 1 : 0.0;

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (xLabels.length - 1).toDouble(),
        minY: minY,
        maxY: maxY,
        lineBarsData: [
          for (final s in visible)
            LineChartBarData(
              spots: [
                for (var i = 0; i < s.valuesCents.length; i++)
                  FlSpot((s.startIndex + i).toDouble(), s.valuesCents[i] / 100),
              ],
              color: s.color,
              isCurved: false,
              barWidth: 2.5,
              dashArray: s.dashed ? const [6, 4] : null,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: false,
                color: s.color.withValues(alpha: 0.08),
              ),
            ),
        ],
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: _interval(maxY - minY),
          getDrawingHorizontalLine: (_) => FlLine(
            color: DashboardColors.gridLine,
            strokeWidth: 1,
          ),
        ),
        extraLinesData: showZeroLine
            ? ExtraLinesData(
                horizontalLines: [
                  HorizontalLine(
                    y: 0,
                    color: DashboardColors.zeroLine.withValues(alpha: 0.6),
                    strokeWidth: 1.2,
                    dashArray: [5, 3],
                  ),
                ],
              )
            : null,
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 52,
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
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final index = value.toInt();
                if (index < 0 || index >= xLabels.length) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    xLabels[index],
                    style: const TextStyle(fontSize: 10),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipItems: (touchedSpots) {
              if (touchedSpots.isEmpty) return const <LineTooltipItem?>[];
              final index = touchedSpots.first.x.toInt();
              final rows = <String>[
                for (final s in visible)
                  if (_valueAt(s, index) != null)
                    '${s.label}: ${formatMoney('${_valueAt(s, index)}')}',
                if (extraTooltipRows != null) ...extraTooltipRows!(index),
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
      ),
    );
  }

  int? _valueAt(FinancialLineSeries s, int index) {
    final local = index - s.startIndex;
    if (local < 0 || local >= s.valuesCents.length) return null;
    return s.valuesCents[local];
  }

  static String _compactMoney(double reais) {
    if (reais >= 1000) return 'R\$ ${(reais / 1000).toStringAsFixed(0)}k';
    if (reais <= -1000) return 'R\$ ${(reais / 1000).toStringAsFixed(0)}k';
    return 'R\$ ${reais.toStringAsFixed(0)}';
  }

  static double _interval(double range) {
    if (range <= 100) return 20;
    if (range <= 1000) return 200;
    if (range <= 10000) return 2000;
    if (range <= 100000) return 20000;
    return 50000;
  }
}
