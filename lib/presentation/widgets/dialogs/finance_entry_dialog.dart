import 'package:fin_control_web_app/domain/finance_module.dart';
import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import 'delete_record_button.dart';
import 'finance_form_dialog.dart';
import '../money_input_formatter.dart';
import '../../../application/finance_store.dart';

class FinanceEntryDialog extends StatefulWidget {
  const FinanceEntryDialog({
    super.key,
    required this.module,
    this.record,
    this.onDelete,
  });
  final FinanceModule module;
  final Map<String, String>? record;
  final Future<bool> Function()? onDelete;
  @override
  State<FinanceEntryDialog> createState() => _FinanceEntryDialogState();
}

class _FinanceEntryDialogState extends State<FinanceEntryDialog> {
  bool _deleting = false;
  final _formKey = GlobalKey<FormState>();
  late final List<TextEditingController> _controllers;
  final Map<String, bool> _boolValues = {};

  @override
  void initState() {
    super.initState();
    _controllers = [
      for (final field in widget.module.editableFields)
        TextEditingController(
          text: field.key.endsWith('_cents')
              ? MoneyInputFormatter.fromCents(
                  widget.record?[field.key] ?? field.defaultValue ?? '',
                )
              : widget.record?[field.key] ?? field.defaultValue ?? '',
        ),
    ];
    for (final field in widget.module.editableFields) {
      if (field.type == 'boolean') {
        _boolValues[field.key] = widget.record?[field.key] == 'true';
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FinanceFormDialog(
    title:
        '${widget.record == null ? 'Adicionar' : 'Editar'} — ${widget.module.name}',
    description: widget.module.description,
    icon: widget.module.icon,
    actions: [
      if (widget.onDelete != null)
        DeleteRecordButton(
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
          danger: true,
        ),
      TextButton.icon(
        onPressed: _deleting ? null : () => Navigator.pop(context),
        icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 18),
        label: const Text('Cancelar'),
      ),
      FilledButton.icon(
        onPressed: _deleting
            ? null
            : () {
                if (_formKey.currentState!.validate()) {
                  Navigator.pop(context, [
                    for (var i = 0; i < _controllers.length; i++)
                      _storedValue(
                        widget.module.editableFields[i],
                        _controllers[i].text,
                        _boolValues[widget.module.editableFields[i].key],
                      ),
                  ]);
                }
              },
        icon: const PhosphorIcon(PhosphorIconsRegular.floppyDisk, size: 18),
        label: const Text('Salvar'),
      ),
    ],
    child: Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < widget.module.editableFields.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: _field(
                widget.module.editableFields[i],
                _controllers[i],
                i == 0,
              ),
            ),
        ],
      ),
    ),
  );

  String _storedValue(FinanceField field, String input, [bool? boolValue]) {
    if (field.type == 'boolean') return boolValue == true ? 'true' : 'false';
    if (!field.key.endsWith('_cents') || input.trim().isEmpty) {
      return input.trim();
    }
    return '${parseMoney(input)}';
  }

  Widget _field(
    FinanceField field,
    TextEditingController controller,
    bool autofocus,
  ) {
    if (field.type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(field.displayLabel.replaceAll(' (centavos)', '')),
        value: _boolValues[field.key] ?? false,
        onChanged: (value) => setState(() => _boolValues[field.key] = value),
      );
    }
    final money = field.key.endsWith('_cents');
    return TextFormField(
      controller: controller,
      autofocus: autofocus,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      textInputAction: TextInputAction.next,
      textAlign: money ? TextAlign.right : TextAlign.start,
      keyboardType: money
          ? TextInputType.numberWithOptions(
              signed: field.key == 'initial_balance_cents',
            )
          : null,
      inputFormatters: money
          ? [
              MoneyInputFormatter(
                allowNegative: field.key == 'initial_balance_cents',
              ),
            ]
          : null,
      decoration: InputDecoration(
        labelText: field.displayLabel.replaceAll(' (centavos)', ''),
        prefixText: money ? 'R\$ ' : null,
        hintText: money ? '0,00' : null,
        helperText: _hint(field),
        border: const OutlineInputBorder(),
      ),
      validator: (value) =>
          validateFinanceField(field, _storedValue(field, value ?? '')),
    );
  }

  String? _hint(FinanceField field) {
    if (field.references != null) {
      return 'Identificador do registro relacionado';
    }
    if (field.type == 'date') return 'AAAA-MM-DD';
    if (field.type == 'timestamp') return 'AAAA-MM-DDTHH:MM:SSZ (UTC)';
    if (field.type == 'boolean') return 'true ou false';
    if (field.key.endsWith('_cents')) {
      return 'Digite os números, incluindo os centavos';
    }
    return null;
  }
}

String? validateFinanceField(FinanceField field, String input) {
  final value = input.trim();
  if (value.isEmpty) return field.required ? 'Preencha este campo' : null;
  if (field.type == 'integer' || field.type == 'bigint') {
    final number = int.tryParse(value);
    if (number == null) return 'Informe um número inteiro';
    if (field.key == 'amount_cents' && number <= 0) {
      return 'Informe um valor maior que zero';
    }
  }
  if (field.type.startsWith('decimal') &&
      num.tryParse(value.replaceAll(',', '.')) == null) {
    return 'Informe um número válido';
  }
  if (field.type == 'boolean' && value != 'true' && value != 'false') {
    return 'Informe true ou false';
  }
  if (field.type == 'date') {
    final parsed = DateTime.tryParse(value);
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
        parsed == null ||
        parsed.toIso8601String().substring(0, 10) != value) {
      return 'Informe uma data válida (AAAA-MM-DD)';
    }
  }
  if (field.type == 'timestamp') {
    final parsed = DateTime.tryParse(value);
    if (parsed == null || !parsed.isUtc) return 'Informe data e hora em UTC';
  }
  if (field.type == 'varchar(3)' && value.length != 3) {
    return 'Informe um código de moeda com 3 letras';
  }
  return null;
}
