import 'package:flutter/material.dart';

/// Item de legenda (série com cor, padrão e estado de visibilidade).
class ChartLegendItem {
  const ChartLegendItem({
    required this.label,
    required this.color,
    this.visible = true,
    this.dashed = false,
  });

  final String label;
  final Color color;
  final bool visible;

  /// Linha tracejada (série projetada/estimada) em vez de sólida — §3.2.
  final bool dashed;
}

/// Legenda interativa que permite ocultar/exibir séries (§11.3).
///
/// Mantém-se *stateless*: o estado de visibilidade pertence ao widget pai (ex.:
/// `SeriesToggleChartCard`), que re-renderiza a legenda e o gráfico juntos. O
/// swatch distingue sólido × tracejado para que a identidade da série não
/// dependa apenas da cor (§3.2).
class ChartLegend extends StatelessWidget {
  const ChartLegend({
    super.key,
    required this.items,
    required this.onToggle,
  });

  final List<ChartLegendItem> items;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (var index = 0; index < items.length; index++)
          Semantics(
            button: true,
            selected: items[index].visible,
            label: 'Série ${items[index].label}',
            child: InkWell(
              onTap: () => onToggle(index),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _swatch(items[index]),
                    const SizedBox(width: 6),
                    Text(
                      items[index].label,
                      style: TextStyle(
                        fontSize: 12,
                        color: items[index].visible
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).disabledColor,
                        decoration: items[index].visible
                            ? TextDecoration.none
                            : TextDecoration.lineThrough,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _swatch(ChartLegendItem item) {
    final color = item.color;
    if (item.dashed) {
      return CustomPaint(
        size: const Size(12, 12),
        painter: _DashedSwatchPainter(color),
      );
    }
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: item.visible ? color : Colors.transparent,
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _DashedSwatchPainter extends CustomPainter {
  const _DashedSwatchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const dash = 3.0;
    const gap = 2.0;
    var x = 0.0;
    while (x < size.width) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset((x + dash).clamp(0, size.width), size.height / 2),
        paint,
      );
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedSwatchPainter oldDelegate) =>
      oldDelegate.color != color;
}
