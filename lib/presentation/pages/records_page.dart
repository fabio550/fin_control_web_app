import 'package:flutter/material.dart';

import '../theme/app_icons.dart';

import '../widgets/dialogs/delete_record_button.dart';

import '../widgets/add_record_button.dart';
import '../widgets/expandable_search.dart';
import '../widgets/inline_record_cell.dart';
import '../widgets/dialogs/bank_picker_dialog.dart';
import '../widgets/banks/bank_logo.dart';
import '../widgets/tables/accounts_table.dart';
import '../widgets/dialogs/credit_card_editor.dart';
import '../widgets/tables/loans_table.dart';
import '../widgets/dialogs/loan_details_dialog.dart';
import '../widgets/tables/recurrences_table.dart';
import '../widgets/dialogs/installment_purchase_dialogs.dart';
import '../widgets/tables/installment_purchases_table.dart';
import '../../domain/recurrence.dart';

import '../../application/finance_store.dart';
import '../../domain/finance_module.dart';
import '../../domain/production_section.dart';
import '../widgets/dialogs/record_editor.dart';
import '../widgets/selection_actions.dart';
import '../widgets/dialogs/delete_selected_records.dart';
import '../widgets/tables/categories_list.dart';
import '../widgets/tables/counterparties_table.dart';
import '../../domain/transaction_period.dart';
import '../widgets/transaction_period_filter.dart';
import '../widgets/tables/transactions_table.dart';

