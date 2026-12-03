part of '../analytics_models.dart';

/// Origem da abertura amortização/juros/encargos (§9.3, §12.3).
enum DebtOrigem {
  informado('informado'),
  calculado('calculado'),
  misto('misto'),
  naoInformado('nao_informado');

  const DebtOrigem(this.apiValue);

  final String apiValue;

  static DebtOrigem fromApi(Object? value) => DebtOrigem.values.firstWhere(
    (o) => o.apiValue == value,
    orElse: () => informado,
  );
}

/// Indicadores da aba Dívidas e Cartões (§9.1).
class DebtSummary {
  const DebtSummary({
    required this.referenceDate,
    required this.outstandingBalanceCents,
    required this.principalBalanceCents,
    required this.breakdownAvailable,
    required this.monthInstallmentsCents,
    required this.monthInterestCents,
    required this.monthAmortizationCents,
    required this.monthFeesCents,
    required this.activeContracts,
    required this.upcomingInvoices,
    required this.incomeCommitment,
    required this.coverage,
  });

  factory DebtSummary.fromJson(Map<String, dynamic> json) => DebtSummary(
    referenceDate: json['reference_date'] as String,
    outstandingBalanceCents: json['outstanding_balance_cents'] as int,
    principalBalanceCents: (json['principal_balance_cents'] as num?)?.toInt(),
    breakdownAvailable: json['breakdown_available'] as bool? ?? false,
    monthInstallmentsCents: json['month_installments_cents'] as int,
    monthInterestCents: (json['month_interest_cents'] as num?)?.toInt(),
    monthAmortizationCents: (json['month_amortization_cents'] as num?)?.toInt(),
    monthFeesCents: (json['month_fees_cents'] as num?)?.toInt(),
    activeContracts: json['active_contracts'] as int,
    upcomingInvoices: json['upcoming_invoices'] as int,
    incomeCommitment: RegimeRate.fromJson(
      json['income_commitment'] as Map<String, dynamic>,
    ),
    coverage: CoverageInfo.fromJson(json['coverage'] as Map<String, dynamic>),
  );

  final String referenceDate;
  final int outstandingBalanceCents;
  final int? principalBalanceCents;
  final bool breakdownAvailable;
  final int monthInstallmentsCents;
  final int? monthInterestCents;
  final int? monthAmortizationCents;
  final int? monthFeesCents;
  final int activeContracts;
  final int upcomingInvoices;
  final RegimeRate incomeCommitment;
  final CoverageInfo coverage;
}

/// Contrato (série do saldo devedor).
class DebtContractOption {
  const DebtContractOption({
    required this.id,
    required this.name,
    required this.institution,
  });

  factory DebtContractOption.fromJson(Map<String, dynamic> json) =>
      DebtContractOption(
        id: json['id'] as int,
        name: json['name'] as String,
        institution: json['institution'] as String? ?? '',
      );

  final int id;
  final String name;
  final String institution;
}

/// Saldo devedor de um contrato num fechamento.
class DebtContractBalance {
  const DebtContractBalance({
    required this.loanId,
    required this.name,
    required this.balanceCents,
    required this.scheduledBalanceCents,
  });

  factory DebtContractBalance.fromJson(Map<String, dynamic> json) =>
      DebtContractBalance(
        loanId: json['loan_id'] as int,
        name: json['name'] as String,
        balanceCents: json['balance_cents'] as int,
        scheduledBalanceCents: json['scheduled_balance_cents'] as int,
      );

  final int loanId;
  final String name;
  final int balanceCents;
  final int scheduledBalanceCents;
}

/// Ponto da evolução do saldo devedor (§9.2).
class DebtBalancePoint {
  const DebtBalancePoint({
    required this.period,
    required this.bucketEnd,
    required this.balanceCents,
    required this.scheduledBalanceCents,
    required this.coverage,
    required this.byContract,
  });

  factory DebtBalancePoint.fromJson(Map<String, dynamic> json) =>
      DebtBalancePoint(
        period: json['period'] as String,
        bucketEnd: json['bucket_end'] as String,
        balanceCents: json['balance_cents'] as int,
        scheduledBalanceCents: json['scheduled_balance_cents'] as int,
        coverage: CoverageInfo.fromJson(
          json['coverage'] as Map<String, dynamic>,
        ),
        byContract: [
          for (final item in json['by_contract'] as List? ?? const [])
            DebtContractBalance.fromJson(item as Map<String, dynamic>),
        ],
      );

  final String period;
  final String bucketEnd;
  final int balanceCents;
  final int scheduledBalanceCents;
  final CoverageInfo coverage;
  final List<DebtContractBalance> byContract;
}

