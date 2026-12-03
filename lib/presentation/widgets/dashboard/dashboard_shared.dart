import 'package:flutter/material.dart';

import '../../../domain/analytics_models.dart';
import '../../theme/app_tokens.dart';

export '../../theme/app_tokens.dart';

/// Aliases semânticos de cor do dashboard (§3.2). Centralizados em
/// `DashboardColors`; mantidos aqui por compatibilidade com os demais widgets.
const incomeColor = DashboardColors.income; // receita
const expenseColor = DashboardColors.expense; // despesa
const positiveColor = DashboardColors.positive;
const negativeColor = DashboardColors.negative;
const neutralColor = DashboardColors.neutral;

/// Alinhamento tabular para valores monetários (§3.2): dígitos com largura
/// fixa para que colunas de valores fiquem alinhadas verticalmente.
const moneyFontFeatures = <FontFeature>[FontFeature.tabularFigures()];

/// Formata uma data ISO (`AAAA-MM-DD`) como `dd/mm/aaaa`.
String formatDateBR(String isoDate) {
  final parts = isoDate.split('-');
  if (parts.length != 3) return isoDate;
  return '${parts[2]}/${parts[1]}/${parts[0]}';
}

/// Rótulo curto do mês a partir do período `AAAA-MM`.
String formatMonthLabel(String period) {
  const months = [
    'jan', 'fev', 'mar', 'abr', 'mai', 'jun',
    'jul', 'ago', 'set', 'out', 'nov', 'dez',
  ];
  final parts = period.split('-');
  if (parts.length != 2) return period;
  final month = int.tryParse(parts[1]) ?? 1;
  return '${months[month - 1]}/${parts[0]}';
}

/// Rótulo do período conforme a granularidade (§4.2).
String formatPeriodLabel(String period, TimeGranularity granularity) =>
    switch (granularity) {
      TimeGranularity.day => formatDateBR(period),
      TimeGranularity.week => period,
      TimeGranularity.month => formatMonthLabel(period),
      TimeGranularity.quarter => period.replaceFirst('Q', 'T'),
      TimeGranularity.year => period,
    };

/// Rótulo legível do estado de cobertura (§12.7).
String coverageLabel(CoverageState state) => switch (state) {
  CoverageState.comDados => 'Com dados',
  CoverageState.zeroConfirmado => 'Zero confirmado',
  CoverageState.semInformacao => 'Sem informação',
  CoverageState.parcial => 'Parcial',
};

/// Ícone do estado de cobertura.
IconData coverageIcon(CoverageState state) => switch (state) {
  CoverageState.comDados => Icons.check_circle_outline,
  CoverageState.zeroConfirmado => Icons.remove_circle_outline,
  CoverageState.semInformacao => Icons.help_outline,
  CoverageState.parcial => Icons.info_outline,
};

/// Rótulo informativo "dados desde dd/mm/aaaa" (§12.7).
String coverageSinceLabel(CoverageInfo coverage) =>
    coverage.since == null ? '' : 'dados desde ${formatDateBR(coverage.since!)}';
