import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import '../theme/app_shapes.dart';
import 'add_record_button.dart';

class ExpandableSearch extends StatefulWidget {
  const ExpandableSearch({
    super.key,
    required this.maxWidth,
    required this.onChanged,
  });

  final double maxWidth;
  final ValueChanged<String> onChanged;

  @override
  State<ExpandableSearch> createState() => _ExpandableSearchState();
}

class _ExpandableSearchState extends State<ExpandableSearch> {
  final _focus = FocusNode();
  final _controller = TextEditingController();
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (!_focus.hasFocus) _collapse();
  }

  void _collapse() {
    if (!_expanded) return;
    setState(() => _expanded = false);
    _focus.unfocus();
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeInOutCubic,
    width: _expanded ? widget.maxWidth : recordControlHeight,
    height: recordControlHeight,
    clipBehavior: Clip.antiAlias,
    decoration: const BoxDecoration(borderRadius: recordControlRadius),
    onEnd: () {
      if (_expanded) _focus.requestFocus();
    },
    child: _expanded
        ? TextField(
            focusNode: _focus,
            controller: _controller,
            onTapOutside: (_) => _collapse(),
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: 'Pesquisar',
              prefixIcon: const PhosphorIcon(
                PhosphorIconsRegular.magnifyingGlass,
                size: 20,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: recordControlHeight,
                minHeight: recordControlHeight,
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              border: const OutlineInputBorder(
                borderRadius: recordControlRadius,
              ),
              isDense: true,
            ),
            onChanged: widget.onChanged,
          )
        : IconButton.outlined(
            tooltip: 'Pesquisar',
            onPressed: () => setState(() => _expanded = true),
            icon: const PhosphorIcon(
              PhosphorIconsRegular.magnifyingGlass,
              size: 20,
            ),
            style: IconButton.styleFrom(
              shape: appControlShape,
              padding: EdgeInsets.zero,
              minimumSize: const Size.square(recordControlHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.standard,
            ),
          ),
  );
}
