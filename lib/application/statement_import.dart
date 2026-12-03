import 'finance_store.dart';

class ImportLine {
  ImportLine({
    required this.line,
    required this.description,
    required this.date,
    required this.cents,
    required this.type,
    this.externalId = '',
    this.rawText = '',
    this.counterpartyName = '',
    this.paymentMethod = '',
    this.productName = '',
    this.categoryId = '',
    this.counterpartyAlias = '',
    this.originalDescription = '',
    this.installmentNumber = 0,
    this.installmentTotal = 0,
    this.error,
  });
  final int line;
  final String description;
  final String date;
  final int cents;
  final String type;
  final String externalId;
  final String rawText;
  final String counterpartyName;
  final String paymentMethod;
  final String productName;
  final String categoryId;
  final String counterpartyAlias;
  final String originalDescription;
  final int installmentNumber;
  final int installmentTotal;
  final String? error;

  ImportLine withDetails(Map<String, dynamic> details) => ImportLine(
    line: line,
    description:
        details['description'] is String &&
            (details['description'] as String).trim().isNotEmpty
        ? details['description'] as String
        : description,
    originalDescription: originalDescription.isEmpty
        ? description
        : originalDescription,
    installmentNumber: installmentNumber,
    installmentTotal: installmentTotal,
    categoryId: details['category_id'] is String
        ? details['category_id'] as String
        : categoryId,
    counterpartyAlias: details['counterparty_alias'] is String
        ? details['counterparty_alias'] as String
        : counterpartyAlias,
    date: date,
    cents: cents,
    type: type,
    externalId: externalId,
    rawText: rawText,
    error: error,
    counterpartyName: details['counterparty_name'] is String
        ? details['counterparty_name'] as String
        : counterpartyName,
    paymentMethod:
        details['payment_method'] is String &&
            (details['payment_method'] as String).isNotEmpty
        ? details['payment_method'] as String
        : paymentMethod,
    productName: details['product_name'] is String
        ? details['product_name'] as String
        : productName,
  );

  String fingerprint(String account) => externalId.isNotEmpty
      ? '$account|$externalId'
      : '$account|$date|$cents|$type|${(originalDescription.isEmpty ? description : originalDescription).trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ')}';

  FinanceRecord toRecord(String account, String source) => {
    'description': description,
    'source_description': originalDescription.isEmpty
        ? description
        : originalDescription,
    'counterparty_name': counterpartyName,
    'payment_method': paymentMethod,
    'product_name': productName,
    'date': date,
    'amount_cents': '$cents',
    'type': type,
    'account_id': account,
    'source_origin': source,
    if (externalId.isNotEmpty) 'external_id': externalId,
    if (rawText.isNotEmpty) 'raw_text_source': rawText,
    if (installmentNumber > 0) 'installment_number': '$installmentNumber',
    if (installmentTotal > 0) 'installment_total': '$installmentTotal',
  };
}
