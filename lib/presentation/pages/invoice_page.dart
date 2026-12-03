import 'package:flutter/material.dart';

import '../../application/document_extraction.dart';
import '../../application/finance_store.dart';
import '../../application/statement_import.dart';
import '../../infrastructure/document_api.dart';
import '../../infrastructure/import_file.dart';
import '../theme/app_icons.dart';
import '../widgets/dialogs/delete_record_button.dart';
import '../widgets/tables/invoice_statement.dart';

String _money(dynamic value) => formatMoney(value.toString());

class InvoicePage extends StatefulWidget {
  const InvoicePage({super.key, required this.store});
  final FinanceStore store;
  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  bool busy = false;
  String? error;
  SelectedImportFile? file;
  DocumentExtraction? extraction;
  List<ImportLine> lines = [];
  List<String> warnings = [];
  String account = '';

  List<FinanceRecord> get cards => widget.store
      .rows('accounts')
      .where((row) => row['type'] == 'credit_card')
      .toList();

  List<FinanceRecord> get invoices {
    final rows = [...widget.store.rows('invoices')];
    rows.sort((a, b) => (b['due_date'] ?? '').compareTo(a['due_date'] ?? ''));
    return rows;
  }

  List<FinanceRecord> transactionsFor(String invoiceId) => widget.store
      .rows('transactions')
      .where((row) => row['invoice_id'] == invoiceId)
      .toList()
    ..sort((a, b) => (b['date'] ?? '').compareTo(a['date'] ?? ''));

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        error = e is FormatException
            ? e.message.toString()
            : 'Falha ao acessar o backend local. Tente novamente.';
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> selectFile() async {
    final picked = await chooseImportFile();
    if (picked == null || !mounted) return;
    setState(() {
      file = picked;
      extraction = null;
      lines = [];
      warnings = [];
    });
    await run(() => parse(picked));
  }

  Future<void> parse(SelectedImportFile picked) async {
    var password = '';
    DocumentExtraction extracted;
    while (true) {
      try {
        extracted = await extractDocument(picked, 'invoice', password: password);
        break;
      } on PasswordRequiredException {
        final entered = await _promptPassword();
        if (!mounted) return;
        if (entered == null || entered.trim().isEmpty) {
          setState(() {
            error = 'Leitura cancelada porque a senha não foi informada.';
          });
          return;
        }
        password = entered.trim();
      }
    }
    final enriched = await enrichImportLines(extracted.lines, store: widget.store);
    if (!mounted) return;
    setState(() {
      extraction = extracted;
      lines = enriched.lines;
      warnings = [...extracted.warnings, ...enriched.warnings];
      account = _guessAccount(extracted.invoice?['card']);
    });
  }

  String _guessAccount(dynamic cardHint) {
    if (cards.isEmpty) return '';
    final hint = (cardHint ?? '').toString().trim().toLowerCase();
    if (hint.isNotEmpty) {
      for (final card in cards) {
        if ((card['name'] ?? '').toLowerCase().contains(hint)) {
          return card['id']!;
        }
      }
    }
    return cards.length == 1 ? cards.first['id']! : '';
  }