class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.section, required this.store});
  final ProductionSection section;
  final FinanceStore store;

  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  String _query = '';
  String _categoryFilter = '';
  String _originFilter = '';
  String _destinationFilter = '';
  bool _showCards = false;
  bool _showPurchases = false;
  bool get _accounts => widget.section.table == 'accounts';
  bool get _loans => widget.section.table == 'loan_contracts';
  bool get _recurrences => widget.section.table == 'recurring_transactions';
  String get _singular =>
      _accounts && _showCards ? 'cartão' : widget.section.singular;
  final Set<String> _selected = {};
  bool _deleting = false;

  void _selectRows(List<FinanceRecord> rows, bool value) => setState(() {
    for (final row in rows) {
      if (value) {
        _selected.add(row['id']!);
      } else {
        _selected.remove(row['id']);
      }
    }
  });
  TransactionPeriodSelection _period = TransactionPeriodSelection(
    TransactionPeriod.month,
    DateTime.now(),
  );
  bool get _transactions => widget.section.table == 'transactions';

  bool _matchesTransaction(FinanceRecord record) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    final account = widget.store.referenceLabel('accounts', record['account_id']);
    final source = widget.store.referenceLabel('accounts', record['source_account_id']);
    final destination = widget.store.referenceLabel('accounts', record['destination_account_id']);
    final transferGroup = record['transfer_group_id'] ?? '';
    final pairedAccount = transferGroup.isEmpty ? '' : widget.store.rows('transactions')
        .where((other) => other['id'] != record['id'] &&
            other['transfer_group_id'] == transferGroup)
        .map((other) => widget.store.referenceLabel('accounts', other['account_id']))
        .firstOrNull ?? '';
    final merchant = (record['counterparty_id'] ?? '').isNotEmpty
        ? widget.store.referenceLabel('counterparties', record['counterparty_id'])
        : record['counterparty_name'] ?? '';
    return [account, source, destination, pairedAccount, merchant,
      widget.store.categoryName(record['category_id']),
      widget.store.subcategoryName(record['category_id']),
      record['description'] ?? '',
    ].any((value) => value.toLowerCase().contains(query));
  }

  String _categoryRoot(FinanceRecord record) =>
      widget.store.categoryPath(record['category_id']).firstOrNull?['id'] ?? '';

  String _originOf(FinanceRecord record) => record['type'] == 'income'
      ? (record['source_account_id'] ?? '')
      : (record['account_id'] ?? '');

  String _destinationOf(FinanceRecord record) {
    final type = record['type'] ?? '';
    if (type == 'expense') return 'cp:${record['counterparty_id'] ?? ''}';
    if (type == 'transfer_out') {
      return 'acc:${record['destination_account_id'] ?? ''}';
    }
    return 'acc:${record['account_id'] ?? ''}';
  }

  bool _matchesFilters(FinanceRecord record) =>
      (_categoryFilter.isEmpty || _categoryRoot(record) == _categoryFilter) &&
      (_originFilter.isEmpty || _originOf(record) == _originFilter) &&
      (_destinationFilter.isEmpty ||
          _destinationOf(record) == _destinationFilter);

  Widget _filterButton() {
    final rootCategories = widget.store
        .rows('categories')
        .where((category) => (category['parent_id'] ?? '').isEmpty)
        .toList();
    final accounts = widget.store.rows('accounts');
    final counterparties = widget.store.rows('counterparties');

    Widget dropdown(
      String label,
      String value,
      Map<String, String> options,
      ValueChanged<String> onChanged,
    ) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          DropdownButton<String>(
            value: options.containsKey(value) ? value : '',
            isExpanded: true,
            items: [
              const DropdownMenuItem(value: '', child: Text('Todos')),
              for (final entry in options.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (selected) => onChanged(selected ?? ''),
          ),
        ],
      );
    }

    final hasFilters =
        _categoryFilter.isNotEmpty ||
        _originFilter.isNotEmpty ||
        _destinationFilter.isNotEmpty;

    return MenuAnchor(
      builder: (context, controller, _) => SizedBox.square(
        dimension: recordControlHeight,
        child: IconButton.filled(
          onPressed: controller.isOpen ? controller.close : controller.open,
          tooltip: 'Filtrar',
          icon: const PhosphorIcon(PhosphorIconsRegular.funnel, size: 20),
          style: IconButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: recordControlRadius,
            ),
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
            padding: EdgeInsets.zero,
            minimumSize: const Size.square(recordControlHeight),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Filtrar movimentações',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 12),
                dropdown('Categoria', _categoryFilter, {
                  for (final category in rootCategories)
                    category['id']!: category['name'] ?? '',
                }, (value) => setState(() => _categoryFilter = value)),
                const SizedBox(height: 12),
                dropdown('Origem', _originFilter, {
                  for (final account in accounts)
                    account['id']!: account['name'] ?? 'Conta',
                }, (value) => setState(() => _originFilter = value)),
                const SizedBox(height: 12),
                dropdown('Destino', _destinationFilter, {
                  for (final account in accounts)
                    'acc:${account['id']}': 'Conta · ${account['name']}',
                  for (final counterparty in counterparties)
                    'cp:${counterparty['id']}':
                        'Estabelecimento · ${counterparty['name']}',
                }, (value) => setState(() => _destinationFilter = value)),
                if (hasFilters) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _categoryFilter = '';
                        _originFilter = '';
                        _destinationFilter = '';
                      }),
                      icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 16),
                      label: const Text('Limpar filtros'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addPurchase() async {
    final purchase = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) => InstallmentPurchaseEditor(store: widget.store),
    );
    if (!mounted || purchase == null) return;
    await _openPurchase(purchase);
  }

  Future<void> _editPurchase(FinanceRecord purchase) async {
    final updated = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) =>
          InstallmentPurchaseEditor(store: widget.store, purchase: purchase),
    );
    if (!mounted || updated == null) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Compra parcelada atualizada.')),
    );
  }

  Future<void> _openPurchase(FinanceRecord purchase) async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          InstallmentPurchaseDetails(store: widget.store, purchase: purchase),
    );
    if (mounted) setState(() {});
  }

  Future<void> _edit([FinanceRecord? record]) async {
    if (_accounts &&
        (record == null ? _showCards : record['type'] == 'credit_card')) {
      await _editCreditCard(record);
      return;
    }
    FinanceRecord initialValues = {};
    if (record == null && widget.section.table == 'accounts') {
      final selection = await showDialog<BankSelection>(
        context: context,
        builder: (_) => const BankPickerDialog(),
      );
      if (!mounted || selection == null) return;
      initialValues = {
        ...?selection.bank?.accountValues,
        'type': selection.accountType,
        if (selection.accountType == 'payroll') 'name': 'Folha de pagamento',
      };
    }
    final isSubcategory =
        widget.section.table == 'categories' &&
        (record?['parent_id'] ?? '').isNotEmpty;
    final editorSection = isSubcategory
        ? const ProductionSection(
            'categories',
            'Subcategorias',
            'subcategoria',
            '',
            PhosphorIconsRegular.shapes,
            ['name'],
          )
        : widget.section;
    final values = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) => RecordEditor(
        section: editorSection,
        store: widget.store,
        record: record,
        initialValues: initialValues,
        creditCardOnly: _accounts ? false : null,
        validateRecord: _recurrences ? validateRecurrenceValues : null,
        onDelete: record == null ? null : () => _delete(record),
      ),
    );
    if (!mounted || values == null) return;
    final savedRecord = widget.store.save(
      widget.section.table,
      values,
      id: record?['id'],
    );
    final saved = await widget.store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !saved
              ? 'Alterações aguardando gravação no banco local.'
              : record == null
              ? 'Cadastro adicionado.'
              : 'Alterações salvas.',
        ),
      ),
    );
    if (_loans && record == null && saved) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => LoanDetailsDialog(store: widget.store,
          loanId: savedRecord['id']!, onEdit: _edit),
      ));
    }
  }

  Future<void> _editCreditCard(FinanceRecord? record) async {
    final draft = await showDialog<CreditCardDraft>(
      context: context,
      builder: (_) => CreditCardEditor(
        record: record,
        details: widget.store.creditCardDetails(record?['id']),
        onDelete: record == null ? null : () => _delete(record),
      ),
    );
    if (!mounted || draft == null) return;
    widget.store.saveCreditCard(
      draft.account,
      draft.details,
      id: record?['id'],
    );
    final saved = await widget.store.flush();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !saved
              ? 'Alterações aguardando gravação no banco local.'
              : record == null
              ? 'Cartão adicionado.'
              : 'Cartão atualizado.',
        ),
      ),
    );
  }

  Future<void> _addSubcategory(FinanceRecord parent) async {
    const section = ProductionSection(
      'categories',
      'Subcategorias',
      'subcategoria',
      '',
      PhosphorIconsRegular.shapes,
      ['name'],
    );
    final values = await showDialog<FinanceRecord>(
      context: context,
      builder: (_) => RecordEditor(section: section, store: widget.store),
    );
    if (!mounted || values == null) return;
    widget.store.save('categories', {
      ...values,
      'parent_id': parent['id']!,
      'type': parent['type']!,
    });
    await widget.store.flush();
  }

  Future<bool> _delete(FinanceRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir $_singular?'),
        content: Text('O cadastro “${_title(record)}” será removido.'),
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
    final error = widget.store.delete(widget.section.table, record['id']!);
    final saved = error != null || await widget.store.flush();
    if (!mounted) return error == null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error ??
              (saved
                  ? 'Cadastro excluído.'
                  : 'Exclusão aguardando gravação no banco local.'),
        ),
      ),
    );
    return error == null;
  }

  Future<void> _deleteSelected(List<FinanceRecord> records) async {
    if (records.isEmpty || _deleting) return;
    setState(() => _deleting = true);
    try {
      final deleted = await deleteSelectedRecords(
        context: context,
        store: widget.store,
        table: widget.section.table,
        records: records,
      );
      if (mounted) setState(() => _selected.removeAll(deleted));
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Widget _inlineTitle(FinanceRecord row) {
    final text = Text(
      _title(row),
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w600),
    );
    final field = widget.section.fields.contains('name')
        ? 'name'
        : widget.section.fields.contains('description')
        ? 'description'
        : null;
    if (field == null) return text;
    return InlineRecordCell(
      store: widget.store,
      table: widget.section.table,
      record: row,
      field: field,
      child: text,
    );
  }

  String _title(FinanceRecord record) => widget.section.table == 'budgets'
      ? widget.store.referenceLabel('categories', record['category_id'])
      : widget.section.table == 'invoices'
      ? '${widget.store.referenceLabel('accounts', record['account_id'])} · ${record['reference_month']}'
      : FinanceStore.recordTitle(record);

  String _detail(String key, String value) {
    if (value.isEmpty) return 'Não informado';
    final module = financeModules.singleWhere(
      (m) => m.tableName == widget.section.table,
    );
    final field = module.columns.singleWhere((f) => f.key == key);
    if (key.endsWith('_cents')) return formatMoney(value);
    if (field.references != null) {
      return widget.store.referenceLabel(
        field.references!.split('.').first,
        value,
      );
    }
    if (field.type == 'date') {
      final parts = value.split('-');
      return parts.length == 3 ? parts.reversed.join('/') : value;
    }
    if (field.type == 'boolean') return value == 'true' ? 'Sim' : 'Não';
    return fieldOptions(widget.section.table, key)[value] ?? value;
  }

  @override
  Widget build(BuildContext context) {
    final purchaseRows = _recurrences && _showPurchases
        ? widget.store
              .rows('installment_purchases')
              .where(
                (row) =>
                    '${row['description']} ${row['payer_name']} ${widget.store.categoryLabel(row['category_id'])}'
                        .toLowerCase()
                        .contains(_query.toLowerCase()),
              )
              .toList()
        : <FinanceRecord>[];
    final rows = widget.store
        .rows(widget.section.table)
        .where(
          (record) =>
              (!_transactions || _period.contains(record['date'])) &&
              (!_accounts || (record['type'] == 'credit_card') == _showCards) &&
              (_transactions
                  ? (_matchesTransaction(record) && _matchesFilters(record))
                  : widget.section.fields.any(
                (key) => _detail(
                  key,
                  record[key] ?? '',
                ).toLowerCase().contains(_query.toLowerCase()),
              )),
        )
        .toList();
    if (_transactions) {
      rows.sort((a, b) => (b['date'] ?? '').compareTo(a['date'] ?? ''));
    }
    _selected.retainAll(widget.store.rows(widget.section.table)
        .map((row) => row['id']!));
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          widget.section.title,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final add = AddRecordButton(
                onPressed: _recurrences && _showPurchases
                    ? _addPurchase
                    : () => _edit(),
                tooltip: _recurrences && _showPurchases
                    ? 'Adicionar compra parcelada'
                    : 'Adicionar $_singular',
              );
            final search = ExpandableSearch(
              maxWidth: constraints.maxWidth.clamp(0.0, 300.0),
                onChanged: (value) => setState(() => _query = value),
              );
            final filter = _transactions ? _filterButton() : null;
            if (_transactions) {
              return Stack(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Center(
                      child: TransactionPeriodFilter(
                        value: _period,
                        onChanged: (value) => setState(() => _period = value),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        add,
                        const SizedBox(width: 8),
                        search,
                      ],
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        filter!,
                      ],
                    ),
                  ),
                ],
              );
            }
            return Wrap(
            spacing: 16,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_accounts)
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Contas'),
                      icon: PhosphorIcon(PhosphorIconsRegular.wallet, size: 18),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('Cartões'),
                      icon: PhosphorIcon(
                        PhosphorIconsRegular.creditCard,
                        size: 18,
                      ),
                    ),
                  ],
                  selected: {_showCards},
                  onSelectionChanged: _deleting
                      ? null
                      : (selection) => setState(() {
                          _showCards = selection.single;
                          _selected.clear();
                        }),
                ),
              if (_recurrences)
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Recorrentes')),
                    ButtonSegment(value: true, label: Text('Parceladas')),
                  ],
                  selected: {_showPurchases},
                  onSelectionChanged: (selection) => setState(() {
                    _showPurchases = selection.single;
                    _selected.clear();
                  }),
                ),
              add,
              search,
            ],
          );
          },
        ),
        const SizedBox(height: 16),
        if (_recurrences && !_showPurchases)
          RecurrencesTable(
            rows: rows,
            store: widget.store,
            onEdit: _edit,
            selected: _selected,
            onSelected: (row, value) => _selectRows([row], value),
            onSelectAll: _selectRows,
          ),
        if (_recurrences && _showPurchases)
          InstallmentPurchasesTable(
            rows: purchaseRows,
            store: widget.store,
            onEdit: _editPurchase,
            onDetails: _openPurchase,
          ),
        if (_loans)
          LoansTable(
            rows: rows,
            store: widget.store,
            onDetails: (loan) => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => LoanDetailsDialog(store: widget.store,
                loanId: loan['id']!, onEdit: _edit),
            )),
          ),
        if (_accounts)
          AccountsTable(
            store: widget.store,
            key: ValueKey(_showCards),
            rows: rows,
            cards: _showCards,
            cardDetails: {
              for (final details in widget.store.rows('credit_card_details'))
                details['account_id']!: details,
            },
            selected: _selected,
            onSelected: (row, value) => _selectRows([row], value),
            onSelectAll: _selectRows,
          ),
        if (_transactions) ...[
          TransactionsTable(
            rows: rows,
            store: widget.store,
            onEdit: _edit,
            onDelete: _delete,
            selected: _selected,
            onSelected: (row, value) => _selectRows([row], value),
            onSelectAll: _selectRows,
          ),
        ],
        if (!_transactions &&
            !_accounts &&
            !_loans &&
            !_recurrences &&
            widget.section.table != 'categories' &&
            widget.section.table != 'counterparties' &&
            rows.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  PhosphorIcon(
                    widget.section.icon,
                    size: 40,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _query.isEmpty
                        ? 'Nenhum cadastro por aqui ainda'
                        : 'Nenhum resultado para esta busca',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _query.isEmpty
                        ? 'Use o botão acima para começar.'
                        : 'Tente buscar outro nome ou valor.',
                  ),
                ],
              ),
            ),
          ),
        if (widget.section.table == 'counterparties')
          CounterpartiesTable(
            selected: _selected,
            onSelected: (row, value) => _selectRows([row], value),
            onSelectAll: _selectRows,
            rows: rows,
            store: widget.store,
            onEdit: _edit,
            onDelete: _delete,
          ),
        if (widget.section.table == 'categories')
          CategoriesList(
            onAddSubcategory: _addSubcategory,
            store: widget.store,
            query: _query,
            onEdit: _edit,
            onDelete: _delete,
          ),
        if (!_transactions &&
            !_accounts &&
            !_loans &&
            !_recurrences &&
            widget.section.table != 'categories' &&
            widget.section.table != 'counterparties')
          for (final row in rows)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: _selected.contains(row['id']),
                          onChanged: (value) =>
                              _selectRows([row], value ?? false),
                        ),
                        if (widget.section.table == 'accounts' &&
                            (row['bank_ispb'] ?? '').isNotEmpty)
                          BankLogo(
                            asset: row['bank_logo_asset'],
                            url: row['bank_logo_url'],
                          )
                        else
                          PhosphorIcon(
                            widget.section.icon,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        const SizedBox(width: 12),
                        Expanded(child: _inlineTitle(row)),
                      ],
                    ),
                    const Divider(),
                    Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      children: [
                        for (final key in widget.section.fields.where(
                          (key) => key != 'name' && key != 'description',
                        ))
                          SizedBox(
                            width: 190,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  financeModules
                                      .singleWhere(
                                        (m) =>
                                            m.tableName == widget.section.table,
                                      )
                                      .columns
                                      .singleWhere((f) => f.key == key)
                                      .label
                                      .replaceAll(' (centavos)', ''),
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                InlineRecordCell(
                                  store: widget.store,
                                  table: widget.section.table,
                                  record: row,
                                  field: key,
                                  child: Text(_detail(key, row[key] ?? '')),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        if (widget.section.table != 'categories') const SizedBox(height: 12),
        if (widget.section.table != 'categories' && !_loans)
          SelectionActions(
            selectedCount: _selected.length,
            deleteLabel: _transactions ? 'Excluir selecionadas' : null,
            onSelectAll: rows.isEmpty || _deleting
                ? null
                : () => _selectRows(rows, true),
            onClear: _selected.isEmpty || _deleting
                ? null
                : () => _selectRows(rows, false),
            onDelete: _selected.isEmpty || _deleting
                ? null
                : () => _deleteSelected(widget.store.rows(widget.section.table)
                    .where((row) => _selected.contains(row['id'])).toList()),
          ),
      ],
    );
  }
}
