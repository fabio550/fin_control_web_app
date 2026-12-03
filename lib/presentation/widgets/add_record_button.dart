import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../theme/app_shapes.dart';

const recordControlHeight = 32.0;
const recordControlRadius = appBorderRadius;

class AddRecordButton extends StatelessWidget {
  const AddRecordButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: recordControlHeight,
    child: IconButton.filled(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: const PhosphorIcon(PhosphorIconsRegular.plus, size: 20),
      style: IconButton.styleFrom(
        shape: appControlShape,
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        padding: EdgeInsets.zero,
        minimumSize: const Size.square(recordControlHeight),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
      ),
    ),
  );
}
