import 'package:flutter/material.dart';

import '../../application/document_extraction.dart';
import '../../application/finance_store.dart';
import '../../infrastructure/document_api.dart';
import '../../infrastructure/import_file.dart';
import '../../infrastructure/preferences_store.dart';
import '../widgets/tables/payroll_statement.dart';

typedef _Row = Map<String, dynamic>;
List<_Row> _rows(dynamic value) => (value as List).cast<_Row>();
String _money(dynamic value) => formatMoney(value.toString());
String _month(String value) => value.split('-').reversed.join('/');
String _date(String value) => value.split('-').reversed.join('/');

/// Capitaliza apenas a primeira letra, mantendo o restante em minúsculas
/// (ex.: "FOLHA NORMAL" → "Folha normal").
String _capitalize(String value) {
  final text = value.trim().toLowerCase();
  if (text.isEmpty) return text;
  return text.substring(0, 1).toUpperCase() + text.substring(1);
}

String _amounts(_Row s) =>
    "Vencimentos ${_money(s['gross'])}   ·   Descontos ${_money(s['discounts'])}   ·   Líquido ${_money(s['net'])}";

class PayrollPage extends StatefulWidget {
  const PayrollPage({super.key, required this.store, this.onBack});
  final FinanceStore store;
  final VoidCallback? onBack;
  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends State<PayrollPage> {
  List<_Row> history = [];
  _Row? preview;
  SelectedImportFile? file;
  bool busy = true;
  bool includeStatement = false;
  String? error;
  String account = '', period = '', grouping = 'folhas', query = '';
  int? decision;
  static const _accountPreferenceKey = 'fin_control.payroll.account_id';

  @override
  void initState() {
    super.initState();
    run(load);
  }

  Future<void> load() async {
    final result = await payrollRequest('');
    if (mounted) history = _rows(result['sheets']);
  }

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
    final parsed = await payrollRequest('/preview', file: picked);
    if (!mounted) return;
    file = picked;
    preview = parsed;
    decision = null;
    account = '';
    for (final item in _rows(parsed['items'])) {
      if (widget.store.recordById('categories', item['category_id']) == null) {
        item['category_id'] = '';
      }
    }
  }

