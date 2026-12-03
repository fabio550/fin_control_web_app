import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../application/loan_analysis.dart';
import '../../../domain/production_section.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import 'finance_form_dialog.dart';
import 'loan_installment_generator.dart';
import 'loan_payment_picker.dart';
import 'record_editor.dart';

class LoanDetailsDialog extends StatefulWidget {
  const LoanDetailsDialog({
    super.key,
    required this.store,
    required this.loanId,
    this.onEdit,
  });
  final FinanceStore store;
  final String loanId;
  final Future<void> Function(FinanceRecord)? onEdit;
  @override
  State<LoanDetailsDialog> createState() => _LoanDetailsDialogState();
}

class _LoanDetailsDialogState extends State<LoanDetailsDialog> {
  String _installmentFilter = 'Todas';
  int _installmentPage = 0;
  Future<void> _generate(FinanceRecord loan) async {
    final existing = widget.store
        .rows('loan_installments')
        .where((row) => row['loan_id'] == loan['id'])
        .map((row) => loanCents(row, 'installment_number'))
        .toSet();
    final drafts = await showDialog<List<LoanInstallmentDraft>>(
      context: context,
      builder: (_) =>
          LoanInstallmentGenerator(loan: loan, existingNumbers: existing),
    );
    if (!mounted || drafts == null) return;
    try {
      final service = LoanService(widget.store);
      for (final draft in drafts) {
        service.saveInstallment(loan, {
          'installment_number': '${draft.number}',
          'due_date': draft.dueDate,
          'total_amount_cents': '${draft.amountCents}',
          'principal_amount_cents': '0',
          'interest_amount_cents': '0',
          'status': draft.historical ? 'historical_paid' : 'pending',
        });
      }
      await _persist();
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<void> _persist() async {
    final saved = await widget.store.flush();
    if (!mounted || saved) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Alterações aguardando gravação no banco local.'),
      ),
    );
  }

