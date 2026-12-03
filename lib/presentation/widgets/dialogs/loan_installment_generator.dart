import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/finance_store.dart';
import '../../../application/loan_analysis.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import 'finance_form_dialog.dart';
import '../money_input_formatter.dart';

class LoanInstallmentDraft {
  const LoanInstallmentDraft(
    this.number,
    this.dueDate,
    this.amountCents,
    this.historical,
  );
  final int number;
  final String dueDate;
  final int amountCents;
  final bool historical;
}

class LoanInstallmentGenerator extends StatefulWidget {
  const LoanInstallmentGenerator({
    super.key,
    required this.loan,
    required this.existingNumbers,
  });
  final FinanceRecord loan;
  final Set<int> existingNumbers;

  @override
  State<LoanInstallmentGenerator> createState() =>
      _LoanInstallmentGeneratorState();
}

class _LoanInstallmentGeneratorState extends State<LoanInstallmentGenerator> {
  final _amount = TextEditingController();
  final _nextNumber = TextEditingController(text: '1');
  final _form = GlobalKey<FormState>();
  DateTime? _firstDue;
  String _frequency = 'monthly';
  List<LoanInstallmentDraft>? _preview;

  @override
  void dispose() {
    _amount.dispose();
    _nextNumber.dispose();
    super.dispose();
  }

  DateTime _monthlyDate(DateTime first, int offset) {
    final month = DateTime(first.year, first.month + offset, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, first.day.clamp(1, lastDay));
  }

  DateTime _dueDate(DateTime first, int offset) => switch (_frequency) {
    'weekly' => first.add(Duration(days: 7 * offset)),
    'biweekly' => first.add(Duration(days: 14 * offset)),
    _ => _monthlyDate(first, offset),
  };

  void _makePreview() {
    if (!_form.currentState!.validate()) return;
    if (_firstDue == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o primeiro vencimento.')),
      );
      return;
    }
    final amount = parseMoney(_amount.text)!;
    final next = int.parse(_nextNumber.text);
    final count = loanCents(widget.loan, 'total_installments');
    setState(
      () => _preview = [
        for (var number = 1; number <= count; number++)
          if (!widget.existingNumbers.contains(number))
            LoanInstallmentDraft(
              number,
              _dueDate(
                _firstDue!,
                number - 1,
              ).toIso8601String().substring(0, 10),
              amount,
              number < next,
            ),
      ],
    );
  }

  Future<void> _editPreview(LoanInstallmentDraft item) async {
    final amount = TextEditingController(
      text: MoneyInputFormatter.fromCents('${item.amountCents}'),
    );
    var due = parseTransactionDate(item.dueDate)!;
    var historical = item.historical;
    final updated = await showDialog<LoanInstallmentDraft>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Parcela ${item.number}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                inputFormatters: const [MoneyInputFormatter()],
                decoration: const InputDecoration(
                  labelText: 'Valor',
                  prefixText: 'R\$ ',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: due,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                  );
                  if (selected != null) update(() => due = selected);
                },
                child: Text('Vencimento: ${formatDate(due)}'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pagamento histórico informado'),
                value: historical,
                onChanged: (value) => update(() => historical = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final cents = parseMoney(amount.text);
                if (cents == null || cents <= 0) return;
                Navigator.pop(
                  context,
                  LoanInstallmentDraft(
                    item.number,
                    due.toIso8601String().substring(0, 10),
                    cents,
                    historical,
                  ),
                );
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    if (updated == null || !mounted) return;
    setState(() {
      final index = _preview!.indexWhere(
        (draft) => draft.number == item.number,
      );
      _preview![index] = updated;
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = loanCents(widget.loan, 'total_installments');
    return FinanceFormDialog(
      title: 'Gerar parcelas',
      description:
          'Informe o valor da parcela e revise o cronograma antes de salvar.',
      icon: PhosphorIconsDuotone.calendarBlank,
      maxWidth: 760,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        if (_preview == null)
          FilledButton(onPressed: _makePreview, child: const Text('Ver prévia'))
        else
          FilledButton(
            onPressed: _preview!.isEmpty
                ? null
                : () => Navigator.pop(context, _preview),
            child: const Text('Confirmar parcelas'),
          ),
      ],
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: const [MoneyInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'Valor de cada parcela',
                prefixText: 'R\$ ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() => _preview = null),
              validator: (value) => (parseMoney(value ?? '') ?? 0) <= 0
                  ? 'Informe um valor maior que zero'
                  : null,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate:
                      _firstDue ??
                      parseTransactionDate(widget.loan['start_date']) ??
                      DateTime.now(),
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                );
                if (date != null) {
                  setState(() {
                    _firstDue = date;
                    _preview = null;
                  });
                }
              },
              icon: const PhosphorIcon(PhosphorIconsRegular.calendarBlank),
              label: Text(
                _firstDue == null
                    ? 'Primeiro vencimento (parcela 1)'
                    : 'Primeiro vencimento: ${formatDate(_firstDue!)}',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _frequency,
              decoration: const InputDecoration(
                labelText: 'Frequência',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'monthly', child: Text('Mensal')),
                DropdownMenuItem(
                  value: 'biweekly',
                  child: Text('Quinzenal (14 dias)'),
                ),
                DropdownMenuItem(value: 'weekly', child: Text('Semanal')),
              ],
              onChanged: (value) => setState(() {
                _frequency = value ?? 'monthly';
                _preview = null;
              }),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nextNumber,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Próxima parcela a pagar',
                border: OutlineInputBorder(),
                helperText: 'As anteriores serão marcadas como pagamentos históricos, sem movimentações.',
              ),
              onChanged: (_) => setState(() => _preview = null),
              validator: (value) {
                final number = int.tryParse(value ?? '');
                return number == null || number < 1 || number > count + 1
                    ? 'Informe um número entre 1 e ${count + 1}'
                    : null;
              },
            ),
            if (_preview != null) ...[
              const SizedBox(height: 20),
              Text(
                'Prévia: ${_preview!.length} parcelas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final item in _preview!)
                ListTile(
                  dense: true,
                  title: Text(
                    'Parcela ${item.number} · ${formatMoney('${item.amountCents}')}',
                  ),
                  subtitle: Text(
                    '${item.dueDate} · ${item.historical ? 'Pagamento histórico informado' : 'Pendente'}',
                  ),
                  trailing: const PhosphorIcon(
                    PhosphorIconsRegular.pencilSimple,
                  ),
                  onTap: () => _editPreview(item),
                ),
              if (_preview!.isEmpty)
                const Text('Todas as parcelas já foram cadastradas.'),
            ],
          ],
        ),
      ),
    );
  }
}
