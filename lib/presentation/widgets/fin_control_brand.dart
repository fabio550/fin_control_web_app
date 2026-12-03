import 'dart:math' as math;

import 'package:flutter/material.dart';

const _brandGreen = Color(0xFF123B35);
const _brandMint = Color(0xFF70D6A0);

/// Original Fin Control mark: growing balance bars crossed by an upward trend.
class FinControlMark extends StatelessWidget {
  const FinControlMark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _brandGreen,
        borderRadius: BorderRadius.circular(size * .27),
      ),
      child: CustomPaint(painter: _MarkPainter()),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    final bars = Paint()..color = _brandMint;
    for (final bar in const [
      (11.0, 26.0, 6.0, 11.0),
      (21.0, 20.0, 6.0, 17.0),
      (31.0, 13.0, 6.0, 24.0),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(bar.$1 * s, bar.$2 * s, bar.$3 * s, bar.$4 * s),
          Radius.circular(2 * s),
        ),
        bars,
      );
    }
    final trend = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(10 * s, 22 * s)
      ..lineTo(20 * s, 17 * s)
      ..lineTo(28 * s, 18 * s)
      ..lineTo(38 * s, 9 * s)
      ..moveTo(31 * s, 9 * s)
      ..lineTo(38 * s, 9 * s)
      ..lineTo(38 * s, 16 * s);
    canvas.drawPath(path, trend);
  }

  @override
  bool shouldRepaint(covariant _MarkPainter oldDelegate) => false;
}

class FinControlLoading extends StatefulWidget {
  const FinControlLoading({super.key, required this.message});
  final String message;

  @override
  State<FinControlLoading> createState() => _FinControlLoadingState();
}

class _FinControlLoadingState extends State<FinControlLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AnimatedBuilder(
        animation: _animation,
        builder: (context, _) => Transform.scale(
          scale: .92 + .08 * math.sin(_animation.value * math.pi * 2),
          child: const FinControlMark(size: 64),
        ),
      ),
      const SizedBox(height: 20),
      Text(widget.message, textAlign: TextAlign.center),
      const SizedBox(height: 14),
      SizedBox(
        width: 42,
        height: 8,
        child: AnimatedBuilder(
          animation: _animation,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (index) {
              final phase = (_animation.value * 3 - index).abs() % 3;
              final active = phase < 1;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active
                      ? _brandGreen
                      : _brandMint.withValues(alpha: .45),
                  shape: BoxShape.circle,
                ),
              );
            }),
          ),
        ),
      ),
    ],
  );
}
