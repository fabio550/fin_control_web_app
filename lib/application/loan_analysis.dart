import '../domain/transaction_period.dart';
import 'finance_store.dart';

int loanCents(FinanceRecord row, String key) =>
    int.tryParse(row[key] ?? '') ?? 0;

class LoanInstallmentView {
  const LoanInstallmentView({
    required this.record,
    required this.payment,
    required this.issue,
    required this.today,
  });
  final FinanceRecord record;
  final FinanceRecord? payment;
  final String? issue;
  final DateTime today;
  int get number => loanCents(record, 'installment_number');
  int get amount => loanCents(record, 'total_amount_cents');
  DateTime? get due => parseTransactionDate(record['due_date']);
  bool get historical => record['status'] == 'historical_paid' && issue == null;
  bool get paid => (payment != null || historical) && issue == null;
  bool get overdue =>
      !paid && issue == null && due != null && due!.isBefore(today);
  String get status => issue != null
      ? 'Conferir'
      : historical
      ? 'Pagamento histórico informado'
      : paid
      ? 'Paga'
      : overdue
      ? 'Vencida'
      : 'Pendente';
}

class LoanSummary {
  const LoanSummary(this.contract, this.installments);
  final FinanceRecord contract;
  final List<LoanInstallmentView> installments;
  int get count => loanCents(contract, 'total_installments');
  int get paidCount => installments.where((item) => item.paid).length;
  int get historicalCount =>
      installments.where((item) => item.historical).length;
  int get remainingCount => (count - paidCount).clamp(0, count < 0 ? 0 : count);
  int get overdueCount => installments.where((item) => item.overdue).length;
  int get reviewCount =>
      installments.where((item) => item.issue != null).length;
  int get missingCount =>
      (count -
              installments
                  .map((item) => item.number)
                  .where((n) => n > 0 && n <= count)
                  .toSet()
                  .length)
          .clamp(0, count < 0 ? 0 : count);
  int get paidCents => installments
      .where((item) => item.payment != null && item.paid)
      .fold(0, (sum, item) => sum + loanCents(item.payment!, 'amount_cents'));
  bool get hasBreakdown =>
      installments.isNotEmpty &&
      installments.every(
        (item) =>
            loanCents(item.record, 'principal_amount_cents') +
                loanCents(item.record, 'interest_amount_cents') ==
            item.amount,
      );
  int get amortizedCents => installments
      .where((item) => item.paid)
      .fold(
        0,
        (sum, item) => sum + loanCents(item.record, 'principal_amount_cents'),
      );
  int get interestPaidCents => installments
      .where((item) => item.paid)
      .fold(
        0,
        (sum, item) => sum + loanCents(item.record, 'interest_amount_cents'),
      );
  int? get principalRemaining => !hasBreakdown
      ? null
      : (loanCents(contract, 'total_amount_cents') - amortizedCents).clamp(
          0,
          9007199254740991,
        );
  bool get completeSchedule =>
      count > 0 &&
      missingCount == 0 &&
      installments.length == count &&
      installments.every((item) => item.issue == null) &&
      hasBreakdown &&
      installments.fold<int>(
            0,
            (sum, item) =>
                sum + loanCents(item.record, 'principal_amount_cents'),
          ) ==
          loanCents(contract, 'total_amount_cents');
  int? get scheduledRemaining => !completeSchedule
      ? null
      : installments
            .where((item) => !item.paid)
            .fold<int>(0, (sum, item) => sum + item.amount);
  int? get totalInterest => !completeSchedule
      ? null
      : installments.fold<int>(
          0,
          (sum, item) => sum + loanCents(item.record, 'interest_amount_cents'),
        );
  LoanInstallmentView? get nextPending {
    final pending =
        installments
            .where(
              (item) => !item.paid && item.issue == null && item.due != null,
            )
            .toList()
          ..sort((a, b) => a.due!.compareTo(b.due!));
    return pending.firstOrNull;
  }

  String get status => contract['status'] == 'renegotiated'
      ? 'Renegociado'
      : reviewCount > 0
      ? 'Conferir pagamentos'
      : count > 0 && missingCount == 0 && paidCount == count
      ? 'Quitado'
      : overdueCount > 0
      ? 'Em atraso'
      : missingCount > 0
      ? 'Detalhamento incompleto'
      : 'Em dia';
}

/// Derives payment evidence from current transactions; never writes inferred links.
class LoanAnalysis {
  LoanAnalysis(this.store, {DateTime? now})
    : today = _day(now ?? DateTime.now());
  final FinanceStore store;
  final DateTime today;

  String? installmentError(
    FinanceRecord loan,
    FinanceRecord row, {
    String? id,
  }) {
    final number = int.tryParse(row['installment_number'] ?? '');
    final count = loanCents(loan, 'total_installments');
    if (number == null || number < 1 || number > count) {
      return 'Informe uma parcela entre 1 e $count.';
    }
    if (store
        .rows('loan_installments')
        .any(
          (other) =>
              other['loan_id'] == loan['id'] &&
              other['id'] != id &&
              loanCents(other, 'installment_number') == number,
        )) {
      return 'Já existe uma parcela com este número.';
    }
    if (parseTransactionDate(row['due_date']) == null) {
      return 'Informe um vencimento válido.';
    }
    final amount = int.tryParse(row['total_amount_cents'] ?? '');
    final principal = int.tryParse(row['principal_amount_cents'] ?? '');
    final interest = int.tryParse(row['interest_amount_cents'] ?? '');
    if (amount == null ||
        amount <= 0 ||
        principal == null ||
        principal < 0 ||
        interest == null ||
        interest < 0) {
      return 'Informe os valores da parcela, amortização e juros.';
    }
    if (principal + interest != amount && (principal != 0 || interest != 0)) {
      return 'Amortização e juros devem somar o valor da parcela.';
    }
    final otherPrincipal = store
        .rows('loan_installments')
        .where((other) => other['loan_id'] == loan['id'] && other['id'] != id)
        .fold<int>(
          0,
          (sum, other) => sum + loanCents(other, 'principal_amount_cents'),
        );
    if (principal + otherPrincipal > loanCents(loan, 'total_amount_cents')) {
      return 'A amortização das parcelas ultrapassa o valor do empréstimo.';
    }
    return null;
  }

