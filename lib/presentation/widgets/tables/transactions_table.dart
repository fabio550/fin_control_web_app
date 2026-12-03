import 'package:flutter/material.dart';

import '../../../application/finance_store.dart';
import '../../../infrastructure/document_api.dart';
import '../../../domain/transaction_period.dart';
import '../../theme/app_icons.dart';
import '../../theme/app_shapes.dart';
import 'paginated_finance_table.dart';
import '../money_input_formatter.dart';
import '../inline_record_cell.dart';
import '../banks/bank_logo.dart';

class TransactionsTable extends StatefulWidget {
  const TransactionsTable({
    super.key,
    required this.rows,
    required this.store,
    required this.onEdit,
    required this.onDelete,
    this.selected = const {},
    this.onSelected,
    this.onSelectAll,
  });
  final List<FinanceRecord> rows;
  final FinanceStore store;
  final ValueChanged<FinanceRecord> onEdit;
  final ValueChanged<FinanceRecord> onDelete;
  final Set<String> selected;
  final void Function(FinanceRecord, bool)? onSelected;
  final void Function(List<FinanceRecord>, bool)? onSelectAll;

  @override
  State<TransactionsTable> createState() => _TransactionsTableState();
}

class _TransactionsTableState extends State<TransactionsTable> {
  Map<String, dynamic> _linkedSheets = {};

  @override
  void initState() {
    super.initState();
    _loadLinkedSheets();
  }

  Future<void> _loadLinkedSheets() async {
    try {
      final data = await payrollRequest('/credits');
      if (mounted)
        setState(() => _linkedSheets = data['links'] as Map<String, dynamic>);
    } on Exception {
      // The transaction editor stays available when the payroll archive is offline.
    }
  }

  String? _error;
  FinanceRecord _draft = {};
  final _amount = TextEditingController();
  final _description = TextEditingController();
  int _sort = 0;
  bool _ascending = false;
  bool _saving = false;

  FinanceRecord? _peer(FinanceRecord row) {
    final group = row['transfer_group_id'] ?? '';
    if (group.isEmpty) return null;
    for (final other in widget.store.rows('transactions')) {
      if (other['id'] != row['id'] && other['transfer_group_id'] == group) {
        return other;
      }
    }
    return null;
  }

  String _kind(FinanceRecord row) => (row['type'] ?? '').startsWith('transfer_')
      ? 'transfer'
      : row['type'] ?? '';
  String _source(FinanceRecord row) => switch (_kind(row)) {
    'income' => row['source_account_id'] ?? '',
    'transfer' when row['type'] == 'transfer_in' =>
      (row['source_account_id'] ?? '').isNotEmpty
          ? row['source_account_id']!
          : _peer(row)?['account_id'] ?? '',
    _ => row['account_id'] ?? '',
  };
  String _destination(FinanceRecord row) => switch (_kind(row)) {
    'expense' => row['counterparty_id'] ?? '',
    'income' => row['account_id'] ?? '',
    _ =>
      row['type'] == 'transfer_in'
          ? row['account_id'] ?? ''
          : (row['destination_account_id'] ?? '').isNotEmpty
          ? row['destination_account_id']!
          : _peer(row)?['account_id'] ?? '',
  };
  String _destinationLabel(FinanceRecord row) => _kind(row) == 'expense'
      ? (row['counterparty_id'] ?? '').isNotEmpty
            ? widget.store.referenceLabel(
                'counterparties',
                row['counterparty_id'],
              )
            : (row['counterparty_name'] ?? '').isNotEmpty
            ? row['counterparty_name']!
            : 'Não informado'
      : widget.store.referenceLabel('accounts', _destination(row));

  List<FinanceRecord> get _rows {
    final rows = widget.rows
        .where(
          (row) =>
              row['type'] != 'transfer_in' ||
              _peer(row)?['type'] != 'transfer_out',
        )
        .toList();
    int compare(FinanceRecord a, FinanceRecord b) => switch (_sort) {
      1 => (int.tryParse(a['amount_cents'] ?? '') ?? 0).compareTo(
        int.tryParse(b['amount_cents'] ?? '') ?? 0,
      ),
      2 =>
        widget.store
            .categoryName(a['category_id'])
            .compareTo(widget.store.categoryName(b['category_id'])),
      3 => (a['status'] ?? 'confirmed').compareTo(b['status'] ?? 'confirmed'),
      _ =>
        (parseTransactionDate(a['date'])?.millisecondsSinceEpoch ??
                -8640000000000000)
            .compareTo(
              parseTransactionDate(b['date'])?.millisecondsSinceEpoch ??
                  -8640000000000000,
            ),
    };
    rows.sort((a, b) => _ascending ? compare(a, b) : -compare(a, b));
    return rows;
  }

