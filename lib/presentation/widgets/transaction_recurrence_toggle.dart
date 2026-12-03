import 'package:flutter/material.dart';

import '../../application/finance_store.dart';
import '../../domain/production_section.dart';
import '../../domain/recurrence.dart';
import 'dialogs/record_editor.dart';

class TransactionRecurrenceToggle extends StatefulWidget {
  const TransactionRecurrenceToggle({
    super.key,
    required this.store,
    required this.transactionId,
  });
  final FinanceStore store;
  final String transactionId;
  @override
  State<TransactionRecurrenceToggle> createState() =>
      _TransactionRecurrenceToggleState();
}

class _TransactionRecurrenceToggleState
    extends State<TransactionRecurrenceToggle> {
  bool _busy = false;

  Future<void> _change(bool enabled) async {
    if (_busy) return;
    final transaction = widget.store.recordById(
      'transactions',
      widget.transactionId,
    );
    if (transaction == null) return;
    setState(() => _busy = true);
    try {
      if (enabled) {
        final values = await showDialog<FinanceRecord>(
          context: context,
          builder: (_) => RecordEditor(
            section: productionSections.singleWhere(
              (section) => section.table == 'recurring_transactions',
            ),
            store: widget.store,
            initialValues: recurrenceFromTransaction(transaction),
            validateRecord: validateRecurrenceValues,
          ),
        );
        if (!mounted || values == null) return;
        widget.store.saveRecurrenceForTransaction(widget.transactionId, values);
      } else {
        widget.store.save('transactions', {
          'recurring_id': '',
        }, id: widget.transactionId);
      }
      final saved = await widget.store.flush();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !saved
                ? 'Alterações aguardando gravação no banco local.'
                : enabled
                ? 'Recorrência adicionada e vinculada à movimentação.'
                : 'Movimentação desvinculada. O cadastro permanece em Recorrentes e parceladas.',
          ),
        ),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final transaction = widget.store.recordById(
        'transactions',
        widget.transactionId,
      );
      final enabled = (transaction?['recurring_id'] ?? '').isNotEmpty;
      final supported = {'income', 'expense'}.contains(transaction?['type']);
      return Tooltip(
        message: supported
            ? 'Vínculo desta movimentação com uma recorrência'
            : 'Recorrência disponível para receitas e despesas',
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 30),
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          segments: const [
            ButtonSegment(value: false, label: Text('Não')),
            ButtonSegment(value: true, label: Text('Sim')),
          ],
          selected: {enabled},
          onSelectionChanged: _busy || !supported
              ? null
              : (selection) => _change(selection.single),
        ),
      );
    },
  );
}
