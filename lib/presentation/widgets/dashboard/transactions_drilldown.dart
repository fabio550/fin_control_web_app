import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import '../../../infrastructure/file_export.dart';
import 'chart_empty_state.dart';
import 'dashboard_shared.dart';

/// Diálogo de drill-down até os lançamentos que compõem um agregado (§11.1).
class TransactionsDrilldown extends ConsumerStatefulWidget {
  const TransactionsDrilldown({
    super.key,
    required this.title,
    required this.start,
    required this.end,
    this.categoryId,
  });

  final String title;
  final String start;
  final String end;
  final String? categoryId;

  static Future<void> open(
    BuildContext context, {
    required String title,
    required String start,
    required String end,
    String? categoryId,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => TransactionsDrilldown(
        title: title,
        start: start,
        end: end,
        categoryId: categoryId,
      ),
    );
  }

  @override
  ConsumerState<TransactionsDrilldown> createState() =>
      _TransactionsDrilldownState();
}

class _TransactionsDrilldownState extends ConsumerState<TransactionsDrilldown> {
  late Future<List<TransactionRow>> _future;
  final _boundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<TransactionRow>> _load() {
    final repo = ref.read(analyticsRepositoryProvider);
    final query = ref.read(flowQueryProvider);
    return repo.transactions(
      start: widget.start,
      end: widget.end,
      categoryId: widget.categoryId,
      accountIds: query.accountIds,
      counterpartyIds: query.counterpartyIds,
      tagIds: query.tagIds,
      transactionTypes: query.transactionTypes,
      transactionStatuses: query.transactionStatuses,
    );
  }

  Future<void> _export(String format) async {
    final repo = ref.read(analyticsRepositoryProvider);
    final query = ref.read(flowQueryProvider);
    if (format == 'png') {
      final bytes = await captureWidgetPng(_boundaryKey);
      if (!mounted) return;
      downloadBytes('transacoes.png', bytes, 'image/png');
      return;
    }
    final bytes = await repo.exportTransactionsFile(
      start: widget.start,
      end: widget.end,
      format: format,
      accountIds: query.accountIds,
      categoryIds: widget.categoryId == null
          ? const []
          : [widget.categoryId!],
      counterpartyIds: query.counterpartyIds,
      tagIds: query.tagIds,
      transactionTypes: query.transactionTypes,
      transactionStatuses: query.transactionStatuses,
    );
    if (!mounted) return;
    final mime = format == 'xlsx'
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        : 'application/pdf';
    downloadBytes('transacoes.$format', bytes, mime);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(widget.title)),
          PopupMenuButton<String>(
            tooltip: 'Exportar',
            icon: const Icon(Icons.download),
            onSelected: _export,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'pdf',
                child: Text('Exportar PDF', style: TextStyle(fontSize: 13)),
              ),
              PopupMenuItem(
                value: 'xlsx',
                child: Text('Exportar XLSX', style: TextStyle(fontSize: 13)),
              ),
              PopupMenuItem(
                value: 'png',
                child: Text('Exportar imagem (PNG)',
                    style: TextStyle(fontSize: 13)),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 640,
        height: 420,
        child: FutureBuilder<List<TransactionRow>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return const ChartEmptyState(
                title: 'Erro ao carregar',
                message: 'Não foi possível consultar os lançamentos.',
                icon: Icons.error_outline,
              );
            }
            final rows = snapshot.data ?? const <TransactionRow>[];
            if (rows.isEmpty) {
              return const ChartEmptyState(
                title: 'Sem lançamentos',
                message: 'Nenhuma transação realizada neste recorte.',
              );
            }
            return RepaintBoundary(
              key: _boundaryKey,
              child: ListView.separated(
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = rows[index];
                  final isIncome = row.type == 'income';
                  return ListTile(
                    dense: true,
                    title: Text(
                      row.description.isEmpty
                          ? '(sem descrição)'
                          : row.description,
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      [
                        formatDateBR(row.date),
                        row.categoryName,
                        if (row.counterpartyName.isNotEmpty)
                          row.counterpartyName,
                        if (row.sourceOrigin != 'manual')
                          'origem: ${row.sourceOrigin}',
                      ].join(' · '),
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: Text(
                      '${isIncome ? '+' : '-'}${formatMoney('${row.amountCents}')}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isIncome ? incomeColor : expenseColor,
                        fontFeatures: moneyFontFeatures,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