/// §9.2 — Evolução do saldo devedor (posição prevista × realizada).
class DebtEvolution {
  const DebtEvolution({
    required this.granularity,
    required this.contracts,
    required this.series,
  });

  factory DebtEvolution.fromJson(Map<String, dynamic> json) => DebtEvolution(
    granularity: TimeGranularity.fromApi(json['granularity']),
    contracts: [
      for (final item in json['contracts'] as List? ?? const [])
        DebtContractOption.fromJson(item as Map<String, dynamic>),
    ],
    series: [
      for (final item in json['series'] as List? ?? const [])
        DebtBalancePoint.fromJson(item as Map<String, dynamic>),
    ],
  );

  final TimeGranularity granularity;
  final List<DebtContractOption> contracts;
  final List<DebtBalancePoint> series;
}

/// Ponto da composição das prestações (§9.3).
class DebtCompositionPoint {
  const DebtCompositionPoint({
    required this.period,
    required this.bucketStart,
    required this.bucketEnd,
    required this.amortizationCents,
    required this.interestCents,
    required this.feesCents,
    required this.totalCents,
    required this.origem,
    required this.interestPercent,
  });

  factory DebtCompositionPoint.fromJson(Map<String, dynamic> json) =>
      DebtCompositionPoint(
        period: json['period'] as String,
        bucketStart: json['bucket_start'] as String,
        bucketEnd: json['bucket_end'] as String,
        amortizationCents: json['amortization_cents'] as int,
        interestCents: json['interest_cents'] as int,
        feesCents: json['fees_cents'] as int,
        totalCents: json['total_cents'] as int,
        origem: DebtOrigem.fromApi(json['origem']),
        interestPercent: (json['interest_percent'] as num?)?.toDouble() ?? 0,
      );

  final String period;
  final String bucketStart;
  final String bucketEnd;
  final int amortizationCents;
  final int interestCents;
  final int feesCents;
  final int totalCents;
  final DebtOrigem origem;
  final double interestPercent;
}

/// §9.3 — Composição das prestações.
class DebtComposition {
  const DebtComposition({required this.granularity, required this.series});

