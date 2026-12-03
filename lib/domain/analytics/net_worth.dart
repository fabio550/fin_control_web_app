part of '../analytics_models.dart';

// ---- Fase 6: Patrimônio e reserva de emergência ----

/// Indicadores de patrimônio (§8.1).
class NetWorthSummary {
  const NetWorthSummary({
    required this.referenceDate,
    required this.totalAssetsCents,
    required this.totalLiabilitiesCents,
    required this.netWorthCents,
    required this.netWorthVariationCents,
    required this.liabilitiesToAssetsPercent,
  });

  factory NetWorthSummary.fromJson(Map<String, dynamic> json) =>
      NetWorthSummary(
        referenceDate: json['reference_date'] as String,
        totalAssetsCents: json['total_assets_cents'] as int,
        totalLiabilitiesCents: json['total_liabilities_cents'] as int,
        netWorthCents: json['net_worth_cents'] as int,
        netWorthVariationCents:
            (json['net_worth_variation_cents'] as num?)?.toInt(),
        liabilitiesToAssetsPercent:
            (json['liabilities_to_assets_percent'] as num?)?.toDouble(),
      );

  final String referenceDate;
  final int totalAssetsCents;
  final int totalLiabilitiesCents;
  final int netWorthCents;
  final int? netWorthVariationCents;
  final double? liabilitiesToAssetsPercent;
}

/// Ponto da evolução patrimonial (§8.2).
class NetWorthEvolutionPoint {
  const NetWorthEvolutionPoint({
    required this.period,
    required this.bucketEnd,
    required this.assetsCents,
    required this.liabilitiesCents,
    required this.netWorthCents,
    required this.coverage,
  });

  factory NetWorthEvolutionPoint.fromJson(Map<String, dynamic> json) =>
      NetWorthEvolutionPoint(
        period: json['period'] as String,
        bucketEnd: json['bucket_end'] as String,
        assetsCents: (json['assets_cents'] as num?)?.toInt(),
        liabilitiesCents: (json['liabilities_cents'] as num?)?.toInt(),
        netWorthCents: (json['net_worth_cents'] as num?)?.toInt(),
        coverage: CoverageInfo.fromJson(
          json['coverage'] as Map<String, dynamic>,
        ),
      );

  final String period;
  final String bucketEnd;
  final int? assetsCents;
  final int? liabilitiesCents;
  final int? netWorthCents;
  final CoverageInfo coverage;
}

/// §8.2 — Evolução patrimonial (ativos × passivos × patrimônio líquido).
class NetWorthEvolution {
  const NetWorthEvolution({required this.granularity, required this.series});

