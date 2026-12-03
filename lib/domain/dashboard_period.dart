/// Períodos pré-definidos do dashboard (§4.1) e suas faixas de datas.
///
/// "Últimos 5 anos" permanece sempre disponível, sem exigir cinco anos de
/// dados (§4.1/§12.7).
library;

import 'analytics_models.dart';

enum DashboardPeriodPreset {
  last7days('Últimos 7 dias', TimeGranularity.day),
  last30days('Últimos 30 dias', TimeGranularity.day),
  last12weeks('Últimas 12 semanas', TimeGranularity.week),
  last6months('Últimos 6 meses', TimeGranularity.month),
  last12months('Últimos 12 meses', TimeGranularity.month),
  last24months('Últimos 24 meses', TimeGranularity.month),
  last5years('Últimos 5 anos', TimeGranularity.year),
  currentYear('Ano atual', TimeGranularity.month),
  previousYear('Ano anterior', TimeGranularity.month),
  custom('Personalizado', TimeGranularity.month);

  const DashboardPeriodPreset(this.label, this.initialGranularity);

  final String label;
  final TimeGranularity initialGranularity;
}

/// Faixa resultante de um período pré-definido.
class DashboardPeriodRange {
  const DashboardPeriodRange({
    required this.start,
    required this.end,
    required this.granularity,
  });

  final String start;
  final String end;
  final TimeGranularity granularity;
}

String _iso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Calcula a faixa de datas de um período pré-definido em relação a `now`.
DashboardPeriodRange periodRange(DashboardPeriodPreset preset, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  switch (preset) {
    case DashboardPeriodPreset.last7days:
      return DashboardPeriodRange(
        start: _iso(today.subtract(const Duration(days: 6))),
        end: _iso(today),
        granularity: TimeGranularity.day,
      );
    case DashboardPeriodPreset.last30days:
      return DashboardPeriodRange(
        start: _iso(today.subtract(const Duration(days: 29))),
        end: _iso(today),
        granularity: TimeGranularity.day,
      );
    case DashboardPeriodPreset.last12weeks:
      return DashboardPeriodRange(
        start: _iso(today.subtract(const Duration(days: 11 * 7))),
        end: _iso(today),
        granularity: TimeGranularity.week,
      );
    case DashboardPeriodPreset.last6months:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year, now.month - 5, 1)),
        end: _iso(today),
        granularity: TimeGranularity.month,
      );
    case DashboardPeriodPreset.last12months:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year, now.month - 11, 1)),
        end: _iso(today),
        granularity: TimeGranularity.month,
      );
    case DashboardPeriodPreset.last24months:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year, now.month - 23, 1)),
        end: _iso(today),
        granularity: TimeGranularity.month,
      );
    case DashboardPeriodPreset.last5years:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year - 4, 1, 1)),
        end: _iso(today),
        granularity: TimeGranularity.year,
      );
    case DashboardPeriodPreset.currentYear:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year, 1, 1)),
        end: _iso(today),
        granularity: TimeGranularity.month,
      );
    case DashboardPeriodPreset.previousYear:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year - 1, 1, 1)),
        end: _iso(DateTime(now.year - 1, 12, 31)),
        granularity: TimeGranularity.month,
      );
    case DashboardPeriodPreset.custom:
      return DashboardPeriodRange(
        start: _iso(DateTime(now.year, now.month - 5, 1)),
        end: _iso(today),
        granularity: TimeGranularity.month,
      );
  }
}

/// Identifica o preset mais próximo de uma faixa já definida (para exibição).
DashboardPeriodPreset presetForRange(String start, String end, DateTime now) {
  for (final preset in DashboardPeriodPreset.values) {
    if (preset == DashboardPeriodPreset.custom) continue;
    final range = periodRange(preset, now);
    if (range.start == start && range.end == end) return preset;
  }
  return DashboardPeriodPreset.custom;
}
