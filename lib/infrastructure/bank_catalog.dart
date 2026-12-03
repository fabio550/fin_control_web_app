import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/brazilian_bank.dart';

/// Local snapshot of BrasilAPI's bank catalog; popular logos are bundled too.
class BankCatalog {
  static Future<List<BrazilianBank>>? _cached;

  static Future<List<BrazilianBank>> load() => _cached ??= _load();

  static Future<List<BrazilianBank>> _load() async {
    try {
      final document = jsonDecode(
        await rootBundle.loadString('assets/data/banks.json'),
      ) as Map<String, dynamic>;
      final banks = [
        for (final row in document['banks'] as List)
          BrazilianBank.fromJson(row as Map<String, dynamic>),
      ];
      banks.sort((a, b) {
        final priority = a.popularOrder.compareTo(b.popularOrder);
        return priority == 0
            ? a.displayName.compareTo(b.displayName)
            : priority;
      });
      banks.add(const BrazilianBank(
        ispb: 'stellantis',
        code: '',
        name: 'STELLANTIS',
        fullName: 'Stellantis Financiamentos',
        displayName: 'Stellantis',
        popular: true,
        popularOrder: 0,
        logoUrl: '',
        logoAsset: null,
      ));
      return banks;
    } catch (_) {
      _cached = null;
      rethrow;
    }
  }
}
