import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/finance_store.dart';
import '../../theme/app_icons.dart';
import 'bank_picker_dialog.dart';
import 'delete_record_button.dart';
import 'finance_form_dialog.dart';
import '../money_input_formatter.dart';

class CreditCardDraft {
  const CreditCardDraft({required this.account, required this.details});
  final FinanceRecord account;
  final FinanceRecord details;
}

class CreditCardEditor extends StatefulWidget {
  const CreditCardEditor({super.key, this.record, this.details, this.onDelete});
  final FinanceRecord? record;
  final FinanceRecord? details;
  final Future<bool> Function()? onDelete;

  @override
  State<CreditCardEditor> createState() => _CreditCardEditorState();
}

class _CreditCardEditorState extends State<CreditCardEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _bank;
  late final TextEditingController _limit;
  late final TextEditingController _closing;
  late final TextEditingController _due;
  late FinanceRecord _bankValues;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.record?['name'] ?? '');
    _bank = TextEditingController(text: widget.record?['bank_name'] ?? '');
    _limit = TextEditingController(
      text: MoneyInputFormatter.fromCents(
        widget.details?['credit_limit_cents'] ?? '',
      ),
    );
    _closing = TextEditingController(
      text: widget.details?['closing_day'] ?? '',
    );
    _due = TextEditingController(text: widget.details?['due_day'] ?? '');
    _bankValues = {
      for (final key in [
        'bank_code',
        'bank_ispb',
        'bank_name',
        'bank_logo_url',
        'bank_logo_asset',
      ])
        key: widget.record?[key] ?? '',
    };
  }

  @override
  void dispose() {
    for (final controller in [_name, _bank, _limit, _closing, _due]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseBank() async {
    final selection = await showDialog<BankSelection>(
      context: context,
      builder: (_) => const BankPickerDialog(),
    );
    if (!mounted || selection == null) return;
    final values = selection.bank?.accountValues ?? <String, String>{};
    setState(() {
      _bankValues = {
        for (final key in _bankValues.keys) key: values[key] ?? '',
      };
      _bank.text = _bankValues['bank_name']!;
      if (_name.text.trim().isEmpty && selection.bank != null) {
        _name.text = selection.bank!.displayName;
      }
    });
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      CreditCardDraft(
        account: {
          ..._bankValues,
          'name': _name.text.trim(),
          'type': 'credit_card',
          'currency': widget.record?['currency'] ?? 'BRL',
        },
        details: {
          'closing_day': '${int.parse(_closing.text)}',
          'due_day': '${int.parse(_due.text)}',
          'credit_limit_cents': _limit.text.isEmpty
              ? ''
              : '${parseMoney(_limit.text)!}',
        },
      ),
    );
  }

  Widget _day(TextEditingController controller, String label, String helper) =>
      TextFormField(
        controller: controller,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        decoration: InputDecoration(
          labelText: label,
          hintText: '1 a 31',
          helperText: helper,
        ),
        validator: (value) {
          if (value == null || value.isEmpty) return 'Preencha $label';
          final day = int.tryParse(value);
          return day == null || day < 1 || day > 31
              ? 'Informe um dia entre 1 e 31'
              : null;
        },
      );

  @override
  Widget build(BuildContext context) => FinanceFormDialog(
    title: widget.record == null ? 'Adicionar cartão' : 'Editar cartão',
    description: 'Informe o limite e os dias do ciclo da fatura.',
    icon: PhosphorIconsDuotone.creditCard,
    actions: [
      if (widget.onDelete != null)
        DeleteRecordButton(
          danger: true,
          onPressed: _deleting
              ? null
              : () async {
                  setState(() => _deleting = true);
                  final deleted = await widget.onDelete!();
                  if (!mounted || !context.mounted) return;
                  if (deleted) {
                    Navigator.pop(context);
                  } else {
                    setState(() => _deleting = false);
                  }
                },
        ),
      TextButton(
        onPressed: _deleting ? null : () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton.icon(
        onPressed: _deleting ? null : _save,
        icon: const PhosphorIcon(PhosphorIconsRegular.floppyDisk, size: 18),
        label: const Text('Salvar'),
      ),
    ],
    child: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _name,
            autofocus: true,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nome do cartão',
              hintText: 'Ex.: Meu cartão principal',
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Informe o nome do cartão'
                : null,
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _bank,
            readOnly: true,
            onTap: _chooseBank,
            decoration: InputDecoration(
              labelText: 'Instituição (opcional)',
              hintText: 'Selecionar banco ou emissor',
              suffixIcon: IconButton(
                onPressed: _chooseBank,
                tooltip: 'Selecionar instituição',
                icon: const PhosphorIcon(PhosphorIconsRegular.bank),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Limite e fatura',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _limit,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            textAlign: TextAlign.right,
            inputFormatters: const [MoneyInputFormatter()],
            decoration: const InputDecoration(
              labelText: 'Limite de crédito (opcional)',
              prefixText: 'R\$ ',
              hintText: '0,00',
              helperText: 'Digite os números, incluindo os centavos',
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return null;
              final cents = parseMoney(value);
              return cents == null || cents < 0
                  ? 'Informe um limite maior ou igual a zero'
                  : null;
            },
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final closing = _day(
                _closing,
                'Dia de fechamento',
                'Dia em que a fatura fecha',
              );
              final due = _day(
                _due,
                'Dia de vencimento',
                'Dia de pagamento da fatura',
              );
              return constraints.maxWidth < 480
                  ? Column(children: [closing, const SizedBox(height: 20), due])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: closing),
                        const SizedBox(width: 16),
                        Expanded(child: due),
                      ],
                    );
            },
          ),
        ],
      ),
    ),
  );
}
