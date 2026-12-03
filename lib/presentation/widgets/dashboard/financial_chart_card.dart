import 'package:flutter/material.dart';

import 'chart_legend.dart';

/// Card de gráfico com título, descrição, legenda e conteúdo (§3.3).
class FinancialChartCard extends StatelessWidget {
  const FinancialChartCard({
    super.key,
    required this.title,
    required this.child,
    this.description,
    this.legend,
    this.trailing,
    this.height = 260,
  });

  final String title;
  final String? description;
  final Widget child;
  final Widget? legend;
  final Widget? trailing;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.disabledColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  trailing!,
                ],
              ],
            ),
            if (legend != null) ...[
              const SizedBox(height: 12),
              legend!,
            ],
            const SizedBox(height: 16),
            SizedBox(height: height, width: double.infinity, child: child),
          ],
        ),
      ),
    );
  }
}

/// Extensão do `FinancialChartCard` que liga a `ChartLegend` à visibilidade das
/// séries do gráfico (§3.3, §11.3 — "ocultar/exibir séries").
///
/// O widget mantém o estado `visible` de cada série e re-renderiza a legenda e o
/// gráfico juntos. Reutiliza os componentes existentes (`FinancialChartCard` e
/// `ChartLegend`); não é uma variação duplicada.
class SeriesToggleChartCard extends StatefulWidget {
  const SeriesToggleChartCard({
    super.key,
    required this.title,
    required this.legendItems,
    required this.chartBuilder,
    this.description,
    this.trailing,
    this.height = 260,
  });

  final String title;
  final String? description;
  final List<ChartLegendItem> legendItems;
  final Widget Function(List<bool> visible) chartBuilder;
  final Widget? trailing;
  final double height;

  @override
  State<SeriesToggleChartCard> createState() => _SeriesToggleChartCardState();
}

class _SeriesToggleChartCardState extends State<SeriesToggleChartCard> {
  late final List<bool> _visible;

  @override
  void initState() {
    super.initState();
    _visible = [for (final item in widget.legendItems) item.visible];
  }

  @override
  Widget build(BuildContext context) {
    return FinancialChartCard(
      title: widget.title,
      description: widget.description,
      trailing: widget.trailing,
      height: widget.height,
      legend: ChartLegend(
        items: [
          for (var i = 0; i < widget.legendItems.length; i++)
            ChartLegendItem(
              label: widget.legendItems[i].label,
              color: widget.legendItems[i].color,
              dashed: widget.legendItems[i].dashed,
              visible: _visible[i],
            ),
        ],
        onToggle: (index) => setState(() => _visible[index] = !_visible[index]),
      ),
      child: widget.chartBuilder(_visible),
    );
  }
}