  String? paymentError(FinanceRecord installment, FinanceRecord? transaction) {
    if (transaction == null || (transaction['deleted_at'] ?? '').isNotEmpty) {
      return 'Movimentação não encontrada.';
    }
    if (transaction['type'] != 'expense') {
      return 'O pagamento precisa ser uma despesa.';
    }
    final date = parseTransactionDate(transaction['date']);
    if (date == null || date.isAfter(today)) {
      return 'A movimentação ainda não comprova um pagamento realizado.';
    }
    if (loanCents(transaction, 'amount_cents') !=
        loanCents(installment, 'total_amount_cents')) {
      return 'O valor da movimentação difere do valor integral da parcela.';
    }
    final alreadyLinked = store
        .rows('loan_installments')
        .any(
          (other) =>
              other['id'] != installment['id'] &&
              other['transaction_id'] == transaction['id'],
        );
    if (alreadyLinked ||
        store
            .rows('invoices')
            .any(
              (invoice) =>
                  invoice['payment_transaction_id'] == transaction['id'],
            )) {
      return 'Esta movimentação já está vinculada a outro pagamento.';
    }
    return null;
  }

  LoanSummary summarize(FinanceRecord loan) {
    final installments =
        store
            .rows('loan_installments')
            .where((row) => row['loan_id'] == loan['id'])
            .map((row) {
              final link = row['transaction_id'] ?? '';
              final payment = link.isEmpty
                  ? null
                  : store.recordById('transactions', link);
              final issue =
                  installmentError(loan, row, id: row['id']) ??
                  (link.isNotEmpty
                      ? paymentError(row, payment)
                      : row['status'] == 'historical_paid'
                      ? null
                      : row['status'] == 'paid'
                      ? 'Parcela marcada como paga, mas sem movimentação vinculada.'
                      : null);
              return LoanInstallmentView(
                record: row,
                payment: payment,
                issue: issue,
                today: today,
              );
            })
            .toList()
          ..sort((a, b) => a.number.compareTo(b.number));
    return LoanSummary(loan, installments);
  }

  List<FinanceRecord> candidates(
    FinanceRecord loan,
    FinanceRecord installment, {
    bool suggestedOnly = true,
  }) {
    final due = parseTransactionDate(installment['due_date']);
    final result = store.rows('transactions').where((transaction) {
      if (paymentError(installment, transaction) != null) return false;
      if (!suggestedOnly) return true;
      final date = parseTransactionDate(transaction['date'])!;
      return transaction['account_id'] == loan['account_id'] &&
          due != null &&
          date.difference(due).inDays.abs() <= 7;
    }).toList();
    result.sort((a, b) {
      if (due != null) {
        final distance = parseTransactionDate(a['date'])!
            .difference(due)
            .inDays
            .abs()
            .compareTo(
              parseTransactionDate(b['date'])!.difference(due).inDays.abs(),
            );
        if (distance != 0) return distance;
      }
      return (a['id'] ?? '').compareTo(b['id'] ?? '');
    });
    return result;
  }
}

DateTime _day(DateTime date) => DateTime(date.year, date.month, date.day);

class LoanService {
  const LoanService(this.store);
  final FinanceStore store;

  void saveInstallment(FinanceRecord loan, FinanceRecord values, {String? id}) {
    final current = store.recordById('loan_contracts', loan['id']);
    if (current == null) {
      throw const FormatException('Empréstimo não encontrado.');
    }
    final error = LoanAnalysis(store).installmentError(current, values, id: id);
    if (error != null) throw FormatException(error);
    store.save('loan_installments', {
      ...values,
      'loan_id': loan['id']!,
    }, id: id);
  }

  void linkPayment(String installmentId, String transactionId) {
    final installment = store.recordById('loan_installments', installmentId);
    if (installment == null) {
      throw const FormatException('Parcela não encontrada.');
    }
    final loan = store.recordById('loan_contracts', installment['loan_id']);
    if (loan == null) throw const FormatException('Empréstimo não encontrado.');
    final analysis = LoanAnalysis(store);
    final error =
        analysis.installmentError(loan, installment, id: installmentId) ??
        analysis.paymentError(
          installment,
          store.recordById('transactions', transactionId),
        );
    if (error != null) throw FormatException(error);
    store.save('loan_installments', {
      'transaction_id': transactionId,
      'status': 'paid',
    }, id: installmentId);
  }

  void unlinkPayment(String installmentId) {
    if (store.recordById('loan_installments', installmentId) == null) return;
    store.save('loan_installments', {
      'transaction_id': '',
      'status': 'pending',
    }, id: installmentId);
  }

  void setHistoricalPayment(String installmentId, {required bool historical}) {
    final installment = store.recordById('loan_installments', installmentId);
    if (installment == null)
      throw const FormatException('Parcela não encontrada.');
    if ((installment['transaction_id'] ?? '').isNotEmpty) {
      throw const FormatException(
        'Desvincule a movimentação antes de alterar o histórico.',
      );
    }
    store.save('loan_installments', {
      'status': historical ? 'historical_paid' : 'pending',
    }, id: installmentId);
  }
}