  Future<void> confirm() async {
    final sheet = preview!;
    final res = await payrollRequest(
      '/confirm',
      file: file,
      review: {
        'account_id': account,
        'seen': [for (final row in _rows(sheet['existing'])) row['id']],
        'replace': decision == 0 ? null : decision,
        'items': [
          for (final i in _rows(sheet['items']))
            {
              for (final k in ['alias', 'category_id', 'loan_id'])
                k: i[k] ?? '',
            },
        ],
      },
    );
    if (!mounted) return;
    preview = null;
    file = null;
    period = sheet['month'];
    grouping = 'folhas';
    query = '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['duplicate'] == true
              ? 'O PDF já estava no histórico.'
              : 'Folha confirmada e PDF arquivado.',
        ),
      ),
    );
    await load();
  }

  Map<String, String> get accounts => {
    for (final a in widget.store.rows('accounts'))
      if (a['type'] != 'credit_card') a['id']!: a['name'] ?? 'Conta',
  };

  Widget select(
    String label,
    String value,
    Map<String, String> options,
    ValueChanged<String> changed,
  ) {
    return DropdownButtonFormField<String>(
      key: ValueKey((label, value)),
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final e in options.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) changed(v);
      },
    );
  }

  Future<void> classify(_Row item, _Row sheet, bool editing) async {
    var alias = (item['alias'] ?? '') as String;
    var category = (item['category_id'] ?? '') as String;
    var loan = (item['loan_id'] ?? '') as String;
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("${item['code']} · ${item['label']}"),
        content: SizedBox(
          width: 450,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: alias,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'Nome de exibição',
                  ),
                  onChanged: (v) => alias = v.trim(),
                ),
                select('Categoria', category, {
                  '': 'Sem categoria',
                  for (final c in widget.store.rows('categories'))
                    if (c['type'] == item['side'])
                      c['id']!: widget.store.categoryLabel(c['id']),
                }, (v) => category = v),
                if (item['side'] == 'expense') ...[
                  const SizedBox(height: 12),
                  select('Empréstimo associado', loan, {
                    '': 'Sem contrato',
                    for (final l in widget.store.rows('loan_contracts'))
                      l['id']!: l['name'] ?? 'Contrato',
                  }, (v) => loan = v),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    if (!mounted || result != true) return;
    final changes = {'alias': alias, 'category_id': category, 'loan_id': loan};
    if (editing) {
      setState(() => item.addAll(changes));
    } else {
      await run(() async {
        await payrollRequest(
          "/${sheet['id']}/items/${item['position']}",
          update: {...changes, 'version': sheet['version']},
        );
        await load();
      });
    }
  }

  Future<void> chooseDepositAccount(_Row s) async {
    final preferences = LocalPreferencesStore();
    final last = await preferences.read(_accountPreferenceKey);
    if (!mounted) return;
    final current = s['account_id'] as String;
    var acct = accounts.containsKey(current)
        ? current
        : accounts.containsKey(last)
        ? last!
        : '';
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Conta do depósito'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${_capitalize(s['employer'] as String)} · ${_capitalize(s['kind'] as String)}",
                ),
                const SizedBox(height: 4),
                Text(
                  "Pagamento ${_date(s['pay_date'])} · ${_money(s['net'])}",
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                select(
                  'Banco de recebimento',
                  acct,
                  {'': 'A definir', ...accounts},
                  (v) => update(() => acct = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: acct.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Lançar depósito'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || result != true) return;
    await run(() async {
      await preferences.write(_accountPreferenceKey, acct);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final payDate = DateTime.tryParse(s['pay_date'] as String);
      final future = payDate != null && payDate.isAfter(today);
      final creditId = s['credit_id'] as String?;
      final movement = <String, String>{
        'type': 'income',
        'account_id': acct,
        'date': s['pay_date'] as String,
        'amount_cents': '${s['net']}',
        'status': future ? 'pending' : 'confirmed',
        'description': 'Salário · ${_capitalize(s['employer'] as String)}',
        'counterparty_name': _capitalize(s['employer'] as String),
        'category_id': widget.store.defaultCategoryId('salary.main') ?? '',
        'source_origin': 'payroll',
      };
      final saved = widget.store.save('transactions', movement, id: creditId);
      if (!await widget.store.flush()) {
        throw FormatException(
          widget.store.persistenceError ?? 'Falha ao gravar no banco local.',
        );
      }
      try {
        await payrollRequest(
          "/${s['id']}/credit",
          update: {
            'account_id': acct,
            'credit_id': saved['id']!,
            'version': s['version'],
          },
        );
      } catch (_) {
        if (creditId == null) {
          widget.store.delete('transactions', saved['id']!);
          await widget.store.flush();
        }
        rethrow;
      }
      await load();
    });
  }

  String depositLabel(String creditId) {
    final tx = widget.store.recordById('transactions', creditId);
    final status = (tx?['status'] ?? '') == 'pending'
        ? 'Prevista'
        : 'Confirmada';
    return "Depósito #$creditId · $status";
  }

  Widget statement(_Row sheet, {bool editing = false}) => PayrollStatement(
    sheet: sheet,
    store: widget.store,
    onEdit: !busy && sheet['replaced_by'] == null
        ? (item) => classify(item, sheet, editing)
        : null,
  );

  Widget review(_Row s) {
    final matches = _rows(s['existing']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(file!.name, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 14),
        select('Conta de recebimento', account, {
          '': 'Definir no depósito',
          ...accounts,
        }, (v) => setState(() => account = v)),
        if (matches.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            'Já existem folhas para este vínculo, tipo e competência. Compare os originais antes de confirmar.',
          ),
          for (final old in matches)
            ListTile(
              title: Text("Folha #${old['id']} · ${_date(old['pay_date'])}"),
              subtitle: Text(_amounts(old)),
              trailing: TextButton(
                onPressed: () => openPayrollPdf(old['id']),
                child: const Text('Ver PDF'),
              ),
            ),
          select('Destino da nova folha', decision?.toString() ?? '', {
            '': 'Escolha uma opção',
            '0': 'Registrar como pagamento adicional',
            for (final old in matches)
              "${old['id']}": "Retificar a folha #${old['id']}",
          }, (v) => setState(() => decision = int.tryParse(v))),
        ],
        const SizedBox(height: 18),
        const Text(
          'Selecione uma rubrica para ajustar o nome, a categoria ou o empréstimo.',
        ),
        const SizedBox(height: 10),
        statement(s, editing: true),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: busy || (matches.isNotEmpty && decision == null)
                  ? null
                  : () => run(confirm),
              child: const Text('Confirmar folha'),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      preview = null;
                      file = null;
                      error = null;
                    }),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ],
    );
  }

  Widget sheetTile(_Row s) {
    final credit = s['credit_id'] as String?;
    final replaced = s['replaced_by'] != null
        ? "Retificada pela folha #${s['replaced_by']}"
        : null;
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      margin: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        key: PageStorageKey('payroll-${s['id']}'),
        shape: const Border(),
        collapsedShape: const Border(),
        title: Text(
          "${_month(s['month'])} · ${_date(s['pay_date'])} · ${_money(s['net'])}",
          style: Theme.of(context).textTheme.titleSmall,
        ),
        subtitle: Text(
          "${_capitalize(s['employer'] as String)} · ${_capitalize(s['kind'] as String)}",
          style: Theme.of(context).textTheme.bodySmall,
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "#${s['id']} · ${s['filename']}",
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (replaced != null)
            Text(replaced, style: Theme.of(context).textTheme.bodySmall),
          if (credit != null)
            Text(
              depositLabel(credit),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          Wrap(
            spacing: 12,
            children: [
              TextButton.icon(
                onPressed: () => openPayrollPdf(s['id']),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Abrir PDF original'),
              ),
              if (s['replaced_by'] == null)
                TextButton(
                  onPressed: () => chooseDepositAccount(s),
                  child: Text(
                    credit == null
                        ? 'Definir conta do depósito'
                        : 'Alterar conta do depósito',
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          statement(s),
        ],
      ),
    );
  }

  Widget totals(List<_Row> sheets) {
    final groups = <(String, String), int>{};
    final names = <(String, String), String>{};
    void add(String side, String id, String label, int amount) {
      final key = (side, id);
      names.putIfAbsent(key, () => label);
      groups.update(key, (v) => v + amount, ifAbsent: () => amount);
    }

    for (final s in sheets.where((s) => s['replaced_by'] == null)) {
      for (final i in _rows(s['items'])) {
        final category = i['category_id'] as String;
        if (grouping == 'categorias') {
          add(
            i['side'],
            category,
            category.isEmpty
                ? 'Sem categoria'
                : widget.store.categoryLabel(category),
            i['amount'],
          );
        } else {
          final id = "${s['employer']} · ${i['code']}";
          add(
            i['side'],
            id,
            "$id · ${i['alias'] == '' ? i['label'] : i['alias']}",
            i['amount'],
          );
        }
      }
    }
    if (grouping == 'categorias' && includeStatement) {
      final linked = {
        for (final s in history)
          if (s['replaced_by'] == null && s['credit_valid'] == true)
            s['credit_id'],
      };
      for (final t in widget.store.rows('transactions')) {
        final side = t['type'];
        if ((side != 'income' && side != 'expense') ||
            (t['status'] ?? 'confirmed') != 'confirmed' ||
            linked.contains(t['id']) ||
            !(t['date'] ?? '').startsWith(period)) {
          continue;
        }
        final category = t['category_id'] ?? '';
        add(
          side!,
          category,
          category.isEmpty
              ? 'Sem categoria'
              : widget.store.categoryLabel(category),
          int.parse(t['amount_cents']!),
        );
      }
    }
    final keys =
        groups.keys
            .where((k) => names[k]!.toLowerCase().contains(query.toLowerCase()))
            .toList()
          ..sort((a, b) => names[a]!.compareTo(names[b]!));
    return Column(
      children: [
        for (final side in ['income', 'expense'])
          if (keys.any((k) => k.$1 == side))
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(side == 'income' ? 'Receitas' : 'Despesas'),
                    trailing: Text(
                      _money(
                        keys
                            .where((k) => k.$1 == side)
                            .fold<int>(0, (sum, k) => sum + groups[k]!),
                      ),
                    ),
                  ),
                  for (final k in keys.where((k) => k.$1 == side))
                    ListTile(
                      title: Text(names[k]!),
                      trailing: Text(_money(groups[k])),
                    ),
                ],
              ),
            ),
        if (keys.isEmpty) const Text('Nenhuma rubrica para este filtro.'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final months = history.map((s) => s['month'] as String).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final periods = {
      '': 'Todo o histórico',
      for (final y in months.map((m) => m.substring(0, 4)).toSet())
        y: 'Ano de $y',
      for (final m in months) m: _month(m),
    };
    final visible = history
        .where((s) => (s['month'] as String).startsWith(period))
        .toList();
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (widget.onBack != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : widget.onBack,
              child: const Text('Voltar à importação'),
            ),
          ),
        Text(
          'Folhas de pagamento',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (preview != null)
          review(preview!)
        else ...[
          Wrap(
            spacing: 12,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : () => run(selectFile),
                icon: const Icon(Icons.upload_file),
                label: const Text('Importar'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (history.isEmpty && !busy && error == null)
            const Text('Nenhuma folha importada.'),
          if (history.isNotEmpty) ...[
            select(
              'Competência',
              period,
              periods,
              (v) => setState(() => period = v),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children:[...visible.map(sheetTile)],
              
              // [
              //   for (final e in {
              //     'folhas': 'Demonstrativos',
              //     'rubricas': 'Por rubrica',
              //     'categorias': 'Por categoria',
              //   }.entries)
              //     ChoiceChip(
              //       label: Text(e.value),
              //       selected: grouping == e.key,
              //       onSelected: (_) => setState(() {
              //         grouping = e.key;
              //         query = '';
              //       }),
              //     ),
              // ],
            ),
            // if (grouping == 'folhas')
            // else ...[
            //   TextField(
            //     key: ValueKey(grouping),
            //     decoration: const InputDecoration(
            //       labelText: 'Filtrar resultados',
            //     ),
            //     onChanged: (v) => setState(() => query = v),
            //   ),
            //   if (grouping == 'categorias')
            //     CheckboxListTile(
            //       title: const Text('Incluir receitas e despesas do extrato'),
            //       subtitle: const Text(
            //         'Créditos conciliados já estão representados pelas rubricas da folha.',
            //       ),
            //       value: includeStatement,
            //       onChanged: (v) =>
            //           setState(() => includeStatement = v == true),
            //     ),
            //   totals(visible),
            // ],
          ],
        ],
      ],
    );
  }
}
