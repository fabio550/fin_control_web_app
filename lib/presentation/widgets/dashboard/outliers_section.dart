import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../application/finance_store.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/money.dart';
import 'chart_empty_state.dart';
import 'dashboard_shared.dart';
import 'financial_chart_card.dart';

/// §19.1 — Despesas atípicas detectadas automaticamente, com override manual.
///
/// A marcação é estatística (z-score modificado por MAD) e não altera os
/// totais canônicos; o usuário pode sobrepor a marcação por transação. O
/// override é persistido via `FinanceStore` (PUT `/finance/state`).
class OutliersSection extends ConsumerStatefulWidget {
  const OutliersSection({super.key, this.store});

  final FinanceStore? store;

  @override
  ConsumerState<OutliersSection> createState() => _OutliersSectionState();
}

class _OutliersSectionState extends ConsumerState<OutliersSection> {
  static const _overrideLabels = <String, String>{
    'auto': 'Automático',
    'true': 'Atípica (manual)',
    'false': 'Não atípica (manual)',
  };

  /// IDs de itens com salvamento em andamento (feedback de atualização).
  final Set<String> _saving = {};

  String _overrideKey(OutlierTransaction item) {
    if (item.isAtypicalOverride == null) return 'auto';
    return item.isAtypicalOverride! ? 'true' : 'false';
  }

  Future<void> _setOverride(OutlierTransaction item, String value) async {
    final current = widget.store;
    if (current == null) return;
    setState(() => _saving.add('${item.id}'));
    try {
      // `''` limpa o override (volta ao automático), pois o contrato de escrita
      // trata valor vazio como ausência de campo (§0.3/§19.1).
      final persisted = value == 'auto' ? '' : value;
      current.save('transactions', {'is_atypical_override': persisted},
          id: '${item.id}');
      await current.flush();
      ref.read(analyticsDataRevisionProvider.notifier).bump();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível salvar o override da despesa.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving.remove('${item.id}'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(flowQueryProvider);
    final outliers = ref.watch(outliersProvider(query));
    return FinancialChartCard(
      title: 'Despesas atípicas',
      description: 'Detecção estatística por categoria (override opcional)',
      height: 320,
      child: outliers.when(
        data: (data) => data.isEmpty
            ? const ChartEmptyState(
                title: 'Sem despesas atípicas',
                message: 'Nenhuma despesa destoante no período selecionado.',
              )
            : _list(context, data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const ChartEmptyState(
          title: 'Erro ao carregar',
          message: 'Não foi possível consultar as despesas atípicas.',
          icon: Icons.error_outline,
        ),
      ),
    );
  }

  Widget _list(BuildContext context, List<OutlierTransaction> data) {
    return ListView.separated(
      itemCount: data.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = data[index];
        final saving = _saving.contains('${item.id}');
        return ListTile(
          dense: true,
          title: Text(
            item.description.isEmpty ? '(sem descrição)' : item.description,
            style: const TextStyle(fontSize: 13),
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              formatDateBR(item.date),
              item.categoryName,
              if (item.accountName.isNotEmpty) item.accountName,
            ].join(' · '),
            style: const TextStyle(fontSize: 11),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatMoney('${item.amountCents}'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: expenseColor,
                  fontFeatures: moneyFontFeatures,
                ),
              ),
              const SizedBox(width: 8),
              if (saving)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (widget.store != null)
                _overrideMenu(context, item)
              else
                _overrideBadge(item),
            ],
          ),
        );
      },
    );
  }

  Widget _overrideBadge(OutlierTransaction item) {
    return Text(
      _overrideLabels[_overrideKey(item)] ?? 'Automático',
      style: const TextStyle(fontSize: 11, color: neutralColor),
    );
  }

  Widget _overrideMenu(BuildContext context, OutlierTransaction item) {
    final current = _overrideKey(item);
    return PopupMenuButton<String>(
      tooltip: 'Override de atipicidade',
      icon: const Icon(Icons.tune, size: 18),
      initialValue: current,
      onSelected: (value) => _setOverride(item, value),
      itemBuilder: (context) => [
        for (final entry in _overrideLabels.entries)
          PopupMenuItem<String>(
            value: entry.key,
            child: Row(
              children: [
                if (entry.key == current)
                  const Icon(Icons.check, size: 16)
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 8),
                Text(entry.value, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
      ],
    );
  }
}
