import 'package:flutter/services.dart';

import '../../application/finance_store.dart';

/// The last two digits are always cents, including while deleting or pasting.
class MoneyInputFormatter extends TextInputFormatter {
  const MoneyInputFormatter({
    this.allowNegative = false,
    this.includeSymbol = false,
  });

  final bool allowNegative;
  final bool includeSymbol;

  static String fromCents(String value) =>
      value.isEmpty ? '' : formatMoney(value).replaceFirst('R\$ ', '');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    if (newValue.text.isEmpty) return TextEditingValue.empty;
    final input = newValue.text.replaceAll('R\$', '').trim();
    if (!RegExp(r'^-?[\d.,\s]*$').hasMatch(input) ||
        (!allowNegative && input.startsWith('-'))) {
      return oldValue;
    }
    final digits = input
        .replaceAll(RegExp(r'\D'), '')
        .replaceFirst(RegExp(r'^0+'), '');
    // Keep amounts exact on the web as well as native platforms.
    if (digits.length > 15) return oldValue;
    final negative = input.startsWith('-');
    final text =
        '${negative ? '-' : ''}${includeSymbol ? formatMoney(digits.isEmpty ? '0' : digits) : fromCents(digits.isEmpty ? '0' : digits)}';
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
