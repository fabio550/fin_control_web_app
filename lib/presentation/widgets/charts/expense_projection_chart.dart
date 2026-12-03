import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../application/expense_projection.dart';
import '../../../application/finance_store.dart';

class ExpenseProjectionChart extends StatefulWidget {
  const ExpenseProjectionChart({super.key, required this.projection});

  final ExpenseProjection projection;

  @override
  State<ExpenseProjectionChart> createState() => _ExpenseProjectionChartState();
}

class _ExpenseProjectionChartState extends State<ExpenseProjectionChart> {
  int _selectedIndex = 0;
  bool _showConsigned = true;
  bool _showAtacadao = true;

  static const _monthNames = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]}/${(month.year % 100).toString().padLeft(2, '0')}';

  Widget _legend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(label),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final months = widget.projection.months;
    if (months.isEmpty) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final loanColor = colors.primary;
    final consignedColor = colors.error;
    final purchaseColor = colors.tertiary;
    const atacadaoColor = Color(0xFFD49236);
    final recurringColor = colors.secondary;
    final visibleTotals = [
      for (final month in months)
        month.visibleTotalCents(
          includeConsigned: _showConsigned,
          includeAtacadao: _showAtacadao,
        ),
    ];
    const maxCents = 700000; // R$ 7.000,00 em centavos.
    final selected = months[_selectedIndex.clamp(0, months.length - 1)];
    final selectedTotal = selected.visibleTotalCents(
      includeConsigned: _showConsigned,
      includeAtacadao: _showAtacadao,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Projeção mensal de despesas',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Próximos ${months.length} meses · parcelas pendentes e despesas recorrentes ativas',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilterChip(
                  label: const Text('Mostrar consignados'),
                  selected: _showConsigned,
                  onSelected: (value) => setState(() => _showConsigned = value),
                ),
                FilterChip(
                  label: const Text('Mostrar Atacadão I–III'),
                  selected: _showAtacadao,
                  onSelected: (value) => setState(() => _showAtacadao = value),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 18,
              runSpacing: 8,
              children: [
                _legend(loanColor, 'Empréstimos'),
                if (_showConsigned) _legend(consignedColor, 'Consignados'),
                _legend(purchaseColor, 'Compras parceladas'),
                if (_showAtacadao) _legend(atacadaoColor, 'Atacadão I–III'),
                _legend(recurringColor, 'Recorrentes'),
                _legend(colors.onSurface, 'Total mensal (linha)'),
              ],
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                const plotHeight = 176.0;
                  const labelHeight = 40.0;
                const axisWidth = 105.0;
                final available = math.max(
                  0.0,
                  constraints.maxWidth - axisWidth,
                );
                final plotWidth = math.max(available, months.length * 68.0);
                final barSlot = plotWidth / months.length;
                List<(double, Color)> barSegments(
                  ExpenseProjectionMonth month,
                ) {
                  final sources = <(int, Color)>[
                    (month.loansCents, loanColor),
                    if (_showConsigned)
                      (month.consignedLoansCents, consignedColor),
                    (month.purchasesCents, purchaseColor),
                    if (_showAtacadao)
                      (month.atacadaoPurchasesCents, atacadaoColor),
                    (month.recurringCents, recurringColor),
                  ];
                  var used = 0;
                  final visible = <(double, Color)>[];
                  for (final (amount, color) in sources) {
                    final shown = math.min(amount, maxCents - used);
                    if (shown <= 0) break;
                    visible.add((plotHeight * shown / maxCents, color));
                    used += shown;
                  }
                  return visible;
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: axisWidth,
                      height: plotHeight + labelHeight,
                      child: Stack(
                        children: [
                          Positioned(
                            top: 0,
                            child: Text(
                              formatMoney('$maxCents'),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          Positioned(
                            top: plotHeight / 2 - 7,
                            child: Text(
                              formatMoney('${maxCents ~/ 2}'),
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          Positioned(
                            top: plotHeight - 12,
                            child: Text(
                              'R\$ 0',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: plotWidth,
                          height: plotHeight + labelHeight,
                          child: Stack(
                            children: [
                              for (final fraction in [0.0, 0.5, 1.0])
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: plotHeight * fraction,
                                  child: Divider(
                                    height: 1,
                                    color: colors.outlineVariant,
                                  ),
                                ),
                              Row(
                                children: [
                                  for (final (index, month) in months.indexed)
                                    SizedBox(
                                      width: barSlot,
                                      child: Tooltip(
                                        message:
                                            '${_monthLabel(month.month)} · ${formatMoney('${visibleTotals[index]}')}',
                                        child: InkWell(
                                          onTap: () => setState(
                                            () => _selectedIndex = index,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          child: Column(
                                            children: [
                                              Container(
                                                height: plotHeight,
                                                alignment:
                                                    Alignment.bottomCenter,
                                                decoration: BoxDecoration(
                                                  color: index == _selectedIndex
                                                      ? colors.primaryContainer
                                                            .withValues(
                                                              alpha: 0.28,
                                                            )
                                                      : null,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: SizedBox(
                                                  width: math.min(
                                                    34,
                                                    barSlot - 16,
                                                  ),
                                                  child: Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment.end,
                                                    children: [
                                                      for (final segment
                                                          in barSegments(month))
                                                        Container(
                                                          height: segment.$1,
                                                          color: segment.$2,
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                _monthLabel(month.month),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall,
                                                textAlign: TextAlign.center,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                top: 0,
                                height: plotHeight,
                                child: IgnorePointer(
                                  child: CustomPaint(
                                    painter: _MonthlyTotalLinePainter(
                                      values: visibleTotals,
                                      maxValue: maxCents,
                                      color: colors.onSurface,
                                      pointFill: colors.surface,
                                      selectedIndex: _selectedIndex,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Escala fixa até R\$ 7.000. Valores acima do teto aparecem no topo; o total real está abaixo.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Text(
              '${_monthLabel(selected.month)} · ${formatMoney('$selectedTotal')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text('Empréstimos ${formatMoney('${selected.loansCents}')}'),
                if (_showConsigned)
                  Text(
                    'Consignados ${formatMoney('${selected.consignedLoansCents}')}',
                  ),
                Text('Parceladas ${formatMoney('${selected.purchasesCents}')}'),
                if (_showAtacadao)
                  Text(
                    'Atacadão I–III ${formatMoney('${selected.atacadaoPurchasesCents}')}',
                  ),
                Text(
                  'Recorrentes ${formatMoney('${selected.recurringCents}')}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Parcelas vencidas e ainda pendentes entram no primeiro mês. Pagamentos históricos e já registrados ficam fora.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthlyTotalLinePainter extends CustomPainter {
  const _MonthlyTotalLinePainter({
    required this.values,
    required this.maxValue,
    required this.color,
    required this.pointFill,
    required this.selectedIndex,
  });

  final List<int> values;
  final int maxValue;
  final Color color;
  final Color pointFill;
  final int selectedIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || maxValue <= 0) return;
    final slot = size.width / values.length;
    final points = <Offset>[
      for (final (index, value) in values.indexed)
        Offset(
          (index + 0.5) * slot,
          (size.height * (1 - value / maxValue)).clamp(3.0, size.height - 3.0),
        ),
    ];
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (index, point) in points.indexed) {
      canvas.drawCircle(
        point,
        index == selectedIndex ? 5 : 3.5,
        Paint()..color = pointFill,
      );
      canvas.drawCircle(
        point,
        index == selectedIndex ? 5 : 3.5,
        Paint()
          ..color = color
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MonthlyTotalLinePainter oldDelegate) =>
      oldDelegate.maxValue != maxValue ||
      oldDelegate.color != color ||
      oldDelegate.pointFill != pointFill ||
      oldDelegate.selectedIndex != selectedIndex ||
      !listEquals(oldDelegate.values, values);
}