  Future<void> _editMovement(FinanceRecord row, {String? kind}) async {
    final path = widget.store.categoryPath(row['category_id']);
    _draft = {
      ...row,
      'kind': _kind(row),
      'source': _source(row),
      'destination': _destination(row),
      'category_root': path.firstOrNull?['id'] ?? '',
      'subcategory': path.length > 1 ? path.last['id']! : '',
      'status': row['status'] ?? 'confirmed',
    };
    _amount.text = formatMoney(row['amount_cents']);
    _description.text = row['description'] ?? '';
    _error = null;
    void change(String field, String value) {
      _draft[field] = value;
      if (field == 'kind') {
        _draft['destination'] = '';
        _draft['category_root'] = '';
      }
      if (field == 'kind' || field == 'category_root')
        _draft['subcategory'] = '';
      _error = null;
    }

    if (kind != null) change('kind', kind);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          final accounts = <String, String>{
            '': 'Selecione',
            for (final account in widget.store.rows('accounts'))
              if (account['is_archived'] != 'true' ||
                  account['id'] == _draft['source'] ||
                  account['id'] == _draft['destination'])
                account['id']!: account['name'] ?? '',
          };
          final merchants = <String, String>{
            '': 'Selecione',
            for (final merchant in widget.store.rows('counterparties'))
              merchant['id']!: merchant['name'] ?? '',
          };
          final draftKind = _draft['kind'];
          final root = _draft['category_root'] ?? '';
          final categories = <String, String>{
            '': 'Sem categoria',
            for (final category in widget.store.rows('categories'))
              if ((category['parent_id'] ?? '').isEmpty &&
                  category['type'] == draftKind)
                category['id']!: category['name'] ?? '',
          };
          final subcategories = <String, String>{
            '': 'Sem subcategoria',
            for (final category in widget.store.rows('categories'))
              if (category['parent_id'] == root && root.isNotEmpty)
                category['id']!: category['name'] ?? '',
          };
          Widget select(
            String field,
            String label,
            Map<String, String> options,
          ) => DropdownMenu<String>(
            key: ValueKey(
              '$field-${_draft[field]}-${Object.hashAll(options.keys)}',
            ),
            label: Text(label),
            expandedInsets: EdgeInsets.zero,
            enableFilter: true,
            requestFocusOnTap: true,
            menuHeight: 240,
            initialSelection: _draft[field],
            dropdownMenuEntries: [
              for (final entry in options.entries)
                DropdownMenuEntry(value: entry.key, label: entry.value),
            ],
            onSelected: (value) {
              if (value != null) refresh(() => change(field, value));
            },
          );
          return PopScope(
            canPop: !_saving,
            child: AlertDialog(
              title: const Text('Editar movimentação'),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      select('kind', 'Tipo', const {
                        'income': 'Receita',
                        'expense': 'Despesa',
                        'transfer': 'Transferência',
                      }),
                      select('source', 'Origem', accounts),
                      select(
                        'destination',
                        'Destino',
                        draftKind == 'expense' ? merchants : accounts,
                      ),
                      if (draftKind != 'transfer') ...[
                        select('category_root', 'Categoria', categories),
                        select('subcategory', 'Subcategoria', subcategories),
                      ],
                      OutlinedButton(
                        onPressed: () async {
                          await _pickDate();
                          if (context.mounted) refresh(() {});
                        },
                        child: Text('Data · ${_date(_draft['date'])}'),
                      ),
                      TextField(
                        controller: _amount,
                        decoration: const InputDecoration(labelText: 'Valor'),
                        inputFormatters: [
                          const MoneyInputFormatter(includeSymbol: true),
                        ],
                      ),
                      select('status', 'Situação', const {
                        'confirmed': 'Confirmada',
                        'pending': 'Pendente',
                      }),
                      TextField(
                        controller: _description,
                        decoration: const InputDecoration(
                          labelText: 'Observação',
                        ),
                      ),
                      if (_error != null)
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: _saving ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: _saving
                      ? null
                      : () async {
                          final saving = _save(row);
                          refresh(() {});
                          await saving;
                          if (!context.mounted) return;
                          if (_error == null) {
                            Navigator.pop(context);
                          } else {
                            refresh(() {});
                          }
                        },
                  child: const Text('Salvar'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _save(FinanceRecord row) async {
    if (_saving) return;
    _error = null;
    final kind = _draft['kind'] ?? '';
    final source = _draft['source'] ?? '';
    final destination = _draft['destination'] ?? '';
    final cents = parseMoney(_amount.text);
    final category = (_draft['subcategory'] ?? '').isNotEmpty
        ? _draft['subcategory']!
        : _draft['category_root'] ?? '';
    String? error;
    if (parseTransactionDate(_draft['date']) == null) {
      error = 'Informe uma data válida.';
    } else if (widget.store.recordById('accounts', source) == null) {
      error = 'Selecione uma conta de origem.';
    } else if (kind == 'expense' &&
        widget.store.recordById('counterparties', destination) == null) {
      error = 'Selecione um estabelecimento de destino.';
    } else if (kind != 'expense' &&
        widget.store.recordById('accounts', destination) == null) {
      error = 'Selecione uma conta de destino.';
    } else if (kind == 'transfer' && source == destination) {
      error = 'Origem e destino devem ser diferentes.';
    } else if ((row['invoice_id'] ?? '').isNotEmpty &&
        (kind != 'expense' || source != row['account_id'])) {
      error =
          'Atualize o vínculo com a fatura antes de alterar a conta ou o tipo.';
    } else if (cents == null || cents <= 0) {
      error = 'Informe um valor válido maior que zero.';
    } else if (_description.text.trim().isEmpty) {
      error = 'Informe uma observação.';
    } else if (kind != 'transfer' &&
        category.isNotEmpty &&
        widget.store.recordById('categories', category)?['type'] != kind) {
      error = 'A categoria não corresponde ao tipo.';
    } else if (kind != _kind(row) &&
        [
          'invoice_id',
          'recurring_id',
          'purchase_group_id',
        ].any((key) => (row[key] ?? '').isNotEmpty)) {
      error = 'Esta movimentação possui vínculos financeiros. Atualize-os antes de mudar o tipo.';
    }
    if (error != null) {
      _error = error;
      return;
    }
    setState(() => _saving = true);
    final peer = _peer(row);
    final before = Map<String, String>.of(row);
    final peerBefore = peer == null ? null : Map<String, String>.of(peer);
    String? createdPeerId;
    try {
      final common = <String, String>{
        'date': _draft['date']!,
        'description': _description.text.trim(),
        'amount_cents': '$cents',
        'status': _draft['status'] ?? 'confirmed',
        'category_id': kind == 'transfer' ? '' : category,
      };
      if (kind == 'transfer') {
        final group = row['transfer_group_id']?.isNotEmpty == true
            ? row['transfer_group_id']!
            : 'manual-${row['id']}';
        widget.store.save('transactions', {
          ...common,
          'type': 'transfer_out',
          'account_id': source,
          'source_account_id': '',
          'destination_account_id': destination,
          'counterparty_id': '',
          'counterparty_name': '',
          'transfer_group_id': group,
        }, id: row['id']);
        final savedPeer = widget.store.save('transactions', {
          ...common,
          'type': 'transfer_in',
          'account_id': destination,
          'source_account_id': source,
          'destination_account_id': '',
          'counterparty_id': '',
          'counterparty_name': '',
          'transfer_group_id': group,
          'user_id': row['user_id'] ?? '',
        }, id: peer?['id']);
        if (peer == null) createdPeerId = savedPeer['id'];
      } else {
        widget.store.save('transactions', {
          ...common,
          'type': kind,
          'account_id': kind == 'income' ? destination : source,
          'source_account_id': kind == 'income' ? source : '',
          'destination_account_id': '',
          'counterparty_id': kind == 'expense' ? destination : '',
          'counterparty_name': kind == 'expense'
              ? widget.store.referenceLabel('counterparties', destination)
              : '',
          'transfer_group_id': '',
        }, id: row['id']);
        if (peer != null) {
          widget.store.save('transactions', {
            'transfer_group_id': '',
          }, id: peer['id']);
          final deleteError = widget.store.delete('transactions', peer['id']!);
          if (deleteError != null) throw FormatException(deleteError);
        }
      }
      if (!await widget.store.flush()) {
        throw FormatException(
          widget.store.persistenceError ?? 'Falha ao gravar no banco local.',
        );
      }
    } catch (failure) {
      widget.store.save('transactions', {
        ...before,
        'deleted_at': '',
      }, id: row['id']);
      if (peerBefore != null) {
        widget.store.save('transactions', {
          ...peerBefore,
          'deleted_at': '',
        }, id: peerBefore['id']);
      }
      if (createdPeerId != null) {
        widget.store.save('transactions', {
          'transfer_group_id': '',
        }, id: createdPeerId);
        widget.store.delete('transactions', createdPeerId);
      }
      if (mounted) {
        _error = failure is FormatException
            ? failure.message.toString()
            : 'Falha ao salvar a movimentação.';
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _individualCell(FinanceRecord row, int column, Widget child) {
    final kind = _kind(row);
    if (column == 5) {
      return PopupMenuButton<String>(
        initialValue: kind,
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'income', child: Text('Receita')),
          PopupMenuItem(value: 'expense', child: Text('Despesa')),
          PopupMenuItem(value: 'transfer', child: Text('Transferência')),
        ],
        onSelected: (value) {
          if (value == kind) return;
          _editMovement(row, kind: value);
        },
        child: child,
      );
    }
    if (column >= 9 || (kind == 'transfer' && (column == 3 || column == 4)))
      return child;
    final field = switch (column) {
      0 => 'date',
      1 =>
        kind == 'income' || row['type'] == 'transfer_in'
            ? 'source_account_id'
            : 'account_id',
      2 =>
        kind == 'expense'
            ? 'counterparty_id'
            : row['type'] == 'transfer_out'
            ? 'destination_account_id'
            : 'account_id',
      3 || 4 => 'category_id',
      6 => 'amount_cents',
      7 => 'status',
      _ => 'description',
    };
    final editor = InlineRecordCell(
      store: widget.store,
      table: 'transactions',
      record: {
        ...row,
        if (column == 1) field: _source(row),
        if (column == 2) field: _destination(row),
      },
      field: field,
      categoryPart: column == 3
          ? 'category'
          : column == 4
          ? 'subcategory'
          : null,
      child: column == 8 ? Text(row['description'] ?? '') : child,
      onSave: (patch) async {
        final store = widget.store;
        if (field == 'account_id' && (row['invoice_id'] ?? '').isNotEmpty) {
          throw const FormatException(
            'Atualize o vínculo com a fatura antes de alterar a conta.',
          );
        }
        final peer = _peer(row);
        if (kind == 'transfer' && (column == 1 || column == 2)) {
          final value = patch[field]!;
          if (value.isEmpty ||
              value == (column == 1 ? _destination(row) : _source(row))) {
            throw const FormatException(
              'Selecione contas diferentes para origem e destino.',
            );
          }
          if (peer != null) {
            final peerField = field != 'account_id'
                ? 'account_id'
                : column == 1
                ? 'source_account_id'
                : 'destination_account_id';
            store.save('transactions', {peerField: value}, id: peer['id']);
          }
        } else if (peer != null && kind == 'transfer') {
          store.save('transactions', patch, id: peer['id']);
        }
        if (field == 'counterparty_id') {
          patch['counterparty_name'] =
              store.recordById('counterparties', patch[field])?['name'] ?? '';
        }
        store.save('transactions', patch, id: row['id']);
        if (!await store.flush())
          throw const FormatException('Falha ao gravar no banco local.');
      },
    );
    final sheet = _linkedSheets[row['id']];
    if (column == 8 && sheet is int) {
      return Row(
        children: [
          Expanded(child: editor),
          IconButton(
            tooltip: 'Ver folha',
            onPressed: () => openPayrollPdf(sheet),
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      );
    }
    return editor;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: parseTransactionDate(_draft['date']) ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (mounted && picked != null)
      _draft['date'] = picked.toIso8601String().substring(0, 10);
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    super.dispose();
  }

  String _date(String? value) {
    final date = parseTransactionDate(value);
    if (date == null) return 'Não informada';
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${(date.year % 100).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final scheme = Theme.of(context).colorScheme;
    void sort(int column, bool ascending) => setState(() {
      _sort = column;
      _ascending = ascending;
    });
    final text = Theme.of(context).textTheme;
    final incomeColor = scheme.brightness == Brightness.light
        ? Colors.green.shade800
        : Colors.green.shade200;
    final pendingColor = scheme.brightness == Brightness.light
        ? Colors.amber.shade900
        : Colors.amber.shade200;
    Widget label(String value) => Tooltip(
      message: value,
      child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
    Widget accountLabel(String accountId) {
      final account = widget.store.recordById('accounts', accountId);
      final logo = accountBankLogo(account);
      return BankNameLabel(
        name: widget.store.referenceLabel('accounts', accountId),
        asset: logo.asset,
        url: logo.url,
        size: (account?['type'] ?? '') == 'payroll' ? 36 : 20,
      );
    }
    return DataTableTheme(
      data: DataTableTheme.of(context).copyWith(
        dataTextStyle: text.bodySmall?.copyWith(color: scheme.onSurface),
        headingTextStyle: text.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: PaginatedFinanceTable(
          compactGrid: true,
          rowCount: rows.length,
          itemLabel: 'movimentações no período',
          emptyLabel: '0 movimentações no período',
          emptyIcon: PhosphorIconsDuotone.arrowsLeftRight,
          emptyMessage: 'Nenhum lançamento neste período.',
          resetKey: Object.hashAll(rows.map((row) => row['id'])),
          onSelectAll: (start, end, selected) =>
              widget.onSelectAll?.call(rows.sublist(start, end), selected),
          sortColumnIndex: switch (_sort) {
            1 => 6,
            2 => 3,
            3 => 7,
            _ => 0,
          },
          sortAscending: _ascending,
          columns: [
            DataColumn(label: const Text('Data'), onSort: (_, v) => sort(0, v)),
            const DataColumn(label: Text('Origem')),
            const DataColumn(label: Text('Destino')),
            DataColumn(
              label: const Text('Categoria'),
              onSort: (_, v) => sort(2, v),
            ),
            const DataColumn(label: Text('Subcategoria')),
            const DataColumn(label: Text('Tipo')),
            DataColumn(
              label: const Text('Valor'),
              numeric: true,
              onSort: (_, v) => sort(1, v),
            ),
            DataColumn(
              label: const Text('Situação'),
              onSort: (_, v) => sort(3, v),
            ),
            const DataColumn(label: Text('Observação')),
            const DataColumn(
              label: Tooltip(
                message: 'Editar',
                child: PhosphorIcon(
                  PhosphorIconsRegular.pencilSimple,
                  size: 18,
                ),
              ),
            ),
          ],
          cellBuilder: (index, column, child) =>
              _individualCell(rows[index], column, child),
          rowBuilder: (index) {
            final row = rows[index];
            final kind = _kind(row);
            final category = row['category_id'];
            final status = row['status'];
            final color = kind == 'income'
                ? incomeColor
                : kind == 'expense'
                ? scheme.error
                : scheme.onSurface;
            return DataRow(
              key: ValueKey(row['id']),
              selected: widget.selected.contains(row['id']),
              onSelectChanged: widget.onSelected == null
                  ? null
                  : (value) => widget.onSelected!(row, value ?? false),
              cells: [
                DataCell(Text(_date(row['date']))),
                DataCell(accountLabel(_source(row))),
                DataCell(
                  _kind(row) == 'expense'
                      ? label(_destinationLabel(row))
                      : accountLabel(_destination(row)),
                ),
                DataCell(label(widget.store.categoryName(category))),
                DataCell(label(widget.store.subcategoryName(category))),
                DataCell(
                  Tooltip(
                    message: switch (kind) {
                      'income' => 'Receita',
                      'expense' => 'Despesa',
                      _ => 'Transferência',
                    },
                    child: PhosphorIcon(
                      switch (kind) {
                        'income' => PhosphorIconsRegular.arrowUp,
                        'expense' => PhosphorIconsRegular.arrowDown,
                        _ => PhosphorIconsRegular.arrowsLeftRight,
                      },
                      size: 18,
                      color: kind == 'transfer' ? scheme.primary : color,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    formatMoney(row['amount_cents']),
                    softWrap: false,
                    maxLines: 1,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                DataCell(
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: appBorderRadius,
                      color: (status == 'pending' ? pendingColor : incomeColor)
                          .withValues(alpha: .09),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        status == 'pending' ? 'Pendente' : 'Confirmada',
                        maxLines: 1,
                        style: text.labelSmall?.copyWith(
                          color: status == 'pending'
                              ? pendingColor
                              : incomeColor,
                        ),
                      ),
                    ),
                  ),
                ),
                DataCell(
                  SizedBox(
                    width: 180,
                    child: _linkedSheets.containsKey(row['id'])
                        ? TextButton(
                            onPressed: () =>
                                openPayrollPdf(_linkedSheets[row['id']] as int),
                            child: Text(
                              "${row['description'] ?? ''} · Ver folha",
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : label(row['description'] ?? ''),
                  ),
                ),
                DataCell(
                  IconButton(
                    tooltip: 'Editar',
                    onPressed: () => _editMovement(row),
                    icon: const PhosphorIcon(
                      PhosphorIconsRegular.pencilSimple,
                      size: 18,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
