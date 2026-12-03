import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Shared scrolling behavior for every data table in the app.
class HorizontalTableScroll extends StatefulWidget {
  const HorizontalTableScroll({super.key, required this.child});
  final Widget child;

  @override
  State<HorizontalTableScroll> createState() => _HorizontalTableScrollState();
}

class _HorizontalTableScrollState extends State<HorizontalTableScroll> {
  final _controller = ScrollController();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _controller,
    thumbVisibility: true,
    trackVisibility: true,
    interactive: true,
    thickness: 10,
    scrollbarOrientation: ScrollbarOrientation.bottom,
    notificationPredicate: (notification) =>
        notification.metrics.axis == Axis.horizontal,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(
        scrollbars: false,
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.invertedStylus,
          PointerDeviceKind.trackpad,
        },
      ),
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 14),
        child: widget.child,
      ),
    ),
  );
}