  factory DebtComposition.fromJson(Map<String, dynamic> json) =>
      DebtComposition(
        granularity: TimeGranularity.fromApi(json['granularity']),
        series: [
          for (final item in json['series'] as List? ?? const [])
            DebtCompositionPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<DebtCompositionPoint> series;
}

/// Ponto dos compromissos futuros (§9.4).
class DebtFuturePoint {
  const DebtFuturePoint({
    required this.period,
    required this.bucketStart,
    required this.installmentsCents,
  });

  factory DebtFuturePoint.fromJson(Map<String, dynamic> json) =>
      DebtFuturePoint(
        period: json['period'] as String,
        bucketStart: json['bucket_start'] as String,
        installmentsCents: json['installments_cents'] as int,
      );

  final String period;
  final String bucketStart;
  final int installmentsCents;
}

/// §9.4 — Compromissos futuros com dívidas.
class DebtFutureSchedule {
  const DebtFutureSchedule({required this.granularity, required this.series});

  factory DebtFutureSchedule.fromJson(Map<String, dynamic> json) =>
      DebtFutureSchedule(
        granularity: TimeGranularity.fromApi(json['granularity']),
        series: [
          for (final item in json['series'] as List? ?? const [])
            DebtFuturePoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<DebtFuturePoint> series;
}

/// Ponto do comprometimento da renda (§9.5).
class DebtCommitmentPoint {
  const DebtCommitmentPoint({
    required this.period,
    required this.installmentsCents,
    required this.referenceIncomeCents,
    required this.commitmentPercent,
  });

  factory DebtCommitmentPoint.fromJson(Map<String, dynamic> json) =>
      DebtCommitmentPoint(
        period: json['period'] as String,
        installmentsCents: json['installments_cents'] as int,
        referenceIncomeCents: json['reference_income_cents'] as int,
        commitmentPercent: (json['commitment_percent'] as num?)?.toDouble(),
      );

  final String period;
  final int installmentsCents;
  final int referenceIncomeCents;
  final double? commitmentPercent;
}

/// §9.5 — Comprometimento mensal da renda.
class DebtCommitment {
  const DebtCommitment({required this.granularity, required this.series});

  factory DebtCommitment.fromJson(Map<String, dynamic> json) =>
      DebtCommitment(
        granularity: TimeGranularity.fromApi(json['granularity']),
        series: [
          for (final item in json['series'] as List? ?? const [])
            DebtCommitmentPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<DebtCommitmentPoint> series;
}

/// Ponto mensal dos custos financeiros realizados.
class FinancialCostsPoint {
  const FinancialCostsPoint({
    required this.period,
    required this.interestCents,
    required this.feesCents,
    required this.totalCents,
  });

  factory FinancialCostsPoint.fromJson(Map<String, dynamic> json) =>
      FinancialCostsPoint(
        period: json['period'] as String,
        interestCents: json['interest_cents'] as int,
        feesCents: json['fees_cents'] as int,
        totalCents: json['total_cents'] as int,
      );

  final String period;
  final int interestCents;
  final int feesCents;
  final int totalCents;
}

/// Total acumulado de custos financeiros.
class FinancialCostsTotal {
  const FinancialCostsTotal({
    required this.interestCents,
    required this.feesCents,
    required this.totalCents,
  });

  factory FinancialCostsTotal.fromJson(Map<String, dynamic> json) =>
      FinancialCostsTotal(
        interestCents: json['interest_cents'] as int,
        feesCents: json['fees_cents'] as int,
        totalCents: json['total_cents'] as int,
      );

  final int interestCents;
  final int feesCents;
  final int totalCents;
}

/// Custos financeiros acumulados e relativos à renda.
class FinancialCosts {
  const FinancialCosts({
    required this.granularity,
    required this.series,
    required this.total,
    required this.relativeToIncome,
  });

  factory FinancialCosts.fromJson(Map<String, dynamic> json) => FinancialCosts(
    granularity: TimeGranularity.fromApi(json['granularity']),
    series: [
      for (final item in json['series'] as List? ?? const [])
        FinancialCostsPoint.fromJson(item as Map<String, dynamic>),
    ],
    total: FinancialCostsTotal.fromJson(json['total'] as Map<String, dynamic>),
    relativeToIncome: RegimeRate.fromJson(
      json['relative_to_income'] as Map<String, dynamic>,
    ),
  );

  final TimeGranularity granularity;
  final List<FinancialCostsPoint> series;
  final FinancialCostsTotal total;
  final RegimeRate relativeToIncome;
}

/// Cartão na evolução de faturas (§9.6).
class InvoiceCardOption {
  const InvoiceCardOption({required this.id, required this.name});

  factory InvoiceCardOption.fromJson(Map<String, dynamic> json) =>
      InvoiceCardOption(id: json['id'] as int, name: json['name'] as String);

  final int id;
  final String name;
}

/// Ponto da evolução das faturas (§9.6).
class InvoiceEvolutionPoint {
  const InvoiceEvolutionPoint({
    required this.period,
    required this.purchasesCents,
    required this.paymentsCents,
    required this.balanceCents,
  });

  factory InvoiceEvolutionPoint.fromJson(Map<String, dynamic> json) =>
      InvoiceEvolutionPoint(
        period: json['period'] as String,
        purchasesCents: json['purchases_cents'] as int,
        paymentsCents: json['payments_cents'] as int,
        balanceCents: json['balance_cents'] as int,
      );

  final String period;
  final int purchasesCents;
  final int paymentsCents;
  final int balanceCents;
}

/// §9.6 — Evolução das faturas por cartão.
class InvoiceEvolution {
  const InvoiceEvolution({
    required this.granularity,
    required this.cards,
    required this.series,
  });

  factory InvoiceEvolution.fromJson(Map<String, dynamic> json) =>
      InvoiceEvolution(
        granularity: TimeGranularity.fromApi(json['granularity']),
        cards: [
          for (final item in json['cards'] as List? ?? const [])
            InvoiceCardOption.fromJson(item as Map<String, dynamic>),
        ],
        series: [
          for (final item in json['series'] as List? ?? const [])
            InvoiceEvolutionPoint.fromJson(item as Map<String, dynamic>),
        ],
      );

  final TimeGranularity granularity;
  final List<InvoiceCardOption> cards;
  final List<InvoiceEvolutionPoint> series;
}

/// §9.7 — Composição de uma fatura.
class InvoiceComposition {
  const InvoiceComposition({
    required this.invoiceId,
    required this.referenceMonth,
    required this.closingDate,
    required this.dueDate,
    required this.cardName,
    required this.status,
    required this.previousBalanceCents,
    required this.previousCreditCents,
    required this.purchasesCents,
    required this.chargesCents,
    required this.paymentsCents,
    required this.totalCents,
    required this.carriedToNextCents,
    required this.creditToNextCents,
    required this.balanceCents,
  });

  factory InvoiceComposition.fromJson(Map<String, dynamic> json) =>
      InvoiceComposition(
        invoiceId: json['invoice_id'] as int,
        referenceMonth: json['reference_month'] as String,
        closingDate: json['closing_date'] as String,
        dueDate: json['due_date'] as String,
        cardName: json['card_name'] as String? ?? '',
        status: json['status'] as String? ?? '',
        previousBalanceCents: json['previous_balance_cents'] as int,
        previousCreditCents: json['previous_credit_cents'] as int,
        purchasesCents: json['purchases_cents'] as int,
        chargesCents: json['charges_cents'] as int,
        paymentsCents: json['payments_cents'] as int,
        totalCents: json['total_cents'] as int,
        carriedToNextCents: json['carried_to_next_cents'] as int,
        creditToNextCents: json['credit_to_next_cents'] as int,
        balanceCents: json['balance_cents'] as int,
      );

  final int invoiceId;
  final String referenceMonth;
  final String closingDate;
  final String dueDate;
  final String cardName;
  final String status;
  final int previousBalanceCents;
  final int previousCreditCents;
  final int purchasesCents;
  final int chargesCents;
  final int paymentsCents;
  final int totalCents;
  final int carriedToNextCents;
  final int creditToNextCents;
  final int balanceCents;
}

/// Fatura listada para drill-down (§11.1).
class InvoiceListItem {
  const InvoiceListItem({
    required this.invoiceId,
    required this.referenceMonth,
    required this.cardName,
    required this.closingDate,
    required this.dueDate,
    required this.totalCents,
    required this.status,
  });

  factory InvoiceListItem.fromJson(Map<String, dynamic> json) =>
      InvoiceListItem(
        invoiceId: json['invoice_id'] as int,
        referenceMonth: json['reference_month'] as String,
        cardName: json['card_name'] as String? ?? '',
        closingDate: json['closing_date'] as String? ?? '',
        dueDate: json['due_date'] as String? ?? '',
        totalCents: json['total_cents'] as int,
        status: json['status'] as String? ?? '',
      );

  final int invoiceId;
  final String referenceMonth;
  final String cardName;
  final String closingDate;
  final String dueDate;
  final int totalCents;
  final String status;
}

/// Resumo de contrato para drill-down (§11.1).
class LoanContractSummary {
  const LoanContractSummary({
    required this.id,
    required this.name,
    required this.accountId,
    required this.type,
    required this.status,
    required this.totalAmountCents,
    required this.totalInstallments,
    required this.outstandingBalanceCents,
    required this.principalBalanceCents,
    required this.paidInstallments,
  });

  factory LoanContractSummary.fromJson(Map<String, dynamic> json) =>
      LoanContractSummary(
        id: json['id'] as int,
        name: json['name'] as String,
        accountId: json['account_id'] as int,
        type: json['type'] as String? ?? '',
        status: json['status'] as String? ?? '',
        totalAmountCents: json['total_amount_cents'] as int,
        totalInstallments: json['total_installments'] as int,
        outstandingBalanceCents: json['outstanding_balance_cents'] as int,
        principalBalanceCents: (json['principal_balance_cents'] as num?)?.toInt(),
        paidInstallments: json['paid_installments'] as int,
      );

  final int id;
  final String name;
  final int accountId;
  final String type;
  final String status;
  final int totalAmountCents;
  final int totalInstallments;
  final int outstandingBalanceCents;
  final int? principalBalanceCents;
  final int paidInstallments;
}

/// Parcela de empréstimo para drill-down (§11.1).
class LoanInstallment {
  const LoanInstallment({
    required this.installmentId,
    required this.installmentNumber,
    required this.dueDate,
    required this.installmentTotalCents,
    required this.principalCents,
    required this.interestCents,
    required this.feesCents,
    required this.origem,
    required this.installmentStatus,
    required this.isPaid,
    required this.paidDate,
    required this.loanId,
    required this.loanName,
    required this.institution,
  });

  factory LoanInstallment.fromJson(Map<String, dynamic> json) =>
      LoanInstallment(
        installmentId: json['installment_id'] as int,
        installmentNumber: json['installment_number'] as int,
        dueDate: json['due_date'] as String,
        installmentTotalCents: json['installment_total_cents'] as int,
        principalCents: json['principal_cents'] as int,
        interestCents: json['interest_cents'] as int,
        feesCents: json['fees_cents'] as int,
        origem: json['origem'] as String? ?? 'informado',
        installmentStatus: json['installment_status'] as String? ?? '',
        isPaid: json['is_paid'] as int? ?? 0,
        paidDate: json['paid_date'] as String?,
        loanId: json['loan_id'] as int,
        loanName: json['loan_name'] as String? ?? '',
        institution: json['institution'] as String? ?? '',
      );

  final int installmentId;
  final int installmentNumber;
  final String dueDate;
  final int installmentTotalCents;
  final int principalCents;
  final int interestCents;
  final int feesCents;
  final String origem;
  final String installmentStatus;
  final int isPaid;
  final String? paidDate;
  final int loanId;
  final String loanName;
  final String institution;
}