  factory NetWorthEvolution.fromJson(Map<String, dynamic> json) =>
      NetWorthEvolution(
        granularity: TimeGranularity.fromApi(json['granularity']),
        series: [
          for (final item in json['series'] as List? ?? const [])
            NetWorthEvolutionPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<NetWorthEvolutionPoint> series;
}

/// Ponto da variação mensal do patrimônio líquido (§8.5).
class NetWorthVariationPoint {
  const NetWorthVariationPoint({
    required this.period,
    required this.bucketEnd,
    required this.variationCents,
  });

  factory NetWorthVariationPoint.fromJson(Map<String, dynamic> json) =>
      NetWorthVariationPoint(
        period: json['period'] as String,
        bucketEnd: json['bucket_end'] as String,
        variationCents: (json['variation_cents'] as num?)?.toInt(),
      );

  final String period;
  final String bucketEnd;
  final int? variationCents;
}

/// §8.5 — Variação mensal do patrimônio líquido.
class NetWorthVariation {
  const NetWorthVariation({required this.granularity, required this.series});

  factory NetWorthVariation.fromJson(Map<String, dynamic> json) =>
      NetWorthVariation(
        granularity: TimeGranularity.fromApi(json['granularity']),
        series: [
          for (final item in json['series'] as List? ?? const [])
            NetWorthVariationPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<NetWorthVariationPoint> series;
}

/// Item da composição de ativos/passivos (§8.3, §8.4).
class AssetCompositionItem {
  const AssetCompositionItem({
    required this.className,
    required this.label,
    required this.valueCents,
  });

  factory AssetCompositionItem.fromJson(Map<String, dynamic> json) =>
      AssetCompositionItem(
        className: json['class'] as String,
        label: json['label'] as String,
        valueCents: json['value_cents'] as int,
      );

  final String className;
  final String label;
  final int valueCents;
}

/// Referência de despesa da reserva de emergência (§5.2).
class ReserveReference {
  const ReserveReference({
    required this.base,
    required this.label,
    required this.monthlyCents,
    required this.coverageMonths,
    required this.targetCents,
    required this.coveragePercent,
  });

  factory ReserveReference.fromJson(Map<String, dynamic> json) =>
      ReserveReference(
        base: json['base'] as String,
        label: json['label'] as String,
        monthlyCents: (json['monthly_cents'] as num?)?.toInt(),
        coverageMonths: (json['coverage_months'] as num?)?.toDouble(),
        targetCents: (json['target_cents'] as num?)?.toInt(),
        coveragePercent: (json['coverage_percent'] as num?)?.toDouble(),
      );

  final String base;
  final String label;
  final int? monthlyCents;
  final double? coverageMonths;
  final int? targetCents;
  final double? coveragePercent;
}

/// §5.2 — Cobertura da reserva de emergência (multidimensional).
class EmergencyReserve {
  const EmergencyReserve({
    required this.referenceDate,
    required this.horizonMonths,
    required this.liquidAssetsCents,
    required this.designatedReserveCents,
    required this.reserveCents,
    required this.reserveSource,
    required this.references,
  });

  factory EmergencyReserve.fromJson(Map<String, dynamic> json) =>
      EmergencyReserve(
        referenceDate: json['reference_date'] as String,
        horizonMonths: json['horizon_months'] as int,
        liquidAssetsCents: json['liquid_assets_cents'] as int,
        designatedReserveCents: json['designated_reserve_cents'] as int,
        reserveCents: json['reserve_cents'] as int,
        reserveSource: json['reserve_source'] as String,
        references: [
          for (final item in json['references'] as List? ?? const [])
            ReserveReference.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String referenceDate;
  final int horizonMonths;
  final int liquidAssetsCents;
  final int designatedReserveCents;
  final int reserveCents;
  final String reserveSource;
  final List<ReserveReference> references;
}

/// §19.1 — Despesa atípica detectada (com override manual opcional).
class OutlierTransaction {
  const OutlierTransaction({
    required this.id,
    required this.date,
    required this.description,
    required this.amountCents,
    required this.categoryName,
    required this.accountName,
    required this.isAtypicalAutomatic,
    required this.isAtypicalOverride,
    required this.isAtypical,
    required this.source,
    this.categoryId,
    this.medianCents,
    this.madCents,
    this.modifiedZScore,
    this.annualRecurrence = false,
    this.previousYearEquivalent = false,
  });

  factory OutlierTransaction.fromJson(Map<String, dynamic> json) =>
      OutlierTransaction(
        id: json['id'] as int,
        date: json['date'] as String,
        description: json['description'] as String? ?? '',
        amountCents: json['amount_cents'] as int,
        categoryName: json['category_name'] as String? ?? 'Sem categoria',
        accountName: json['account_name'] as String? ?? '',
        isAtypicalAutomatic: json['is_atypical_automatic'] as bool? ?? false,
        isAtypicalOverride: json['is_atypical_override'] as bool?,
        isAtypical: json['is_atypical'] as bool? ?? false,
        source: json['source'] as String? ?? 'automatico',
        categoryId: (json['category_id'] as num?)?.toInt(),
        medianCents: (json['median_cents'] as num?)?.toDouble(),
        madCents: (json['mad_cents'] as num?)?.toDouble(),
        modifiedZScore: (json['modified_z_score'] as num?)?.toDouble(),
        annualRecurrence: json['annual_recurrence'] as bool? ?? false,
        previousYearEquivalent:
            json['previous_year_equivalent'] as bool? ?? false,
      );

  final int id;
  final String date;
  final String description;
  final int amountCents;
  final int? categoryId;
  final String categoryName;
  final String accountName;
  final bool isAtypicalAutomatic;
  final bool? isAtypicalOverride;
  final bool isAtypical;
  final String source;
  final double? medianCents;
  final double? madCents;
  final double? modifiedZScore;
  final bool annualRecurrence;
  final bool previousYearEquivalent;
}
