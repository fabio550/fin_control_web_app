import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';

import 'delete_record_button.dart';

import '../../../application/finance_store.dart';
import '../../../domain/finance_module.dart';
import '../../../domain/production_section.dart';
import '../category_fields.dart';
import '../category_label.dart';
import '../banks/bank_logo.dart';
import 'bank_picker_dialog.dart';
import 'finance_form_dialog.dart';
import '../money_input_formatter.dart';

class RecordEditor extends StatefulWidget {
  const RecordEditor({
    super.key,
    required this.section,
    required this.store,
    this.record,
    this.onDelete,
    this.initialValues = const {},
    this.creditCardOnly,
    this.validateRecord,
  });
  final ProductionSection section;
  final FinanceStore store;
  final FinanceRecord? record;
  final FinanceRecord initialValues;
  final bool? creditCardOnly;
  final String? Function(FinanceRecord)? validateRecord;
  final Future<bool> Function()? onDelete;

  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
  bool _deleting = false;
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  final _values = <String, String>{};
  final _dateKeys = <String, GlobalKey<FormFieldState<String>>>{};
  late final FinanceModule _module;

  @override
  void initState() {
    super.initState();
    _module = financeModules.singleWhere(
      (m) => m.tableName == widget.section.table,
    );
    for (final key in widget.section.fields) {
      final field = _module.columns.singleWhere((f) => f.key == key);
      var value =
          widget.record?[key] ??
          widget.initialValues[key] ??
          field.defaultValue ??
          '';
      if (key == 'date' && value.isEmpty && widget.record == null) {
        value = DateTime.now().toIso8601String().substring(0, 10);
      }
      _values[key] = value;
      if (key.endsWith('_cents') && value.isNotEmpty) {
        value = MoneyInputFormatter.fromCents(value);
      }
      _controllers[key] = TextEditingController(text: value);
      if (field.type == 'date') {
        _dateKeys[key] = GlobalKey<FormFieldState<String>>();
      }
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FinanceFormDialog(
    title:
        '${widget.record == null ? 'Adicionar' : 'Editar'} ${widget.section.singular}',
    description:
        widget.section.table == 'loan_contracts' && widget.record == null
        ? ''
        : widget.section.description,
    icon: widget.section.icon,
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
        onPressed: _deleting ? null : _save,
        icon: const PhosphorIcon(PhosphorIconsRegular.floppyDisk, size: 18),
        label: const Text('Salvar'),
      ),
    ],
    child: Form(
      key: _form,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final fields = widget.section.fields;
          final children = <Widget>[];
          for (var i = 0; i < fields.length; i++) {
            Widget buildField(String key) => _field(
              _module.columns.singleWhere((field) => field.key == key),
            );
            final pair =
                i + 1 < fields.length &&
                const {
                  'type,amount_cents',
                  'date,account_id',
                  'closing_date,due_date',
                  'initial_balance_cents,currency',
                  'interest_rate,interest_type',
                  'next_due_date,end_date',
                }.contains('${fields[i]},${fields[i + 1]}');
            final field = buildField(fields[i]);
            children.add(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: pair && constraints.maxWidth >= 500
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: field),
                          const SizedBox(width: 16),
                          Expanded(child: buildField(fields[++i])),
                        ],
                      )
                    : field,
              ),
            );
          }
          return Column(mainAxisSize: MainAxisSize.min, children: children);
        },
      ),
    ),
  );

  Widget _field(FinanceField field) {
    final key = field.key;
    final label =
        widget.section.table == 'loan_contracts' && key == 'total_amount_cents'
        ? 'Valor contratado (principal)'
        : field.label.replaceAll(' (centavos)', '');
    if (key == 'category_id') {
      return CategoryFields(
        store: widget.store,
        value: _values[key] ?? '',
        type: _values['type'],
        required: field.required,
        onChanged: (value) => setState(() => _values[key] = value),
      );
    }
    if (widget.section.table == 'loan_contracts' && key == 'bank_name') {
      return _bankField(field);
    }

    var options = fieldOptions(widget.section.table, key);
    if (widget.section.table == 'accounts' &&
        key == 'type' &&
        widget.creditCardOnly != null) {
      options.removeWhere(
        (type, _) => (type == 'credit_card') != widget.creditCardOnly,
      );
    }
    if (field.references != null) {
      final table = field.references!.split('.').first;
      final records = widget.store.rows(table).where((row) {
        if (widget.section.table == 'invoices' && key == 'account_id') {
          return row['type'] == 'credit_card';
        }
        if (table == 'categories' &&
            (_values['type'] ?? '').isNotEmpty &&
            {'expense', 'income'}.contains(_values['type']) &&
            row['type'] != _values['type']) {
          return false;
        }
        if (key == 'parent_id') {
          return widget.store.canUseCategoryParent(
            widget.record?['id'],
            row['id']!,
          );
        }
        if (key == 'invoice_id') {
          return row['account_id'] == _values['account_id'];
        }
        return true;
      });
      options = {
        for (final row in records)
          row['id']!: table == 'categories'
              ? widget.store.categoryLabel(row['id'])
              : FinanceStore.recordTitle(row),
      };
      if (!options.containsKey(_values[key])) _values[key] = '';
      if (options.isEmpty) {
        return TextFormField(
          key: ValueKey('$key-empty'),
          readOnly: true,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            labelText: label,
            helperText:
                'Cadastre ${table == 'accounts'
                    ? 'uma conta compatível'
                    : table == 'categories'
                    ? 'uma categoria'
                    : 'um registro relacionado'} primeiro.',
            border: const OutlineInputBorder(),
          ),
          validator: (_) => field.required
              ? 'Selecione $label após cadastrar uma opção'
              : null,
        );
      }
    }
    if (options.isNotEmpty || field.references != null) {
      final value = options.containsKey(_values[key]) ? _values[key] : null;
      return DropdownButtonFormField<String>(
        key: ValueKey('$key-${options.keys.join(',')}-${_values[key]}'),
        initialValue: value,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        isExpanded: true,
        icon: const PhosphorIcon(PhosphorIconsRegular.caretDown, size: 18),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          if (!field.required)
            const DropdownMenuItem(value: '', child: Text('Não informado')),
          for (final option in options.entries)
            DropdownMenuItem(
              value: option.key,
              child: field.references == 'categories.id'
                  ? CategoryLabel(
                      store: widget.store,
                      value: option.key,
                      fullPath: true,
                    )
                  : Text(option.value),
            ),
        ],
        onChanged: (value) => setState(() {
          _values[key] = value ?? '';
          if (key == 'type') _values['category_id'] = '';
          if (key == 'account_id') _values['invoice_id'] = '';
        }),
        validator: (value) => field.required && (value == null || value.isEmpty)
            ? 'Selecione $label'
            : null,
      );
    }
    if (field.type == 'boolean') {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: _values[key] == 'true',
        onChanged: (value) => setState(() => _values[key] = '$value'),
      );
    }
    final money = key.endsWith('_cents');
    return TextFormField(
      key: _dateKeys[key] ?? ValueKey(key),
      controller: _controllers[key],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      textInputAction: TextInputAction.next,
      textAlign: money ? TextAlign.right : TextAlign.start,
      inputFormatters: money
          ? [MoneyInputFormatter(allowNegative: key == 'initial_balance_cents')]
          : null,
      readOnly: field.type == 'date',
      keyboardType: money
          ? TextInputType.numberWithOptions(
              signed: key == 'initial_balance_cents',
            )
          : field.type == 'integer' || field.type.startsWith('decimal')
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon:
            widget.section.table == 'accounts' &&
                key == 'name' &&
                ((widget.record?['type'] ?? widget.initialValues['type']) ==
                        'payroll' ||
                    (widget.record?['bank_ispb'] ??
                            widget.initialValues['bank_ispb'] ??
                            '')
                        .isNotEmpty)
            ? Padding(
                padding: const EdgeInsets.all(8),
                child: BankLogo(
                  asset:
                      (widget.record?['type'] ??
                              widget.initialValues['type']) ==
                          'payroll'
                      ? mpspLogoAsset
                      : widget.record?['bank_logo_asset'] ??
                            widget.initialValues['bank_logo_asset'],
                  url:
                      widget.record?['bank_logo_url'] ??
                      widget.initialValues['bank_logo_url'],
                  size: 24,
                ),
              )
            : null,
        prefixText: money ? 'R\$ ' : null,
        hintText: money ? '0,00' : null,
        helperText:
            widget.section.table == 'loan_contracts' &&
                widget.record == null &&
                (money || (!field.required && key != 'reference_month'))
            ? null
            : money
            ? 'Digite os números, incluindo os centavos'
            : key == 'reference_month'
            ? 'Ano e mês, por exemplo: 2026-11'
            : !field.required
            ? 'Opcional'
            : null,
        suffixIcon: field.type == 'date'
            ? const PhosphorIcon(PhosphorIconsRegular.calendarBlank)
            : null,
        border: const OutlineInputBorder(),
      ),
      onTap: field.type != 'date'
          ? null
          : () async {
              final picked = await showDatePicker(
                context: context,
                initialDate:
                    DateTime.tryParse(_controllers[key]!.text) ??
                    DateTime.now(),
                firstDate: DateTime(1900),
                lastDate: DateTime(2200),
                helpText: 'Selecione a data',
                cancelText: 'Cancelar',
                confirmText: 'Confirmar',
                fieldLabelText: 'Data',
                fieldHintText: 'dd/mm/aaaa',
              );
              if (!mounted) return;
              if (picked != null) {
                _controllers[key]!.text = picked.toIso8601String().substring(
                  0,
                  10,
                );
                _dateKeys[key]?.currentState?.validate();
                for (final dependent in ['due_date', 'end_date']) {
                  if ((_controllers[dependent]?.text ?? '').isNotEmpty) {
                    _dateKeys[dependent]?.currentState?.validate();
                  }
                }
              }
            },
      validator: (input) {
        final value = input?.trim() ?? '';
        if (value.isEmpty) return field.required ? 'Preencha $label' : null;
        if (key == 'due_date' &&
            value.compareTo(_controllers['closing_date']?.text ?? '') < 0) {
          return 'O vencimento deve ser igual ou posterior ao fechamento';
        }
        if (widget.section.table == 'recurring_transactions' &&
            key == 'end_date' &&
            _values['is_active'] != 'false' &&
            value.compareTo(_controllers['next_due_date']?.text ?? '') < 0) {
          return 'A data final deve ser igual ou posterior ao próximo vencimento';
        }
        if (money) {
          final cents = parseMoney(value);
          if (cents == null) return 'Informe um valor como 150,00';
          if ({
                'principal_amount_cents',
                'interest_amount_cents',
              }.contains(key) &&
              cents < 0) {
            return 'Informe um valor maior ou igual a zero';
          }
          if (!{
                'initial_balance_cents',
                'principal_amount_cents',
                'interest_amount_cents',
              }.contains(key) &&
              cents <= 0) {
            return 'Informe um valor maior que zero';
          }
        } else if (field.type == 'integer' && int.tryParse(value) == null) {
          return 'Informe um número inteiro';
        } else if (field.type.startsWith('decimal') &&
            num.tryParse(value.replaceAll(',', '.')) == null) {
          return 'Informe um número válido';
        }
        if (key == 'total_installments' && (int.tryParse(value) ?? 0) < 1) {
          return 'Informe ao menos uma parcela';
        }
        if (key == 'alert_threshold_percent' &&
            ((int.tryParse(value) ?? -1) < 0 ||
                (int.tryParse(value) ?? 101) > 100)) {
          return 'Informe um percentual entre 0 e 100';
        }
        if (key == 'reference_month' &&
            !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value)) {
          return 'Use o formato AAAA-MM';
        }
        return null;
      },
    );
  }

  Widget _bankField(FinanceField field) {
    final current = (_values['bank_name'] ?? '').trim();
    Future<void> pick() async {
      final selection = await showDialog<BankSelection>(
        context: context,
        builder: (_) => const BankPickerDialog(showAccountOptions: false),
      );
      if (!mounted || selection == null) return;
      setState(() => _values['bank_name'] = selection.bank?.fullName ?? '');
    }

    return InkWell(
      key: ValueKey('bank_name-$current'),
      onTap: pick,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Banco',
          border: const OutlineInputBorder(),
          suffixIcon: current.isEmpty
              ? const PhosphorIcon(PhosphorIconsRegular.caretDown, size: 18)
              : IconButton(
                  tooltip: 'Remover banco',
                  onPressed: () => setState(() => _values['bank_name'] = ''),
                  icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 18),
                ),
        ),
        child: Text(
          current.isEmpty ? 'Não informado' : current,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: current.isEmpty
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : null,
          ),
        ),
      ),
    );
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final result = <String, String>{...widget.initialValues};
    for (final key in widget.section.fields) {
      final field = _module.columns.singleWhere((f) => f.key == key);
      final selected =
          field.references != null ||
          fieldOptions(widget.section.table, key).isNotEmpty ||
          field.type == 'boolean' ||
          (widget.section.table == 'loan_contracts' && key == 'bank_name');
      var value = selected
          ? (_values[key] ?? '')
          : _controllers[key]!.text.trim();
      if (key.endsWith('_cents') && value.isNotEmpty) {
        value = '${parseMoney(value)!}';
      }
      result[key] = value;
    }
    final recordError = widget.validateRecord?.call(result);
    if (recordError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(recordError)));
      return;
    }
    if (widget.section.table == 'categories' && widget.record != null) {
      final changedType =
          result.containsKey('type') &&
          result['type'] != widget.record!['type'];
      final hasChildren = widget.store
          .rows('categories')
          .any((row) => row['parent_id'] == widget.record!['id']);
      if (changedType && hasChildren) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Atualize ou mova as subcategorias antes de mudar o tipo da categoria principal.',
            ),
          ),
        );
        return;
      }
    }
    Navigator.pop(context, result);
  }
}
