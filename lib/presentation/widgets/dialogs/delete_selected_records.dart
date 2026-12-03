import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import 'delete_record_button.dart';

import '../../../application/finance_store.dart';

Future<Set<String>> deleteSelectedRecords({
  required BuildContext context,
  required FinanceStore store,
  required String table,
  required List<FinanceRecord> records,
}) async {
  if (records.isEmpty) return {};
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Excluir registros selecionados?'),
      content: Text(
        '${records.length} registro(s) serão removidos. Esta ação não pode ser desfeita.',
      ),
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context, false),
          icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 18),
          label: const Text('Cancelar'),
        ),
        DeleteRecordButton(onPressed: () => Navigator.pop(context, true)),
      ],
    ),
  );
  if (!context.mounted || confirmed != true) return {};
  final deleted = <String>{};
  final errors = <String>{};
  final remaining = [...records];
  var progress = true;
  while (remaining.isNotEmpty && progress) {
    progress = false;
    errors.clear();
    for (final record in [...remaining]) {
      final error = store.delete(table, record['id']!);
      if (error == null) {
        deleted.add(record['id']!);
        remaining.remove(record);
        progress = true;
      } else {
        errors.add(error);
      }
    }
  }
  final saved = await store.flush();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          [
            '${deleted.length} registro(s) excluído(s).',
            if (!saved) 'Exclusão aguardando gravação no banco local.',
            ...errors,
          ].join(' '),
        ),
      ),
    );
  }
  return deleted;
}
