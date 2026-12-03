import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import 'package:flutter/services.dart';

import '../theme/app_shapes.dart';

/// Changes remain local until Enter. Escape and outside clicks discard the draft.
class InlineEditCell extends StatefulWidget {
  const InlineEditCell({
    super.key,
    required this.value,
    required this.child,
    required this.onCommit,
    this.options,
    this.optionIcons,
    this.onDelete,
  });

  final String value;
  final Widget child;
  final Future<void> Function(String)? onCommit;
  final Map<String, String>? options;
  final Map<String, Object>? optionIcons;
  final VoidCallback? onDelete;

  @override
  State<InlineEditCell> createState() => _InlineEditCellState();
}

class _InlineEditCellState extends State<InlineEditCell> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _tapGroup = Object();
  bool _editing = false;
  bool _saving = false;
  String? _choice;
  String _query = '';
  double _width = 240;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _begin() {
    if (_editing || widget.onCommit == null) return;
    final box = context.findRenderObject();
    if (box is RenderBox) _width = box.size.width;
    _controller.text = widget.options?[widget.value] ?? widget.value;
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _controller.text.length,
    );
    setState(() {
      _editing = true;
      _query = '';
      _choice = widget.value;
    });
    if (widget.options != null) _portal.show();
    _focus.requestFocus();
  }

  void _cancel() {
    if (!mounted || !_editing || _saving) return;
    _portal.hide();
    setState(() => _editing = false);
    _focus.unfocus();
  }

  Future<void> _contextMenu(Offset position) async {
    if (widget.onDelete == null) return;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: const [PopupMenuItem(value: 'delete', child: Text('Excluir'))],
    );
    if (mounted && action == 'delete') widget.onDelete!();
  }

  Future<void> _commit() async {
    if (!_editing || _saving) return;
    var value = _controller.text.trim();
    if (widget.options != null) {
      final matching = widget.options!.entries
          .where(
            (entry) => entry.value.toLowerCase().contains(_query.toLowerCase()),
          )
          .toList();
      if (_choice != null && widget.options!.containsKey(_choice)) {
        value = _choice!;
      } else if (matching.isNotEmpty) {
        value = matching.first.key;
      } else {
        return;
      }
    }
    setState(() => _saving = true);
    try {
      if (value != widget.value) await widget.onCommit!(value);
      if (!mounted) return;
      _portal.hide();
      setState(() {
        _saving = false;
        _editing = false;
      });
      _focus.unfocus();
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Não foi possível salvar a alteração.',
          ),
        ),
      );
      _focus.requestFocus();
    }
  }

  Widget _options(BuildContext context) {
    final entries = widget.options!.entries
        .where(
          (entry) => entry.value.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();
    final media = MediaQuery.of(context);
    final box = this.context.findRenderObject();
    final bottom = box is RenderBox
        ? box.localToGlobal(Offset.zero).dy + box.size.height
        : 0.0;
    final openAbove = media.size.height - bottom < 160;
    return Positioned(
      width: math.min(
        math.max(180.0, _width),
        math.max(1.0, media.size.width - 24),
      ),
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        targetAnchor: openAbove ? Alignment.topLeft : Alignment.bottomLeft,
        followerAnchor: openAbove ? Alignment.bottomLeft : Alignment.topLeft,
        offset: Offset(0, openAbove ? -4 : 4),
        child: TapRegion(
          groupId: _tapGroup,
          child: Material(
            elevation: 6,
            borderRadius: appBorderRadius,
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240),
              child: entries.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Nenhuma opção encontrada.'),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return InkWell(
                          canRequestFocus: false,
                          onTap: _saving
                              ? null
                              : () {
                                  setState(() {
                                    _choice = entry.key;
                                    _controller.text = entry.value;
                                  });
                                  _commit();
                                },
                          child: Container(
                            color: _choice == entry.key
                                ? Theme.of(context).colorScheme.primaryContainer
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                if (widget.optionIcons?[entry.key]
                                    case final icon?) ...[
                                  PhosphorIcon(
                                    icon,
                                    size: 18,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Expanded(
                                  child: Text(
                                    entry.value,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _portal,
    overlayChildBuilder: _options,
    child: CompositedTransformTarget(
      link: _link,
      child: _editing
          ? Focus(
              onFocusChange: (focused) {
                if (!focused) _cancel();
              },
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.escape) {
                  _cancel();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                groupId: _tapGroup,
                controller: _controller,
                focusNode: _focus,
                readOnly: _saving,
                style: const TextStyle(fontSize: 12),
                textAlignVertical: TextAlignVertical.center,
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  border: const OutlineInputBorder(
                    borderRadius: appBorderRadius,
                  ),
                  suffixIcon: widget.options == null
                      ? null
                      : const PhosphorIcon(
                          PhosphorIconsRegular.caretDown,
                          size: 16,
                        ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: 20,
                    minHeight: 20,
                  ),
                ),
                onChanged: (text) => setState(() {
                  _query = text;
                  _choice = null;
                }),
                onSubmitted: (_) => _commit(),
                onTapOutside: (_) => _cancel(),
              ),
            )
          : MouseRegion(
              cursor: widget.onCommit == null
                  ? MouseCursor.defer
                  : SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onCommit == null ? null : _begin,
                onSecondaryTapUp: widget.onDelete == null
                    ? null
                    : (details) => _contextMenu(details.globalPosition),
                onLongPressStart: widget.onDelete == null
                    ? null
                    : (details) => _contextMenu(details.globalPosition),
                child: SizedBox(
                  width: double.infinity,
                  height: 40,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: widget.child,
                  ),
                ),
              ),
            ),
    ),
  );
}
