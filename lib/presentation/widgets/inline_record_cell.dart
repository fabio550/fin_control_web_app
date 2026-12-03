import 'package:flutter/material.dart';

import '../../application/finance_store.dart';
import '../../domain/finance_module.dart';
import '../../domain/production_section.dart';
import 'dialogs/finance_entry_dialog.dart' show validateFinanceField;
import 'inline_edit_cell.dart';
import '../theme/app_icons.dart';
import 'category_label.dart';

class InlineRecordCell extends StatelessWidget {
  const InlineRecordCell({
    super.key,
    required this.store,
    required this.table,
    required this.record,
    required this.field,
    required this.child,
    this.categoryPart,
    this.onSave,
    this.onDelete,
  });

  final FinanceStore store;
  final String table;
  final FinanceRecord record;
  final String field;
  final Widget child;
  final String? categoryPart;
  final Future<void> Function(FinanceRecord)? onSave;
  final VoidCallback? onDelete;

  Object _optionIcon(String id) {
    final path = store.categoryPath(id);
    final root = path.firstOrNull?['name'] ?? '';
    if (categoryPart == 'subcategory' || path.length > 1) {
      return subcategoryIcon(
        root,
        path.length > 1 ? path.last['name'] ?? '' : '',
      );
    }
    return categoryIcon(root);
  }

  @override
  Widget build(BuildContext context) {
    final metadata = financeModules
        .singleWhere((module) => module.tableName == table)
        .columns
        .singleWhere((column) => column.key == field);
    if (metadata.managed) return child;
    var value = record[field] ?? '';
    Map<String, String>? options;
    final categoryPath = categoryPart == null
        ? <FinanceRecord>[]
        : store.categoryPath(value);
    final root = categoryPath.isEmpty ? '' : categoryPath.first['id']!;
    if (categoryPart != null) {
      final categories = store
          .rows('categories')
          .where(
            (row) =>
                !{'income', 'expense'}.contains(record['type']) ||
                row['type'] == record['type'],
          );
      if (categoryPart == 'category') {
        value = root;
        options = {
          '': 'Não informado',
          for (final row in categories.where(
            (row) => (row['parent_id'] ?? '').isEmpty,
          ))
            row['id']!: row['name'] ?? '',
        };
      } else {
        options = {
          '': 'Sem subcategoria',
          for (final row in categories.where(
            (row) => row['parent_id'] == root && root.isNotEmpty,
          ))
            row['id']!: row['name'] ?? '',
        };
        value = categoryPath.length > 1 ? categoryPath.last['id']! : '';
      }
    } else if (metadata.references != null) {
      final target = metadata.references!.split('.').first;
      options = {
        if (!metadata.required) '': 'Não informado',
        for (final row in store.rows(target).where((row) {
          if (table == 'transactions' && target == 'accounts') {
            return row['is_archived'] != 'true' || row['id'] == value;
          }
          if (field == 'parent_id') {
            return (row['parent_id'] ?? '').isEmpty &&
                store.canUseCategoryParent(record['id'], row['id']!);
          }
          if (field == 'invoice_id') {
            return row['account_id'] == record['account_id'];
          }
          if (table == 'invoices' && field == 'account_id') {
            return row['type'] == 'credit_card';
          }
          return true;
        }))
          row['id']!: target == 'categories'
              ? store.categoryLabel(row['id'])
              : FinanceStore.recordTitle(row),
      };
    } else if (metadata.type == 'boolean') {
      options = {'true': 'Sim', 'false': 'Não'};
    } else {
      final choices = fieldOptions(table, field);
      if (choices.isNotEmpty) options = {...choices};
    }
    if (field.endsWith('_cents') && value.isNotEmpty) {
      value = ((int.tryParse(value) ?? 0) / 100)
          .toStringAsFixed(2)
          .replaceAll('.', ',');
    }
    if (metadata.type == 'date' && value.length == 10) {
      value = value.split('-').reversed.join('/');
    }
    return InlineEditCell(
      key: ValueKey('${record['id']}-$field-$categoryPart'),
      value: value,
      options: options,
      optionIcons:
          options != null &&
              (categoryPart != null || metadata.references == 'categories.id')
          ? {for (final id in options.keys) id: _optionIcon(id)}
          : null,
      onDelete: onDelete,
      child: categoryPart != null || metadata.references == 'categories.id'
          ? CategoryLabel(
              store: store,
              value: record[field],
              subcategory: categoryPart == 'subcategory',
              fullPath: categoryPart == null,
            )
          : child,
      onCommit: (draft) async {
        var saved = draft;
        if (field.endsWith('_cents') && draft.isNotEmpty) {
          final cents = parseMoney(draft);
          if (cents == null || (field == 'amount_cents' && cents <= 0)) {
            throw const FormatException(
              'Informe um valor válido maior que zero.',
            );
          }
          saved = '$cents';
        }
        if (metadata.type == 'date' && draft.contains('/')) {
          saved = draft.split('/').reversed.join('-');
        }
        if (categoryPart == 'subcategory') saved = draft.isEmpty ? root : draft;
        if (categoryPart == 'category' && draft == root) {
          saved = record[field] ?? '';
        }
        final error = validateFinanceField(metadata, saved);
        if (error != null) throw FormatException(error);
        final patch = <String, String>{field: saved};
        if (field == 'type' && saved != record['type']) {
          if (table == 'categories' &&
              store
                  .rows('categories')
                  .any((row) => row['parent_id'] == record['id'])) {
            throw const FormatException(
              'Atualize as subcategorias antes de mudar o tipo da categoria.',
            );
          }
          for (final key in ['category_id', 'default_category_id']) {
            final category = store
                .rows('categories')
                .where((row) => row['id'] == record[key])
                .firstOrNull;
            if (category != null && category['type'] != saved) patch[key] = '';
          }
        }
        if (field == 'account_id' && record['invoice_id']?.isNotEmpty == true) {
          patch['invoice_id'] = '';
        }
        final merged = {...record, ...patch};
        if (table == 'invoices' &&
            (merged['closing_date'] ?? '').compareTo(merged['due_date'] ?? '') >
                0) {
          throw const FormatException(
            'O vencimento deve ser após o fechamento.',
          );
        }
        if (onSave != null) {
          await onSave!(patch);
        } else {
          if (table == 'transactions' && field == 'counterparty_name') {
            patch['counterparty_id'] = store.upsertCounterparty(saved);
          }
          store.save(table, patch, id: record['id']);
          await store.flush();
        }
      },
    );
  }
}
