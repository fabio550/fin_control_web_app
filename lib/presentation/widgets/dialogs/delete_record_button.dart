import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../add_record_button.dart';
import '../../theme/app_shapes.dart';

class DeleteRecordButton extends StatelessWidget {
  const DeleteRecordButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Excluir',
    this.danger = false,
  });

  final VoidCallback? onPressed;
  final String tooltip;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: recordControlHeight,
      child: IconButton.filled(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: const PhosphorIcon(PhosphorIconsRegular.trash, size: 20),
        style: IconButton.styleFrom(
          shape: appControlShape,
          backgroundColor: danger ? colors.errorContainer : colors.primary,
          foregroundColor: danger ? colors.onErrorContainer : colors.onPrimary,
          padding: EdgeInsets.zero,
          minimumSize: const Size.square(recordControlHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      ),
    );
  }
}
