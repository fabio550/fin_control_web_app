import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/finance_store.dart';
import '../../../application/installment_purchases.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import 'finance_form_dialog.dart';
import '../money_input_formatter.dart';

class InstallmentPurchaseEditor extends StatefulWidget {
  const InstallmentPurchaseEditor({
    super.key,
    required this.store,
    this.purchase,
  });
  final FinanceStore store;
  final FinanceRecord? purchase;

  @override
  State<InstallmentPurchaseEditor> createState() =>
      _InstallmentPurchaseEditorState();
}

class _InstallmentPurchaseEditorState extends State<InstallmentPurchaseEditor> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _payer = TextEditingController();
  final _amount = TextEditingController();
  final _count = TextEditingController(text: '12');
  final _next = TextEditingController(text: '1');
  String _category = '';
  DateTime _purchaseDate = DateTime.now();
  DateTime _firstDue = DateTime.now();
  Set<int> _historicalNumbers = {};
  Set<int> _paidNumbers = {};
  bool _saving = false;
  bool _hasPayments = false;

  @override
  void initState() {
    super.initState();
    final purchase = widget.purchase;
    if (purchase == null) return;
    final service = InstallmentPurchases(widget.store);
    final installments = service.installments(purchase['id']!);
    _description.text = purchase['description'] ?? '';
    _payer.text = purchase['payer_name'] ?? '';
    _amount.text = MoneyInputFormatter.fromCents(
      purchase['total_amount_cents'] ?? '0',
    );
    _count.text = purchase['total_installments'] ?? '12';
    _category = purchase['category_id'] ?? '';
    _purchaseDate = DateTime.parse(purchase['purchase_date']!);
    if (installments.isNotEmpty) {
      _firstDue = DateTime.parse(installments.first['due_date']!);
      _next.text =
          '${installments.where((row) => !service.isPaid(row)).firstOrNull?['installment_number'] ?? (installments.length + 1)}';
      _historicalNumbers = {
        for (final row in installments)
          if (row['status'] == 'historical_paid')
            int.parse(row['installment_number']!),
      };
      _paidNumbers = {
        for (final row in installments)
          if ((row['transaction_id'] ?? '').isNotEmpty &&
              widget.store.recordById('transactions', row['transaction_id']) !=
                  null)
            int.parse(row['installment_number']!),
      };
      _hasPayments = installments.any(
        (row) =>
            (row['transaction_id'] ?? '').isNotEmpty &&
            widget.store.recordById('transactions', row['transaction_id']) !=
                null,
      );
    }
  }

  @override
  void dispose() {
    for (final controller in [_description, _payer, _amount, _count, _next]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(bool purchase) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: purchase ? _purchaseDate : _firstDue,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (purchase) {
        _purchaseDate = selected;
        if (_firstDue.isBefore(selected)) _firstDue = selected;
      } else {
        _firstDue = selected;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_category.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecione uma categoria de despesa.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final service = InstallmentPurchases(widget.store);
      final purchase = widget.purchase == null
          ? service.create(
              description: _description.text,
              payerName: _payer.text,
              categoryId: _category,
              purchaseDate: _purchaseDate,
              firstDue: _firstDue,
              totalCents: parseMoney(_amount.text)!,
              count: int.parse(_count.text),
              nextNumber: int.parse(_next.text),
            )
          : service.update(
              widget.purchase!,
              description: _description.text,
              payerName: _payer.text,
              categoryId: _category,
              purchaseDate: _purchaseDate,
              firstDue: _firstDue,
              totalCents: parseMoney(_amount.text)!,
              count: int.parse(_count.text),
              historicalNumbers: _historicalNumbers,
            );
      if (widget.purchase == null) {
        for (final installment in service.installments(purchase['id']!)) {
          final number = int.parse(installment['installment_number']!);
          final historical = _historicalNumbers.contains(number);
          if ((installment['status'] == 'historical_paid') != historical) {
            service.setHistorical(installment, historical);
          }
        }
      }
      final saved = await widget.store.flush();
      if (!mounted) return;
      if (!saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.store.persistenceError ??
                  'A compra aguarda gravação no banco local.',
            ),
          ),
        );
      }
      Navigator.pop(context, purchase);
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = widget.store
        .rows('categories')
        .where((row) => row['type'] == 'expense')
        .toList();
    final count = int.tryParse(_count.text) ?? 0;
    final next = int.tryParse(_next.text) ?? 0;
    final totalCents = parseMoney(_amount.text);
    return FinanceFormDialog(
      title: widget.purchase == null
          ? 'Nova compra parcelada'
          : 'Editar compra parcelada',
      description: widget.purchase == null
          ? 'Cadastre a compra sem adicionar o cartão de outra pessoa.'
          : 'Revise a compra e as parcelas sem alterar os repasses já feitos.',
      icon: PhosphorIconsDuotone.calendarDots,
      maxWidth: 680,
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            widget.purchase == null ? 'Salvar compra' : 'Salvar alterações',
          ),
        ),
      ],
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _description,
              decoration: const InputDecoration(
                labelText: 'O que foi comprado',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Informe a compra' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _payer,
              decoration: const InputDecoration(
                labelText: 'Pessoa a reembolsar',
                hintText: 'Ex.: minha tia',
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Informe a pessoa' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _category.isEmpty ? null : _category,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Categoria da compra',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final row in categories)
                  DropdownMenuItem(
                    value: row['id']!,
                    child: Text(widget.store.categoryLabel(row['id'])),
                  ),
              ],
              onChanged: (value) => setState(() => _category = value ?? ''),
              validator: (value) =>
                  value == null ? 'Selecione uma categoria' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _amount,
              enabled: !_hasPayments,
              keyboardType: TextInputType.number,
              inputFormatters: const [MoneyInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'Valor total da compra',
                prefixText: 'R\$ ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              validator: (value) => (parseMoney(value ?? '') ?? 0) < 1
                  ? 'Informe um valor maior que zero'
                  : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _count,
                    enabled: !_hasPayments,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Total de parcelas',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {
                      _historicalNumbers.removeWhere(
                        (number) => number > (int.tryParse(_count.text) ?? 0),
                      );
                    }),
                    validator: (value) {
                      final n = int.tryParse(value ?? '');
                      return n == null || n < 2 || n > 120
                          ? 'Use de 2 a 120'
                          : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _next,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Próxima a pagar',
                      hintText: 'Ex.: 5',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {
                      final nextNumber = int.tryParse(_next.text) ?? 1;
                      _historicalNumbers = {
                        for (var n = 1; n < nextNumber; n++) n,
                      };
                    }),
                    validator: (value) {
                      final n = int.tryParse(value ?? '');
                      final total = int.tryParse(_count.text) ?? 0;
                      return n == null || n < 1 || n > total + 1
                          ? 'Use de 1 a ${total + 1}'
                          : null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => _pickDate(true),
              child: Text('Data da compra: ${formatDate(_purchaseDate)}'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _pickDate(false),
              child: Text('Vencimento da 1ª parcela: ${formatDate(_firstDue)}'),
            ),
            if (count >= 2 &&
                count <= 120 &&
                next >= 1 &&
                next <= count + 1 &&
                totalCents != null &&
                totalCents >= count) ...[
              const SizedBox(height: 12),
              Text(
                'Prévia das $count parcelas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              for (var number = 1; number <= count; number++)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '$number/$count · ${formatMoney('${totalCents ~/ count + (number <= totalCents % count ? 1 : 0)}')}',
                  ),
                  subtitle: Text(
                    'Vence em ${formatDate(InstallmentPurchases.monthlyDue(_firstDue, number - 1))} · '
                    '${_paidNumbers.contains(number)
                        ? 'Pagamento registrado'
                        : _historicalNumbers.contains(number)
                        ? 'Já reembolsada'
                        : 'Pendente'}',
                  ),
                  value:
                      _paidNumbers.contains(number) ||
                      _historicalNumbers.contains(number),
                  onChanged: _paidNumbers.contains(number)
                      ? null
                      : (value) => setState(() {
                          if (value == true) {
                            _historicalNumbers.add(number);
                          } else {
                            _historicalNumbers.remove(number);
                          }
                        }),
                ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Marque como histórico apenas o que já foi repassado. Nenhuma movimentação será criada agora.',
            ),
          ],
        ),
      ),
    );
  }
}

