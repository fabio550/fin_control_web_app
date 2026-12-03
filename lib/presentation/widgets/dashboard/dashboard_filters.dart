import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/analytics_providers.dart';
import '../../../domain/analytics_models.dart';
import '../../../domain/dashboard_filters.dart';
import '../../../domain/dashboard_period.dart';
import 'dashboard_shared.dart';

/// Filtros essenciais (período e regime) e avançados por aba (§4.4).
///
/// As dimensões incompatíveis com a métrica selecionada ficam indisponíveis
/// na matriz de aplicabilidade (`MetricApplicability`) e são explicitadas nos
/// cards que não as utilizam (§4.4).
class DashboardFilters extends ConsumerWidget {
  const DashboardFilters({
    super.key,
    required this.allowedGranularities,
    this.showAdvanced = true,
  });

  /// Granularidades expostas nesta aba (§4.2): trimestre só em Fluxo de Caixa,
  /// Despesas e Dívidas e Cartões.
  final List<TimeGranularity> allowedGranularities;
  final bool showAdvanced;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(dashboardFiltersProvider);
    final notifier = ref.read(dashboardFiltersProvider.notifier);
    final options = ref.watch(filterOptionsProvider).value;
    final now = ref.watch(nowProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _periodControl(context, filters, notifier, now),
            SegmentedButton<AnalyticsRegime>(
              segments: [
                for (final value in AnalyticsRegime.values)
                  ButtonSegment(value: value, label: Text(value.label)),
              ],
              selected: {filters.regime},
              onSelectionChanged: (selection) => notifier.setRegime(selection.first),
            ),
            DropdownButton<TimeGranularity>(
              value: filters.granularity,
              items: [
                for (final value in allowedGranularities)
                  DropdownMenuItem(value: value, child: Text(value.label)),
              ],
              onChanged: (value) {
                if (value != null) notifier.setGranularity(value);
              },
            ),
            DropdownButton<ComparisonMode>(
              value: filters.comparison,
              items: [
                for (final value in ComparisonMode.values)
                  DropdownMenuItem(value: value, child: Text(value.label)),
              ],
              onChanged: (value) {
                if (value != null) notifier.setComparison(value);
              },
            ),
            if (filters.hasFinancialFilters)
              TextButton(
                onPressed: notifier.clearFinancialFilters,
                child: const Text('Limpar filtros'),
              ),
          ],
        ),
        if (showAdvanced) ...[
          const SizedBox(height: 8),
          _AdvancedFilters(filters: filters, options: options, notifier: notifier),
        ],
      ],
    );
  }

  Widget _periodControl(
    BuildContext context,
    DashboardFilterState filters,
    DashboardFilterStateNotifier notifier,
    DateTime now,
  ) {
    final preset = presetForRange(filters.start, filters.end, now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButton<DashboardPeriodPreset>(
          value: preset,
          items: [
            for (final value in DashboardPeriodPreset.values)
              DropdownMenuItem(value: value, child: Text(value.label)),
          ],
          onChanged: (value) {
            if (value == null) return;
            if (value == DashboardPeriodPreset.custom) {
              _pickCustomRange(context, filters, notifier);
              return;
            }
            final range = periodRange(value, now);
            notifier.setPeriod(range.start, range.end);
            if (allowedGranularities.contains(range.granularity)) {
              notifier.setGranularity(range.granularity);
            }
          },
        ),
        Text(
          '${formatDateBR(filters.start)} – ${formatDateBR(filters.end)}',
          style: const TextStyle(fontSize: 12),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  Future<void> _pickCustomRange(
    BuildContext context,
    DashboardFilterState filters,
    DashboardFilterStateNotifier notifier,
  ) async {
    final initial = DateTimeRange(
      start: DateTime.parse(filters.start),
      end: DateTime.parse(filters.end),
    );
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: initial,
    );
    if (range == null) return;
    notifier.setPeriod(_iso(range.start), _iso(range.end));
  }

  String _iso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

class _AdvancedFilters extends StatelessWidget {
  const _AdvancedFilters({
    required this.filters,
    required this.options,
    required this.notifier,
  });

  final DashboardFilterState filters;
  final FilterOptions? options;
  final DashboardFilterStateNotifier notifier;

  @override
  Widget build(BuildContext context) {
    if (options == null) {
      return const Text('Carregando filtros…', style: TextStyle(fontSize: 12));
    }
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('Filtros avançados', style: TextStyle(fontSize: 14)),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        _dimension(
          'Contas',
          [
            for (final account in options!.accounts)
              (account.id.toString(), account.name),
          ],
          filters.accountIds,
          notifier.toggleAccount,
        ),
        _dimension(
          'Cartões',
          [
            for (final card in options!.cards) (card.id.toString(), card.name),
          ],
          filters.cardIds,
          notifier.toggleCard,
        ),
        _dimension(
          'Categorias',
          [
            for (final category in options!.categories)
              (category.id.toString(), category.name),
          ],
          filters.categoryIds,
          notifier.toggleCategory,
        ),
        _dimension(
          'Estabelecimentos',
          [
            for (final c in options!.counterparties) (c.id.toString(), c.name),
          ],
          filters.counterpartyIds,
          notifier.toggleCounterparty,
        ),
        _dimension(
          'Tags',
          [for (final tag in options!.tags) (tag.id.toString(), tag.name)],
          filters.tagIds,
          notifier.toggleTag,
        ),
        _dimension(
          'Tipo de movimentação',
          [
            for (final type in options!.transactionTypes) (type, type),
          ],
          filters.transactionTypes,
          notifier.toggleTransactionType,
        ),
        _dimension(
          'Situação',
          [
            for (final status in options!.transactionStatuses) (status, status),
          ],
          filters.transactionStatuses,
          notifier.toggleTransactionStatus,
        ),
      ],
    );
  }

  Widget _dimension(
    String label,
    List<(String, String)> options,
    List<String> selected,
    ValueChanged<String> onToggle,
  ) {
    if (options.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (id, name) in options)
                FilterChip(
                  label: Text(name, style: const TextStyle(fontSize: 11)),
                  selected: selected.contains(id),
                  onSelected: (_) => onToggle(id),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
