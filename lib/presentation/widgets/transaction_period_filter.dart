import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../../domain/transaction_period.dart';

class TransactionPeriodFilter extends StatelessWidget {
  const TransactionPeriodFilter({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final TransactionPeriodSelection value;
  final ValueChanged<TransactionPeriodSelection> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      IconButton(
        tooltip: 'Período anterior',
        onPressed: value.period == TransactionPeriod.all
            ? null
            : () => onChanged(value.move(-1)),
        icon: const PhosphorIcon(PhosphorIconsRegular.caretLeft),
      ),
      MenuAnchor(
        builder: (_, controller, _) => OutlinedButton.icon(
          onPressed: controller.isOpen
              ? controller.close
              : () => controller.open(),
          icon: const PhosphorIcon(PhosphorIconsRegular.caretDown, size: 16),
          label: Text(value.label),
        ),
        menuChildren: [
          for (final entry in const {
            TransactionPeriod.all: 'Todos',
            TransactionPeriod.month: 'Mês',
            TransactionPeriod.week: 'Semana',
            TransactionPeriod.day: 'Dia',
          }.entries)
            MenuItemButton(
              trailingIcon: value.period == entry.key
                  ? const Icon(Icons.check, size: 16)
                  : null,
              onPressed: () => onChanged(
                TransactionPeriodSelection(entry.key, value.anchor),
              ),
              child: Text(entry.value),
            ),
          if (value.period != TransactionPeriod.all) ...[
            const Divider(height: 1),
            MenuItemButton(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: value.anchor,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200),
                  helpText: 'Escolha uma data do período',
                  cancelText: 'Cancelar',
                  confirmText: 'Confirmar',
                );
                if (date != null) {
                  onChanged(TransactionPeriodSelection(value.period, date));
                }
              },
              child: const Text('Escolher data…'),
            ),
          ],
        ],
      ),
      IconButton(
        tooltip: 'Próximo período',
        onPressed: value.period == TransactionPeriod.all
            ? null
            : () => onChanged(value.move(1)),
        icon: const PhosphorIcon(PhosphorIconsRegular.caretRight),
      ),
    ],
  );
}