  Future<void> confirm() async {
    final document = extraction!;
    if (account.isEmpty) {
      setState(() => error = 'Selecione o cartão da fatura.');
      return;
    }
    if (widget.store
        .rows('import_batches')
        .any((row) => row['file_hash'] == document.fileHash)) {
      setState(() => error = 'Esta fatura já foi importada.');
      return;
    }
    final header = document.invoice ?? const {};
    final parsedTotal = header['total_cents'] is int
        ? header['total_cents'] as int
        : int.tryParse('${header['total_cents'] ?? 0}') ?? 0;
    final totalCents = parsedTotal > 0
        ? parsedTotal
        : lines
              .where((line) => line.type == 'expense')
              .fold<int>(0, (sum, line) => sum + line.cents);

    final batch = widget.store.save('import_batches', {
      'file_hash': document.fileHash,
      'file_name': file?.name ?? 'fatura.pdf',
      'account_id': account,
      'source_origin': 'pdf_invoice',
      'imported_at': DateTime.now().toUtc().toIso8601String(),
    });
    final invoice = widget.store.save('invoices', {
      'account_id': account,
      'reference_month': '${header['reference_month'] ?? ''}',
      'closing_date': '${header['closing_date'] ?? ''}',
      'due_date': '${header['due_date'] ?? ''}',
      'total_cents': '$totalCents',
      'status': 'open',
    });

    final feedback = <FinanceRecord>[];
    final paths = <List<String>>[];
    var count = 0;
    for (final line in lines) {
      if (line.error != null) continue;
      final categoryId = line.categoryId;
      final counterpartyId = widget.store.upsertCounterparty(
        line.counterpartyName,
        categoryId: categoryId,
        alias: line.counterpartyAlias,
      );
      feedback.add({
        'source_description': line.originalDescription.isEmpty
            ? line.description
            : line.originalDescription,
        'description': line.description,
        'counterparty_name': line.counterpartyName,
        'counterparty_alias': line.counterpartyAlias,
        'payment_method': line.paymentMethod,
        'product_name': line.productName,
        'type': line.type,
      });
      paths.add(
        widget.store
            .categoryPath(categoryId)
            .map((row) => row['name'] ?? '')
            .toList(),
      );
      widget.store.save('transactions', {
        ...line.toRecord(account, 'pdf_invoice'),
        'recurring_id': '',
        'import_batch_id': batch['id']!,
        'category_id': categoryId,
        'counterparty_id': counterpartyId,
        'invoice_id': invoice['id']!,
      });
      count++;
    }
    final persisted = await widget.store.flush();
    final learned =
        persisted && await rememberConfirmedLines(feedback, paths);
    if (!mounted) return;
    setState(() {
      file = null;
      extraction = null;
      lines = [];
      warnings = [];
      account = '';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          persisted
              ? 'Fatura importada com $count lançamentos. Confira em Movimentações.'
              : 'A fatura está aguardando gravação no banco local. Use Salvar novamente antes de fechar.',
        ),
      ),
    );
    if (!persisted || !learned) {
      // A falha de gravação aparece no banner do store; nada mais a fazer aqui.
    }
  }

  Future<void> removeInvoice(FinanceRecord invoice) async {
    final count = transactionsFor(invoice['id']!).length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover fatura?'),
        content: Text(
          'A fatura ${invoice['reference_month']} será removida junto com $count lançamento(s) vinculado(s). Esta ação não pode ser desfeita.',
        ),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.pop(context, false),
            icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 18),
            label: const Text('Cancelar'),
          ),
          DeleteRecordButton(onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final invoiceId = invoice['id']!;
    final transactions = transactionsFor(invoiceId);
    final batchIds = transactions
        .map((tx) => tx['import_batch_id'] ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
    String? error;
    for (final tx in transactions) {
      error ??= widget.store.delete('transactions', tx['id']!);
    }
    error ??= widget.store.delete('invoices', invoiceId);
    // Libera o arquivo para poder ser importado novamente.
    for (final batchId in batchIds) {
      widget.store.save('import_batches', {'file_hash': ''}, id: batchId);
    }
    final saved = await widget.store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              (saved
                  ? 'Fatura removida.'
                  : 'Remoção aguardando gravação no banco local.'),
        ),
      ),
    );
  }

  Future<String?> _promptPassword() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Documento protegido por senha'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Informe a senha da fatura (geralmente o CPF ou a data de nascimento do titular).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Senha',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (value) => Navigator.pop(context, value),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Abrir'),
          ),
        ],
      ),
    );
  }

  Widget cardSelect() {
    return DropdownButtonFormField<String>(
      key: ValueKey('invoice-card-$account'),
      initialValue: cards.any((c) => c['id'] == account) ? account : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Cartão da fatura',
        isDense: true,
      ),
      items: [
        for (final card in cards)
          DropdownMenuItem(
            value: card['id'],
            child: Text(card['name'] ?? 'Cartão'),
          ),
      ],
      onChanged: busy ? null : (value) => setState(() => account = value ?? ''),
    );
  }

  FinanceRecord lineItem(ImportLine line) => {
    'id': '',
    'date': line.date,
    'description': line.description,
    'amount_cents': '${line.cents}',
    'type': line.type,
    'installment_number':
        line.installmentNumber > 0 ? '${line.installmentNumber}' : '',
    'installment_total':
        line.installmentTotal > 0 ? '${line.installmentTotal}' : '',
    'category_id': line.categoryId,
  };

  Widget preview() {
    final document = extraction!;
    final header = document.invoice ?? const {};
    final statementHeader = {
      'card_name': widget.store.referenceLabel('accounts', account),
      'reference_month': '${header['reference_month'] ?? ''}',
      'closing_date': '${header['closing_date'] ?? ''}',
      'due_date': '${header['due_date'] ?? ''}',
      'total_cents':
          header['total_cents'] is int ? header['total_cents'] as int : 0,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(file!.name, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        cardSelect(),
        if (cards.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Cadastre um cartão de crédito em Contas e cartões para importar a fatura.',
            ),
          ),
        const SizedBox(height: 16),
        InvoiceStatement(
          header: statementHeader,
          items: [for (final line in lines) lineItem(line)],
          store: widget.store,
        ),
        if (warnings.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              warnings.join('\n'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: busy || account.isEmpty ? null : confirm,
              child: const Text('Importar fatura'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      file = null;
                      extraction = null;
                      lines = [];
                      warnings = [];
                      account = '';
                      error = null;
                    }),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ],
    );
  }

  Widget invoiceTile(FinanceRecord invoice) {
    final items = transactionsFor(invoice['id']!);
    final header = {
      'card_name': widget.store.referenceLabel(
        'accounts',
        invoice['account_id'],
      ),
      'reference_month': invoice['reference_month'] ?? '',
      'closing_date': invoice['closing_date'] ?? '',
      'due_date': invoice['due_date'] ?? '',
      'total_cents': int.tryParse(invoice['total_cents'] ?? '') ?? 0,
    };
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        key: PageStorageKey('invoice-${invoice['id']}'),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          "${header['card_name']} · ${invoice['reference_month']}",
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          "Vencimento ${_dateBR(invoice['due_date'] ?? '')} · ${_money(invoice['total_cents'] ?? '0')} · ${items.length} lançamento(s)",
          style: Theme.of(context).textTheme.bodySmall,
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InvoiceStatement(
            header: header,
            items: items,
            store: widget.store,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => removeInvoice(invoice),
              icon: const PhosphorIcon(PhosphorIconsRegular.trash, size: 18),
              label: const Text('Remover fatura'),
            ),
          ),
        ],
      ),
    );
  }

  String _dateBR(String value) =>
      value.split('-').length == 3
      ? value.split('-').reversed.join('/')
      : (value.isEmpty ? '—' : value);

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Faturas',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (extraction != null)
          preview()
        else ...[
          Wrap(
            spacing: 12,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : () => run(selectFile),
                icon: const Icon(Icons.upload_file),
                label: const Text('Importar fatura do cartão'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (invoices.isEmpty && !busy && error == null)
            const Text('Nenhuma fatura importada.'),
          for (final invoice in invoices) invoiceTile(invoice),
        ],
      ],
    );
  }
}
