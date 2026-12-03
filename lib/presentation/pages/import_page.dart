import 'package:flutter/material.dart';

import '../theme/app_icons.dart';
import 'payroll_page.dart';

import '../widgets/dialogs/delete_record_button.dart';

import '../widgets/add_record_button.dart';

import '../../application/finance_store.dart';
import '../../application/statement_import.dart';
import '../../infrastructure/import_file.dart';
import '../../infrastructure/document_api.dart';
import '../../application/document_extraction.dart';
import '../../domain/production_section.dart';
import '../widgets/dialogs/record_editor.dart';
import '../../domain/transaction_period.dart';
import '../widgets/transaction_period_filter.dart';
import '../widgets/tables/import_review_table.dart';
import '../widgets/selection_actions.dart';

class ImportPage extends StatefulWidget {
  const ImportPage({
    super.key,
    required this.store,
    this.chooseFile,
    this.extractFile,
  });
  final FinanceStore store;
  final Future<SelectedImportFile?> Function()? chooseFile;
  final Future<DocumentExtraction> Function(
    SelectedImportFile,
    String, {
    String password,
  })? extractFile;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  String _source = 'statement';
  String? _account;
  String? _invoice;
  String? _file;
  String? _message;
  bool _busy = false;
  double? _readProgress;
  String _readStage = '';
  String? _rawText;
  String? _fileHash;
  List<String> _warnings = [];
  String get _origin => _file!.toLowerCase().endsWith('.ofx')
      ? 'ofx_statement'
      : _file!.toLowerCase().endsWith('.csv')
      ? 'csv_statement'
      : _source == 'receipt'
      ? 'receipt_photo'
      : 'pdf_statement';
  List<ImportLine> _lines = [];
  final Set<int> _selected = {};
  final Map<int, String> _categories = {};
  TransactionPeriodSelection _period = TransactionPeriodSelection(
    TransactionPeriod.all,
    DateTime.now(),
  );

  List<ImportLine> get _visibleLines =>
      _lines.where((line) => _period.contains(line.date)).toList()
        ..sort((a, b) {
          final result = b.date.compareTo(a.date);
          return result == 0 ? a.line.compareTo(b.line) : result;
        });

  int _selectedCount(List<ImportLine> lines, Set<String> duplicates) => lines
      .where(
        (line) =>
            _selected.contains(line.line) &&
            line.error == null &&
            !duplicates.contains('${line.line}'),
      )
      .length;

  Future<bool> _deleteReviewLines(
    List<ImportLine> lines, {
    bool onlySelected = true,
  }) async {
    final ids = lines
        .where((line) => !onlySelected || _selected.contains(line.line))
        .map((line) => line.line)
        .toSet();
    if (ids.isEmpty || _busy) return false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir linhas selecionadas?'),
        content: Text('${ids.length} linha(s) serão removidas da revisão.'),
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
    if (!mounted || confirmed != true) return false;
    setState(() {
      _lines.removeWhere((line) => ids.contains(line.line));
      _selected.removeAll(ids);
      _categories.removeWhere((id, _) => ids.contains(id));
    });
    return true;
  }

  void _clearReview() {
    _lines = [];
    _selected.clear();
    _categories.clear();
    _file = null;
    _message = null;
    _rawText = null;
    _fileHash = null;
    _warnings = [];
    _readProgress = null;
    _readStage = '';
    _period = TransactionPeriodSelection(TransactionPeriod.all, DateTime.now());
  }

  Set<String> _duplicates() {
    final seen = <String>{};
    for (final row in widget.store.rows('transactions')) {
      seen.add(
        ImportLine(
          line: 0,
          description: row['description'] ?? '',
          originalDescription: row['source_description'] ?? '',
          date: row['date'] ?? '',
          cents: int.tryParse(row['amount_cents'] ?? '') ?? 0,
          type: row['type'] ?? '',
          externalId: row['external_id'] ?? '',
        ).fingerprint(row['account_id'] ?? ''),
      );
    }
    final duplicateLines = <String>{};
    for (final line in _lines) {
      if (!seen.add(line.fingerprint(_account ?? ''))) {
        duplicateLines.add('${line.line}');
      }
    }
    return duplicateLines;
  }

