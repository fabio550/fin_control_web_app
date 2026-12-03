import 'package:flutter/material.dart';

import '../../application/finance_store.dart';
import '../theme/app_icons.dart';

class CategoryLabel extends StatelessWidget {
  const CategoryLabel({
    super.key,
    required this.store,
    required this.value,
    this.subcategory = false,
    this.fullPath = false,
  });

  final FinanceStore store;
  final String? value;
  final bool subcategory;
  final bool fullPath;

  @override
  Widget build(BuildContext context) {
    final path = store.categoryPath(value);
    final name = path.isEmpty ? '' : path.first['name'] ?? '';
    final label = fullPath
        ? store.categoryLabel(value)
        : subcategory
        ? store.subcategoryName(value)
        : store.categoryName(value);
    final showSubcategory = subcategory || (fullPath && path.length > 1);
    final subname = path.length > 1 ? path.last['name'] ?? '' : '';
    return Row(
      children: [
        CategoryGlyph(
          parent: showSubcategory ? name : '',
          name: showSubcategory ? subname : name,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }
}
