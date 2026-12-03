import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../application/loan_analysis.dart';
import '../../theme/app_icons.dart';
import 'finance_form_dialog.dart';

class LoanPaymentPicker extends StatefulWidget {
  const LoanPaymentPicker({
    super.key,
    required this.store,
    required this.loan,
    required this.installment,
  });
  final FinanceStore store;
  final FinanceRecord loan;
  final FinanceRecord installment;
  @override
  State<LoanPaymentPicker> createState() => _LoanPaymentPickerState();
}

class _LoanPaymentPickerState extends State<LoanPaymentPicker> {
  bool _suggestedOnly = true;
  String _query = '';
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final candidates = LoanAnalysis(widget.store)
        .candidates(
          widget.loan,
          widget.installment,
          suggestedOnly: _suggestedOnly,
        )
        .where(
          (row) =>
              '${row['description']} ${row['counterparty_name']} ${row['date']} ${widget.store.referenceLabel('accounts', row['account_id'])}'
                  .toLowerCase()
                  .contains(_query.toLowerCase()),
        )
        .toList();
    return FinanceFormDialog(
      title:
          'Vincular pagamento da parcela ${widget.installment['installment_number']}',
      description:
          'Selecione uma despesa já realizada de ${formatMoney(widget.installment['total_amount_cents'])}. A confirmação registra o pagamento da parcela.',
      icon: PhosphorIconsDuotone.link,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _selected == null
              ? null
              : () => Navigator.pop(context, _selected),
          child: const Text('Confirmar vínculo'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Mostrar somente sugestões'),
            subtitle: const Text(
              'Mesma conta, mesmo valor e até 7 dias do vencimento. Desative para buscar em outras contas ou datas.',
            ),
            value: _suggestedOnly,
            onChanged: (value) => setState(() {
              _suggestedOnly = value;
              _selected = null;
            }),
          ),
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar movimentação'),
            onChanged: (value) => setState(() {
              _query = value;
              _selected = null;
            }),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 280,
            child: candidates.isEmpty
                ? const Center(
                    child: Text('Nenhuma movimentação compatível encontrada.'),
                  )
                : ListView.builder(
                    itemCount: candidates.length,
                    itemBuilder: (context, index) {
                      final row = candidates[index];
                      return ListTile(
                        selected: _selected == row['id'],
                        leading: Icon(
                          _selected == row['id']
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                        ),
                        title: Text(row['description'] ?? 'Movimentação'),
                        subtitle: Text(
                          '${row['date']} · ${widget.store.referenceLabel('accounts', row['account_id'])} · #${row['id']}',
                        ),
                        trailing: Text(formatMoney(row['amount_cents'])),
                        onTap: () => setState(() => _selected = row['id']),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