  Future<void> _choose() async {
    if (_account == null) return;
    setState(() {
      _busy = true;
      _readProgress = 0;
      _readStage = 'Selecionando arquivo';
    });
    try {
      final file = await (widget.chooseFile ?? chooseImportFile)();
      if (!mounted) return;
      if (file == null) {
        setState(() => _readProgress = null);
        return;
      }
      setState(() {
        _clearReview();
        _file = file.name;
        _readProgress = 0.15;
        _readStage = 'Arquivo carregado';
      });
      setState(() => _readStage = 'Lendo lançamentos no backend');
      var password = '';
      DocumentExtraction extracted;
      while (true) {
        try {
          extracted = await (widget.extractFile ?? extractDocument)(
            file,
            _source,
            password: password,
          );
          break;
        } on PasswordRequiredException {
          final entered = await _promptPassword();
          if (!mounted) return;
          if (entered == null || entered.trim().isEmpty) {
            setState(() {
              _readProgress = null;
              _message = 'Leitura cancelada porque a senha não foi informada.';
            });
            return;
          }
          password = entered.trim();
          setState(
            () => _readStage = 'Lendo lançamentos com a senha informada',
          );
        }
      }
      if (!mounted) return;
      _rawText = extracted.text;
      _fileHash = extracted.fileHash;
      _warnings = extracted.warnings;
      var lines = extracted.lines;
      setState(() {
        _readProgress = 0.35;
        _readStage = 'Lançamentos identificados';
      });
      final enriched = await enrichImportLines(
        lines,
        store: widget.store,
        context: _source == 'receipt' ? (_rawText ?? '') : '',
        onProgress: (completed, total) {
          if (!mounted) return;
          setState(() {
            _readProgress = 0.35 + 0.65 * completed / total;
            _readStage = 'Classificando lançamentos ($completed/$total)';
          });
        },
      );
      if (!mounted) return;
      lines = enriched.lines;
      _warnings = [..._warnings, ...enriched.warnings];
      setState(() {
        _readProgress = 1;
        _readStage = _warnings.isEmpty
            ? 'Leitura concluída'
            : 'Leitura concluída com avisos';
        _lines = lines;
        for (final line in lines) {
          if (line.categoryId.isNotEmpty) {
            _categories[line.line] = line.categoryId;
          }
        }
        final dates =
            lines
                .map((line) => parseTransactionDate(line.date))
                .whereType<DateTime>()
                .toList()
              ..sort();
        _period = TransactionPeriodSelection(
          TransactionPeriod.all,
          dates.isEmpty ? DateTime.now() : dates.last,
        );
        final duplicates = _duplicates();
        _selected.addAll(
          lines
              .where(
                (line) =>
                    line.error == null && !duplicates.contains('${line.line}'),
              )
              .map((line) => line.line),
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _readProgress = null;
          _message = error is FormatException
              ? error.message.toString()
              : 'Não foi possível abrir o arquivo. Selecione-o novamente.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          if (_file == null || _lines.isEmpty) _readProgress = null;
        });
      }
    }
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

  Future<void> _confirm() async {
    if (_busy) return;
    final visibleLines = _visibleLines;
    final duplicates = _duplicates();
    if (_account == null ||
        _selectedCount(visibleLines, duplicates) == 0 ||
        (_source == 'invoice' && _invoice == null)) {
      return;
    }
    setState(() => _busy = true);
    final feedback = <FinanceRecord>[];
    final paths = <List<String>>[];
    String? batchId;
    if (_fileHash != null) {
      final existing = widget.store
          .rows('import_batches')
          .where((r) => r['file_hash'] == _fileHash);
      batchId = existing.isEmpty
          ? widget.store.save('import_batches', {
              'file_hash': _fileHash!,
              'file_name': _file!,
              'account_id': _account!,
              'source_origin': _origin,
              'imported_at': DateTime.now().toUtc().toIso8601String(),
            })['id']
          : existing.first['id'];
    }
    var count = 0;
    final imported = <int>{};
    for (final line in visibleLines) {
      if (!_selected.contains(line.line) ||
          line.error != null ||
          duplicates.contains('${line.line}')) {
        continue;
      }
      final categoryId = _categories[line.line] ?? '';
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
        ...line.toRecord(_account!, _origin),
        'recurring_id': '',
        'import_batch_id': ?batchId,
        'category_id': categoryId,
        'counterparty_id': counterpartyId,
        if (_source == 'invoice') 'invoice_id': _invoice!,
      });
      count++;
      imported.add(line.line);
    }
    final persisted = await widget.store.flush();
    final learned = persisted && await rememberConfirmedLines(feedback, paths);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _lines.removeWhere((line) => imported.contains(line.line));
      _selected.removeAll(imported);
      if (_lines.isEmpty) _clearReview();
      _message =
          '${persisted ? '$count movimentação(ões) importada(s). Confira o resultado em Movimentações.' : 'Os lançamentos estão aguardando gravação no banco local. Use Salvar novamente antes de fechar o aplicativo.'}${learned || !persisted ? '' : ' As movimentações foram gravadas, mas não foi possível atualizar as referências da IA.'}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.store
        .rows('accounts')
        .where((r) => _source != 'invoice' || r['type'] == 'credit_card')
        .toList();
    final invoices = widget.store
        .rows('invoices')
        .where((r) => r['account_id'] == _account)
        .toList();
    final duplicates = _duplicates();
    final visibleLines = _visibleLines;
    final selectedCount = _selectedCount(visibleLines, duplicates);
    if (_source == 'payroll') {
      return PayrollPage(store: widget.store, onBack: () => setState(() => _source = 'statement'));
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Importar documentos',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final entry in {
              'statement': 'Extrato bancário',
              'invoice': 'Fatura de cartão',
              'receipt': 'Nota fiscal',
              'payroll': 'Folha de pagamento',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: _source == entry.key,
                onSelected: _busy
                    ? null
                    : (_) => setState(() {
                        _source = entry.key;
                        _account = null;
                        _invoice = null;
                        _clearReview();
                      }),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final destination = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (accounts.isEmpty)
                      Text(
                        _source == 'invoice'
                            ? 'Cadastre um cartão de crédito em Contas e cartões para começar.'
                            : 'Cadastre uma conta em Contas e cartões para começar.',
                      ),
                    if (accounts.isNotEmpty)
                      DropdownButtonFormField<String>(
                        key: ValueKey('$_source-$_account'),
                        initialValue: _account,
                        decoration: const InputDecoration(
                          labelText: 'Conta ou cartão',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                        items: [
                          for (final row in accounts)
                            DropdownMenuItem(
                              value: row['id'],
                              child: Text(row['name'] ?? 'Conta'),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (value) => setState(() {
                                _account = value;
                                _invoice = null;
                                _clearReview();
                              }),
                      ),
                    if (_source == 'invoice' && _account != null) ...[
                      const SizedBox(height: 12),
                      if (invoices.isEmpty)
                        const Text(
                          'Cadastre a fatura deste cartão em Faturas para vincular as compras.',
                        ),
                      if (invoices.isNotEmpty)
                        DropdownButtonFormField<String>(
                          key: ValueKey('invoice-$_account-$_invoice'),
                          initialValue: _invoice,
                          decoration: const InputDecoration(
                            labelText: 'Fatura de destino',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final row in invoices)
                              DropdownMenuItem(
                                value: row['id'],
                                child: Text(row['reference_month'] ?? 'Fatura'),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) => setState(() {
                                  _invoice = value;
                                  _clearReview();
                                }),
                        ),
                    ],
                  ],
                );
                final document = Row(
                  children: [
                    FilledButton.icon(
                      onPressed:
                          _busy ||
                              _account == null ||
                              (_source == 'invoice' && _invoice == null)
                          ? null
                          : _choose,
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.uploadSimple,
                      ),
                      label: Text(
                        _busy ? 'Lendo documento…' : 'Selecionar documento',
                      ),
                    ),
                    if (_file != null) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _file!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ],
                );
                return constraints.maxWidth >= 680
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: destination),
                          const SizedBox(width: 20),
                          Expanded(flex: 2, child: document),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          destination,
                          const SizedBox(height: 12),
                          document,
                        ],
                      );
              },
            ),
          ),
        ),
        if (_readProgress != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              label:
                  'Progresso estimado da leitura: ${(_readProgress! * 100).round()}%',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '$_readStage · ${(_readProgress! * 100).round()}% estimado',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _readProgress),
                ],
              ),
            ),
          ),
        if (_message != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(_message!),
            ),
          ),
        for (final warning in _warnings)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(warning),
          ),
        if (_lines.isNotEmpty) ...[
          const SizedBox(height: 20),
          TransactionPeriodFilter(
            value: _period,
            onChanged: (value) => setState(() => _period = value),
          ),
          const SizedBox(height: 12),
          ImportReviewTable(
            accountId: _account,
            onLineChanged: _updateLineInline,
            lines: visibleLines,
            store: widget.store,
            selected: _selected,
            duplicates: duplicates,
            categories: _categories,
            onSelected: (line, value) => setState(() {
              if (value) {
                _selected.add(line.line);
              } else {
                _selected.remove(line.line);
              }
            }),
            onSelectAll: (pageLines, value) => setState(() {
              for (final line in pageLines.where(
                (line) =>
                    line.error == null && !duplicates.contains('${line.line}'),
              )) {
                if (value) {
                  _selected.add(line.line);
                } else {
                  _selected.remove(line.line);
                }
              }
            }),
            onCategoryChanged: (line, value) =>
                setState(() => _categories[line.line] = value),
            onEdit: _editLine,
          ),
          const SizedBox(height: 12),
          SelectionActions(
            selectedCount: selectedCount,
            leading: _rawText == null
                ? null
                : AddRecordButton(
                    onPressed: () => _editLine(),
                    tooltip: 'Adicionar lançamento do documento',
                  ),
            onSelectAll: _busy || visibleLines.isEmpty
                ? null
                : () => setState(() {
                    _selected.addAll(
                      visibleLines
                          .where(
                            (line) =>
                                line.error == null &&
                                !duplicates.contains('${line.line}'),
                          )
                          .map((line) => line.line),
                    );
                  }),
            onClear: _busy || selectedCount == 0
                ? null
                : () => setState(() {
                    _selected.removeAll(visibleLines.map((line) => line.line));
                  }),
            onDelete: _busy || selectedCount == 0
                ? null
                : () => _deleteReviewLines(visibleLines),
            onConfirm: _busy || selectedCount == 0 ? null : _confirm,
          ),
        ],
        if (_rawText != null)
          ExpansionTile(
            title: const Text('Ver texto extraído'),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: SelectableText(_rawText!),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _updateLineInline(ImportLine line, FinanceRecord patch) async {
    final values = {
      ...line.toRecord('', ''),
      'category_id': _categories[line.line] ?? line.categoryId,
      ...patch,
    };
    final type = values['type']!;
    final cents = int.parse(values['amount_cents']!);
    if (!{'income', 'expense'}.contains(type)) {
      throw const FormatException('Escolha Receita ou Despesa para importar.');
    }
    final error = parseTransactionDate(values['date']) == null
        ? 'Corrigir data'
        : values['description']!.trim().isEmpty
        ? 'Corrigir descrição'
        : cents <= 0
        ? 'Corrigir valor'
        : null;
    final updated = ImportLine(
      line: line.line,
      description: values['description']!,
      date: values['date']!,
      cents: cents,
      type: type,
      counterpartyName: values['counterparty_name'] ?? '',
      paymentMethod: values['payment_method'] ?? '',
      productName: values['product_name'] ?? '',
      categoryId: values['category_id'] ?? '',
      counterpartyAlias: line.counterpartyAlias,
      originalDescription: line.originalDescription.isEmpty
          ? line.description
          : line.originalDescription,
      externalId: line.externalId,
      rawText: line.rawText,
      error: error,
    );
    setState(() {
      _lines[_lines.indexOf(line)] = updated;
      _categories[line.line] = values['category_id'] ?? '';
      if (error != null || _duplicates().contains('${line.line}')) {
        _selected.remove(line.line);
      }
    });
  }

  Future<void> _editLine([ImportLine? line]) async {
    const section = ProductionSection(
      'transactions',
      'Movimentações',
      'lançamento',
      '',
      PhosphorIconsRegular.arrowsLeftRight,
      [
        'description',
        'counterparty_name',
        'payment_method',
        'product_name',
        'type',
        'amount_cents',
        'date',
        'category_id',
      ],
    );
    final result = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) => RecordEditor(
        section: section,
        store: widget.store,
        onDelete: line == null
            ? null
            : () => _deleteReviewLines([line], onlySelected: false),
        record: {
          'description': line?.description ?? '',
          'counterparty_name': line?.counterpartyName ?? '',
          'payment_method': line?.paymentMethod ?? '',
          'product_name': line?.productName ?? '',
          'type': line?.type ?? 'expense',
          'amount_cents': line == null ? '' : '${line.cents}',
          'date': line?.date ?? '',
          'category_id': line == null
              ? ''
              : (_categories[line.line] ?? line.categoryId),
        },
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      final id =
          line?.line ??
          (_lines.fold<int>(0, (max, row) => row.line > max ? row.line : max) +
              1);
      final updated = ImportLine(
        line: id,
        description: result['description']!,
        counterpartyName: result['counterparty_name'] ?? '',
        paymentMethod: result['payment_method'] ?? '',
        productName: result['product_name'] ?? '',
        date: result['date']!,
        cents: int.parse(result['amount_cents']!),
        type: result['type']!,
        externalId: line?.externalId ?? '',
        rawText: line?.rawText ?? '',
        originalDescription: line?.originalDescription ?? '',
        counterpartyAlias: line?.counterpartyAlias ?? '',
        categoryId: line?.categoryId ?? '',
      );
      if (line == null) {
        _lines.add(updated);
      } else {
        _lines[_lines.indexOf(line)] = updated;
      }
      _categories[id] = result['category_id'] ?? '';
      _selected.add(id);
      if (_duplicates().contains('$id')) _selected.remove(id);
    });
  }
}
