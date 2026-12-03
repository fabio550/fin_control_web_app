import 'package:flutter/material.dart';

import '../../application/finance_store.dart';
import '../theme/app_icons.dart';
import 'category_label.dart';

class CategoryFields extends StatelessWidget {
  const CategoryFields({
    super.key,
    required this.store,
    required this.value,
    required this.onChanged,
    this.type,
    this.required = false,
  });

  final FinanceStore store;
  final String value;
  final String? type;
  final bool required;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final categories = store
        .rows('categories')
        .where(
          (row) => !{'expense', 'income'}.contains(type) || row['type'] == type,
        )
        .toList();
    final path = store.categoryPath(value);
    final parent = path.isEmpty ? '' : path.first['id']!;
    final roots = categories.where((row) => (row['parent_id'] ?? '').isEmpty);
    final children = categories.where((row) {
      final ancestors = store.categoryPath(row['id']);
      return ancestors.length > 1 && ancestors.first['id'] == parent;
    }).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('category-$type-$parent'),
          initialValue: roots.any((row) => row['id'] == parent) ? parent : '',
          isExpanded: true,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          icon: const PhosphorIcon(PhosphorIconsRegular.caretDown, size: 18),
          decoration: const InputDecoration(
            labelText: 'Categoria',
            border: OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(
              value: '',
              child: CategoryLabel(store: store, value: ''),
            ),
            for (final row in roots)
              DropdownMenuItem(
                value: row['id'],
                child: CategoryLabel(store: store, value: row['id']),
              ),
          ],
          onChanged: (id) => onChanged(id ?? ''),
          validator: (id) => required && (id == null || id.isEmpty)
              ? 'Selecione a categoria'
              : null,
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          key: ValueKey('subcategory-$type-$parent-$value'),
          initialValue: children.any((row) => row['id'] == value) ? value : '',
          isExpanded: true,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          icon: const PhosphorIcon(PhosphorIconsRegular.caretDown, size: 18),
          decoration: InputDecoration(
            labelText: 'Subcategoria',
            helperText: parent.isEmpty
                ? 'Escolha uma categoria primeiro'
                : children.isEmpty
                ? 'Esta categoria não possui subcategorias'
                : null,
            border: const OutlineInputBorder(),
          ),
          items: [
            DropdownMenuItem(
              value: '',
              child: CategoryLabel(store: store, value: '', subcategory: true),
            ),
            for (final row in children)
              DropdownMenuItem(
                value: row['id'],
                child: CategoryLabel(
                  store: store,
                  value: row['id'],
                  subcategory: true,
                ),
              ),
          ],
          onChanged: parent.isEmpty || children.isEmpty
              ? null
              : (id) => onChanged(id == null || id.isEmpty ? parent : id),
        ),
      ],
    );
  }
}
