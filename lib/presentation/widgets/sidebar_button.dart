import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../theme/app_shapes.dart';

class SidebarButton extends StatelessWidget {
  const SidebarButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.selected = false,
    this.indented = false,
    this.trailing,
    this.compact = false,
  });

  final bool compact;
  final String label;
  final Object icon;
  final VoidCallback onTap;
  final bool selected;
  final bool indented;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => compact
      ? SizedBox(
          height: 48,
          child: Center(
            child: IconButton(
              tooltip: label,
              onPressed: onTap,
              style: IconButton.styleFrom(
                backgroundColor: selected ? const Color(0xFFEFF6FF) : null,
                foregroundColor: selected ? const Color(0xFF1D4ED8) : null,
              ),
              icon: PhosphorIcon(
                selected ? icon : regularMenuIcon(icon),
                size: indented ? 18 : 22,
              ),
            ),
          ),
        )
      : ListTile(
          dense: indented,
          minTileHeight: indented ? 40 : null,
          minVerticalPadding: indented ? 4 : null,
          selected: selected,
          selectedTileColor: const Color(0xFFEFF6FF),
          selectedColor: const Color(0xFF1D4ED8),
          shape: appControlShape,
          contentPadding: EdgeInsets.only(left: indented ? 44 : 28, right: 20),
          leading: PhosphorIcon(
            selected ? icon : regularMenuIcon(icon),
            size: indented ? 17 : 21,
          ),
          title: Text(label, style: TextStyle(fontSize: indented ? 12 : 13)),
          trailing: trailing,
          onTap: onTap,
        );
}
