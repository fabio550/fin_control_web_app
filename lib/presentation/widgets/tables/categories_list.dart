import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import '../../../application/finance_store.dart';
import '../inline_record_cell.dart';

class CategoriesList extends StatelessWidget {
  const CategoriesList({
    super.key,
    required this.store,
    required this.query,
    required this.onEdit,
    required this.onDelete,
    this.onAddSubcategory,
  });

  final FinanceStore store;
  final String query;
  final ValueChanged<FinanceRecord> onEdit;
  final ValueChanged<FinanceRecord> onDelete;
  final ValueChanged<FinanceRecord>? onAddSubcategory;

  @override
  Widget build(BuildContext context) {
    final categories = store.rows('categories');
    final search = query.trim().toLowerCase();
    final visible = <String>{};
    for (final row in categories) {
      final type = row['type'] == 'income' ? 'Receita' : 'Despesa';
      if ('$type ${store.categoryLabel(row['id'])}'.toLowerCase().contains(
        search,
      )) {
        visible.addAll(
          store.categoryPath(row['id']).map((item) => item['id']!),
        );
      }
    }
    List<Widget> childrenOf(String parent, Set<String> ancestors, int depth) =>
        [
          for (final row in categories.where(
            (row) =>
                row['parent_id'] == parent &&
                visible.contains(row['id']) &&
                !ancestors.contains(row['id']),
          )) ...[
            Padding(
              padding: EdgeInsets.only(left: 20.0 * depth),
              child: _categoryRow(context, row, small: true),
            ),
            ...childrenOf(row['id']!, {...ancestors, row['id']!}, depth + 1),
          ],
        ];

    Widget group(String type, String title, double width) {
      final roots = categories
          .where(
            (row) =>
                row['type'] == type &&
                (row['parent_id'] ?? '').isEmpty &&
                visible.contains(row['id']),
          )
          .toList();
      return SizedBox(
        width: width,
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (roots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      search.isEmpty
                          ? 'Nenhuma categoria cadastrada.'
                          : 'Nenhuma categoria encontrada.',
                    ),
                  ),
                for (var index = 0; index < roots.length; index++) ...[
                  if (index > 0) const Divider(height: 24),
                  _categoryRow(context, roots[index]),
                  ...childrenOf(roots[index]['id']!, {roots[index]['id']!}, 1),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 16.0;
        final width = constraints.maxWidth >= 800
            ? (constraints.maxWidth - spacing) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            group('expense', 'Despesas', width),
            group('income', 'Receitas', width),
          ],
        );
      },
    );
  }

  Widget _categoryRow(
    BuildContext context,
    FinanceRecord row, {
    bool small = false,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CategoryGlyph(
            parent: small
                ? (store.categoryPath(row['id']).firstOrNull?['name'] ?? '')
                : '',
            name: row['name'] ?? '',
            size: small ? 18 : 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InlineRecordCell(
              store: store,
              table: 'categories',
              record: row,
              field: 'name',
              onDelete: () => onDelete(row),
              child: Text(
                row['name'] ?? '',
                style: small
                    ? theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      )
                    : theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
              ),
            ),
          ),
          if (!small && onAddSubcategory != null)
            IconButton(
              tooltip: 'Adicionar subcategoria',
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              onPressed: () => onAddSubcategory!(row),
              icon: const PhosphorIcon(PhosphorIconsRegular.plus),
            ),
        ],
      ),
    );
  }
}