  Future<void> _edit(FinanceRecord loan, [FinanceRecord? installment]) async {
    final existingNumbers = widget.store
        .rows('loan_installments')
        .where((row) => row['loan_id'] == loan['id'])
        .map((row) => loanCents(row, 'installment_number'))
        .toSet();
    var number = 1;
    while (existingNumbers.contains(number)) {
      number++;
    }
    final values = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) => RecordEditor(
        section: const ProductionSection(
          'loan_installments',
          'Parcelas',
          'parcela',
          'Use os valores e vencimentos informados no contrato.',
          PhosphorIconsDuotone.calendarBlank,
          [
            'installment_number',
            'due_date',
            'total_amount_cents',
            'principal_amount_cents',
            'interest_amount_cents',
          ],
        ),
        store: widget.store,
        record: installment,
        onDelete: installment == null ? null : () => _delete(installment),
        initialValues: {
          'loan_id': loan['id']!,
          'installment_number': '$number',
          'interest_amount_cents': '0',
        },
        validateRecord: (values) => LoanAnalysis(widget.store).installmentError(
          widget.store.recordById('loan_contracts', loan['id']) ?? loan,
          values,
          id: installment?['id'],
        ),
      ),
    );
    if (!mounted || values == null) return;
    try {
      LoanService(widget.store)
          .saveInstallment(loan, values, id: installment?['id']);
      await _persist();
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Future<bool> _delete(FinanceRecord installment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir parcela?'),
        content: const Text(
          'A parcela será removida do acompanhamento. A movimentação de pagamento será mantida.',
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
    if (!mounted || confirmed != true) return false;
    final error = widget.store.delete('loan_installments', installment['id']!);
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return false;
    }
    await _persist();
    return true;
  }

  Future<void> _link(FinanceRecord loan, FinanceRecord installment) async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => LoanPaymentPicker(
        store: widget.store,
        loan: loan,
        installment: installment,
      ),
    );
    if (!mounted || id == null) return;
    try {
      LoanService(widget.store).linkPayment(installment['id']!, id);
      await _persist();
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }

  Widget _metricCards(
    BuildContext context,
    FinanceRecord loan,
    LoanSummary summary,
  ) {
    final values = [
      ('Principal contratado', formatMoney(loan['total_amount_cents'])),
      (
        'Saldo estimado',
        summary.principalRemaining == null
            ? '—'
            : formatMoney('${summary.principalRemaining}'),
      ),
      ('Total pago', formatMoney('${summary.paidCents}')),
      (
        'Restante nominal',
        summary.scheduledRemaining == null
            ? '—'
            : formatMoney('${summary.scheduledRemaining}'),
      ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 800
            ? 4
            : box.maxWidth >= 360
            ? 2
            : 1;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in values)
              SizedBox(
                width: (box.maxWidth - 12 * (columns - 1)) / columns,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.$1,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          item.$2,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  List<int> _balancePoints(LoanSummary summary) {
    var balance = loanCents(summary.contract, 'total_amount_cents');
    final points = [balance];
    for (final item in summary.installments) {
      balance = (balance - loanCents(item.record, 'principal_amount_cents'))
          .clamp(0, 9007199254740991);
      points.add(balance);
    }
    return points;
  }

  Widget _scheduleChart(
    BuildContext context,
    LoanSummary summary,
    List<int> balances, {
    required bool composition,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = summary.installments;
    final values = composition
        ? [for (final item in items) item.amount]
        : balances;
    final maximum = values.fold<int>(0, (a, b) => a > b ? a : b);
    final available =
        maximum > 0 &&
        (composition ? summary.hasBreakdown : balances.length > 1);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              composition
                  ? 'Composição das prestações'
                  : 'Evolução do saldo devedor',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (!available)
              const SizedBox(
                height: 170,
                child: Center(
                  child: Text(
                    'Cronograma insuficiente para detalhar os valores.',
                  ),
                ),
              )
            else ...[
              Text(formatMoney('$maximum'), style: theme.textTheme.labelSmall),
              SizedBox(
                height: 112,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Divider(height: 1, color: colors.outlineVariant),
                      ],
                    ),
                    if (!composition)
                      CustomPaint(
                        painter: _LoanLinePainter(values, colors.primary),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < values.length; i++)
                          Expanded(
                            child: Builder(
                              builder: (context) {
                                final item = composition
                                    ? items[i]
                                    : i == 0
                                    ? null
                                    : items[i - 1];
                                final label = item == null
                                    ? 'Início'
                                    : 'Parcela ${item.number} · ${item.due == null ? '—' : formatDate(item.due!)}';
                                return Tooltip(
                                  message: composition
                                      ? '$label\nJuros ${formatMoney(item!.record['interest_amount_cents'])} · Amortização ${formatMoney(item.record['principal_amount_cents'])}\nPrestação ${formatMoney("${item.amount}")}'
                                      : '$label\nSaldo ${formatMoney("${values[i]}")}',
                                  child: composition
                                      ? FractionallySizedBox(
                                          widthFactor: .78,
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.end,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Container(
                                                height:
                                                    112 *
                                                    loanCents(
                                                      item!.record,
                                                      'interest_amount_cents',
                                                    ) /
                                                    maximum,
                                                color: colors.tertiary,
                                              ),
                                              Container(
                                                height:
                                                    112 *
                                                    loanCents(
                                                      item.record,
                                                      'principal_amount_cents',
                                                    ) /
                                                    maximum,
                                                color: colors.primary,
                                              ),
                                            ],
                                          ),
                                        )
                                      : const ColoredBox(
                                          color: Colors.transparent,
                                        ),
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    composition ? 'Parcela ${items.first.number}' : 'Início',
                    style: theme.textTheme.labelSmall,
                  ),
                  Text(
                    'Parcela ${items.last.number}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                children: [
                  if (composition) _legend(context, colors.tertiary, 'Juros'),
                  _legend(
                    context,
                    colors.primary,
                    composition ? 'Amortização' : 'Saldo previsto',
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _legend(BuildContext context, Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 10, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(label, style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
  );

  Widget _paymentsCard(BuildContext context, LoanSummary summary) {
    final confirmed = summary.installments.where(
      (item) => item.paid && item.payment != null,
    );
    final principal = confirmed.fold<int>(
      0,
      (sum, item) => sum + loanCents(item.record, "principal_amount_cents"),
    );
    final interest = confirmed.fold<int>(
      0,
      (sum, item) => sum + loanCents(item.record, "interest_amount_cents"),
    );
    final total = principal + interest;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Composição dos pagamentos',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            if (total == 0)
              const Text('Nenhum pagamento confirmado para compor.'),
            if (total > 0)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 24,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 100,
                    height: 100,
                    child: CircularProgressIndicator(
                      value: principal / total,
                      strokeWidth: 14,
                      backgroundColor: Theme.of(context).colorScheme.tertiary,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _legend(
                        context,
                        Theme.of(context).colorScheme.primary,
                        'Principal amortizado · ${formatMoney('$principal')}',
                      ),
                      const SizedBox(height: 8),
                      _legend(
                        context,
                        Theme.of(context).colorScheme.tertiary,
                        'Juros pagos · ${formatMoney('$interest')}',
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _installmentsTable(
    BuildContext context,
    FinanceRecord loan,
    LoanSummary summary,
    LoanAnalysis analysis,
    List<int> balances,
  ) {
    final filtered = summary.installments
        .where(
          (item) => switch (_installmentFilter) {
            'Pagas' => item.paid,
            'Pendentes' => item.status == 'Pendente',
            'Vencidas' => item.overdue,
            'Conferir' => item.issue != null,
            _ => true,
          },
        )
        .toList();
    final pages = (filtered.length / 8).ceil().clamp(1, 999999);
    _installmentPage = _installmentPage.clamp(0, pages - 1);
    final start = _installmentPage * 8;
    final visible = filtered.skip(start).take(8).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Parcelas do contrato',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text('${summary.paidCount} de ${summary.count} parcelas pagas'),
              ],
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: DropdownButton<String>(
                value: _installmentFilter,
                items: const [
                  DropdownMenuItem(value: 'Todas', child: Text('Todas')),
                  DropdownMenuItem(value: 'Pagas', child: Text('Pagas')),
                  DropdownMenuItem(
                    value: 'Pendentes',
                    child: Text('Pendentes'),
                  ),
                  DropdownMenuItem(value: 'Vencidas', child: Text('Vencidas')),
                  DropdownMenuItem(value: 'Conferir', child: Text('Conferir')),
                ],
                onChanged: (value) => setState(() {
                  _installmentFilter = value ?? 'Todas';
                  _installmentPage = 0;
                }),
              ),
            ),
            LayoutBuilder(
              builder: (context, bounds) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: bounds.maxWidth),
                  child: DataTable(
                    columnSpacing: 24,
                    headingRowColor: WidgetStatePropertyAll(
                      Theme.of(context).colorScheme.secondaryContainer,
                    ),
                    columns: const [
                      DataColumn(label: Text('Parcela')),
                      DataColumn(label: Text('Vencimento')),
                      DataColumn(label: Text('Prestação'), numeric: true),
                      DataColumn(label: Text('Juros'), numeric: true),
                      DataColumn(label: Text('Amortização'), numeric: true),
                      DataColumn(label: Text('Saldo devedor'), numeric: true),
                      DataColumn(label: Text('Valor pago'), numeric: true),
                      DataColumn(label: Text('Situação')),
                    ],
                    rows: [
                      for (final item in visible)
                        DataRow(
                          cells: [
                            DataCell(
                              TextButton(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (detailContext) => AlertDialog(
                                    title: Text(
                                      'Parcela ${item.number} de ${summary.count}',
                                    ),
                                    content: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Vencimento: ${item.due == null ? '—' : formatDate(item.due!)}',
                                        ),
                                        Text(
                                          'Prestação: ${formatMoney('${item.amount}')}',
                                        ),
                                        if (item.payment != null)
                                          Text(
                                            'Pagamento: ${item.payment!['date']} · ${formatMoney(item.payment!['amount_cents'])} · ${widget.store.referenceLabel('accounts', item.payment!['account_id'])}',
                                          ),
                                        if (item.payment == null)
                                          Text(
                                            '${analysis.candidates(loan, item.record).length} possível(is) pagamento(s) encontrado(s)',
                                          ),
                                      ],
                                    ),
                                    actions: [
                                      if (item.payment == null &&
                                          !item.historical)
                                        TextButton(
                                          onPressed: () {
                                            Navigator.pop(detailContext);
                                            _link(loan, item.record);
                                          },
                                          child: const Text(
                                            'Vincular pagamento',
                                          ),
                                        ),
                                      if (item.payment != null)
                                        TextButton(
                                          onPressed: () async {
                                            Navigator.pop(detailContext);
                                            LoanService(
                                              widget.store,
                                            ).unlinkPayment(item.record['id']!);
                                            await _persist();
                                          },
                                          child: const Text(
                                            'Desvincular pagamento',
                                          ),
                                        ),
                                      TextButton(
                                        onPressed: () {
                                          Navigator.pop(detailContext);
                                          _edit(loan, item.record);
                                        },
                                        child: const Text('Editar parcela'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(detailContext),
                                        child: const Text('Fechar'),
                                      ),
                                    ],
                                  ),
                                ),
                                child: Text('${item.number}'),
                              ),
                            ),
                            DataCell(
                              Text(
                                item.due == null ? '—' : formatDate(item.due!),
                              ),
                            ),
                            DataCell(Text(formatMoney('${item.amount}'))),
                            DataCell(
                              Text(
                                formatMoney(
                                  item.record['interest_amount_cents'],
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                formatMoney(
                                  item.record['principal_amount_cents'],
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                balances.isEmpty
                                    ? '—'
                                    : formatMoney('${balances[item.number]}'),
                              ),
                            ),
                            DataCell(
                              Text(
                                item.payment == null
                                    ? '—'
                                    : formatMoney(
                                        item.payment!['amount_cents'],
                                      ),
                              ),
                            ),
                            DataCell(
                              Chip(
                                label: Text(item.status),
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              color: Theme.of(context).colorScheme.secondaryContainer,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Exibindo ${visible.length} de ${filtered.length} parcelas',
                    ),
                  ),
                  IconButton(
                    onPressed: _installmentPage == 0
                        ? null
                        : () => setState(() => _installmentPage--),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${_installmentPage + 1} / $pages'),
                  IconButton(
                    onPressed: _installmentPage + 1 >= pages
                        ? null
                        : () => setState(() => _installmentPage++),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final loan = widget.store.recordById('loan_contracts', widget.loanId);
      if (loan == null) {
        return const AlertDialog(content: Text('Empréstimo não encontrado.'));
      }
      final analysis = LoanAnalysis(widget.store);
      final summary = analysis.summarize(loan);
      final balances = summary.completeSchedule
          ? _balancePoints(summary)
          : <int>[];
      return FinanceFormDialog(
        maxWidth: 1240,
        page: true,
        title: loan['name'] ?? 'Empréstimo',
        description:
            '${fieldOptions('loan_contracts', 'type')[loan['type']] ?? 'Empréstimo'} · ${summary.status} · Conta: ${widget.store.referenceLabel('accounts', loan['account_id'])}',
        icon: PhosphorIconsDuotone.handshake,
        actions: [
          if (widget.onEdit != null)
            OutlinedButton.icon(
              onPressed: () => widget.onEdit!(loan),
              icon: const PhosphorIcon(
                PhosphorIconsRegular.pencilSimple,
                size: 18,
              ),
              label: const Text('Editar'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (summary.missingCount > 0)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _generate(loan),
                    icon: const PhosphorIcon(
                      PhosphorIconsRegular.calendarBlank,
                      size: 18,
                    ),
                    label: const Text('Gerar parcelas'),
                  ),
                  OutlinedButton.icon(
                    onPressed: summary.missingCount == 0
                        ? null
                        : () => _edit(loan),
                    icon: const PhosphorIcon(
                      PhosphorIconsRegular.plus,
                      size: 18,
                    ),
                    label: const Text('Adicionar parcela'),
                  ),
                ],
              ),
            if (summary.missingCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${summary.missingCount} parcela(s) ainda não cadastradas.',
                ),
              ),
            if (summary.reviewCount > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${summary.reviewCount} parcela(s) precisam de conferência e não entram no total pago.',
                ),
              ),
            const SizedBox(height: 20),
            if (summary.installments.isEmpty)
              const Text(
                'Adicione as parcelas com os valores do contrato para conferir os pagamentos.',
              ),
            _metricCards(context, loan, summary),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, box) => Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: box.maxWidth > 760
                        ? (box.maxWidth - 16) / 2
                        : box.maxWidth,
                    child: _scheduleChart(
                      context,
                      summary,
                      balances,
                      composition: false,
                    ),
                  ),
                  SizedBox(
                    width: box.maxWidth > 760
                        ? (box.maxWidth - 16) / 2
                        : box.maxWidth,
                    child: _scheduleChart(
                      context,
                      summary,
                      balances,
                      composition: true,
                    ),
                  ),
                  SizedBox(
                    width: box.maxWidth,
                    child: _paymentsCard(context, summary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _installmentsTable(context, loan, summary, analysis, balances),
          ],
        ),
      );
    },
  );
}

class _LoanLinePainter extends CustomPainter {
  const _LoanLinePainter(this.values, this.color);
  final List<int> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final maxValue = values.reduce((a, b) => a > b ? a : b).toDouble();
    if (maxValue <= 0) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final point = Offset(
        size.width * i / (values.length - 1),
        size.height * (1 - values[i] / maxValue),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LoanLinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}
