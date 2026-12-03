import 'package:flutter/material.dart';

/// Navegação horizontal por abas do dashboard (§2, §3.1).
///
/// Exibe somente as abas efetivamente prontas (§0.2, §15). Usa `Wrap` para
/// quebrar linha em telas estreitas em vez de rolar horizontalmente (decisão
/// da Fase 3 corrigida), mantendo todas as abas visíveis e operáveis por
/// teclado (§14.11).
class DashboardTabBar extends StatelessWidget {
  const DashboardTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  /// (índice, rótulo).
  final List<(int, String)> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (index, label) in tabs) _tab(context, index, label),
      ],
    );
  }

  Widget _tab(BuildContext context, int index, String label) {
    final isSelected = index == selected;
    return Semantics(
      button: true,
      selected: isSelected,
      label: 'Aba $label',
      child: InkWell(
        onTap: () => onSelected(index),
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Colors.transparent,
              ),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).disabledColor,
            ),
          ),
        ),
      ),
    );
  }
}
