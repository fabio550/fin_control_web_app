import 'package:flutter/material.dart';

import '../../application/finance_store.dart';
import '../../domain/production_section.dart';
import '../theme/app_icons.dart';

class TrashPage extends StatelessWidget {
  const TrashPage({super.key, required this.store});
  final FinanceStore store;

  String _title(String table, FinanceRecord record) {
    if (table == 'budgets') {
      return store.referenceLabel('categories', record['category_id']);
    }
    if (table == 'invoices') {
      return '${store.referenceLabel('accounts', record['account_id'])} · ${record['reference_month']}';
    }
    return FinanceStore.recordTitle(record);
  }

  String _deletedAt(FinanceRecord record) {
    final date = DateTime.tryParse(record['deleted_at'] ?? '')?.toLocal();
    if (date == null) return 'Excluído recentemente';
    String two(int value) => value.toString().padLeft(2, '0');
    return 'Excluído em ${two(date.day)}/${two(date.month)}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final sections = [
      for (final section in productionSections)
        if (store.deletedRows(section.table).isNotEmpty)
          (section: section, rows: store.deletedRows(section.table)),
    ];
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Lixeira',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Registros excluídos aparecem aqui e podem ser restaurados.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 24),
        if (sections.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  const PhosphorIcon(
                    PhosphorIconsDuotone.trash,
                    size: 40,
                    color: Colors.grey,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'A lixeira está vazia',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text('Registros excluídos serão listados aqui.'),
                ],
              ),
            ),
          )
        else
          for (final entry in sections) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: Text(
                entry.section.title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            for (final row in entry.rows) _trashCard(context, entry.section, row),
            const SizedBox(height: 20),
          ],
      ],
    );
  }

  Widget _trashCard(
    BuildContext context,
    ProductionSection section,
    FinanceRecord row,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            PhosphorIcon(
              section.icon,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title(section.table, row),
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _deletedAt(row),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: () async {
                store.restore(section.table, row['id']!);
                final saved = await store.flush();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      saved
                          ? 'Registro restaurado.'
                          : 'Restauração aguardando gravação no banco local.',
                    ),
                  ),
                );
              },
              icon: const PhosphorIcon(
                PhosphorIconsRegular.arrowCounterClockwise,
                size: 18,
              ),
              label: const Text('Restaurar'),
            ),
          ],
        ),
      ),
    );
  }
}
