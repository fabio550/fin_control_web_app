import 'package:flutter/material.dart';

import 'dialogs/delete_record_button.dart';
import '../theme/app_icons.dart';

class SelectionActions extends StatelessWidget {
  const SelectionActions({
    super.key,
    required this.selectedCount,
    required this.onSelectAll,
    required this.onClear,
    required this.onDelete,
    this.onConfirm,
    this.leading,
    this.deleteLabel,
  });

  final int selectedCount;
  final VoidCallback? onSelectAll;
  final VoidCallback? onClear;
  final VoidCallback? onDelete;
  final VoidCallback? onConfirm;
  final Widget? leading;
  final String? deleteLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ?leading,
            Text('$selectedCount selecionado(s)'),
            OutlinedButton.icon(
              onPressed: onSelectAll,
              icon: const PhosphorIcon(
                PhosphorIconsRegular.checkSquare,
                size: 18,
              ),
              label: const Text('Marcar tudo'),
            ),
            OutlinedButton.icon(
              onPressed: onClear,
              icon: const PhosphorIcon(PhosphorIconsRegular.square, size: 18),
              label: const Text('Desmarcar tudo'),
            ),
            if (deleteLabel == null)
              DeleteRecordButton(
                onPressed: onDelete,
                tooltip: 'Excluir selecionados',
              )
            else if (selectedCount > 0)
              OutlinedButton.icon(
                onPressed: onDelete,
                icon: const PhosphorIcon(PhosphorIconsRegular.trash, size: 18),
                label: Text(deleteLabel!),
              ),
          ],
        ),
      ),
      if (onConfirm != null) ...[
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: onConfirm,
          icon: const PhosphorIcon(PhosphorIconsRegular.checkCircle, size: 18),
          label: const Text('Confirmar'),
        ),
      ],
    ],
  );
}