class InstallmentPurchaseDetails extends StatefulWidget {
  const InstallmentPurchaseDetails({
    super.key,
    required this.store,
    required this.purchase,
  });
  final FinanceStore store;
  final FinanceRecord purchase;

  @override
  State<InstallmentPurchaseDetails> createState() =>
      _InstallmentPurchaseDetailsState();
}

class _InstallmentPurchaseDetailsState
    extends State<InstallmentPurchaseDetails> {
  Future<void> _setHistorical(FinanceRecord installment, bool value) async {
    InstallmentPurchases(widget.store).setHistorical(installment, value);
    await widget.store.flush();
    if (mounted) setState(() {});
  }

  Future<void> _pay(FinanceRecord installment) async {
    final accounts = widget.store
        .rows('accounts')
        .where(
          (row) => row['type'] != 'credit_card' && row['is_archived'] != 'true',
        )
        .toList();
    String? accountId;
    var date = DateTime.now();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            'Pagar parcela ${installment['installment_number']}/${widget.purchase['total_installments']}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Repasse de ${formatMoney(installment['amount_cents'])} para ${widget.purchase['payer_name']}.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: accountId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Conta de saída',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final account in accounts)
                    DropdownMenuItem(
                      value: account['id']!,
                      child: Text(FinanceStore.recordTitle(account)),
                    ),
                ],
                onChanged: (value) => update(() => accountId = value),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: date,
                    firstDate: DateTime(1900),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) update(() => date = picked);
                },
                child: Text('Data do repasse: ${formatDate(date)}'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: accountId == null
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Registrar pagamento'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      InstallmentPurchases(widget.store)
          .pay(widget.purchase, installment, accountId: accountId!, date: date);
      await widget.store.flush();
      if (mounted) setState(() {});
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir compra parcelada?'),
        content: const Text(
          'O cronograma será removido. As movimentações de repasses já feitos serão mantidas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    InstallmentPurchases(widget.store).delete(widget.purchase);
    await widget.store.flush();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final service = InstallmentPurchases(widget.store);
    final installments = service.installments(widget.purchase['id']!);
    final paid = installments.where(service.isPaid).length;
    return FinanceFormDialog(
      title: widget.purchase['description'] ?? 'Compra parcelada',
      description:
          '${widget.purchase['payer_name']} · $paid de ${installments.length} parcelas quitadas',
      icon: PhosphorIconsDuotone.calendarDots,
      maxWidth: 720,
      actions: [
        TextButton(onPressed: _delete, child: const Text('Excluir compra')),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final installment in installments)
            Card(
              child: ListTile(
                title: Text(
                  'Parcela ${installment['installment_number']}/${widget.purchase['total_installments']} · ${formatMoney(installment['amount_cents'])}',
                ),
                subtitle: Text(
                  '${formatDate(DateTime.parse(installment['due_date']!))} · '
                  '${installment['status'] == 'historical_paid'
                      ? 'Pagamento histórico'
                      : service.isPaid(installment)
                      ? 'Paga'
                      : 'Pendente'}',
                ),
                trailing: installment['status'] == 'historical_paid'
                    ? TextButton(
                        onPressed: () => _setHistorical(installment, false),
                        child: const Text('Desfazer histórico'),
                      )
                    : service.isPaid(installment)
                    ? null
                    : Wrap(
                        spacing: 4,
                        children: [
                          TextButton(
                            onPressed: () => _setHistorical(installment, true),
                            child: const Text('Histórico'),
                          ),
                          FilledButton.tonal(
                            onPressed: () => _pay(installment),
                            child: const Text('Pagar'),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
