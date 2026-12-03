/// Formatação e conversão de valores monetários em centavos.
///
/// O app guarda valores como inteiro em centavos (ex.: 123456 = R$ 1.234,56)
/// e converte para texto apenas na camada de apresentação.
library;

/// Formata centavos como moeda brasileira. Valores negativos usam o sinal
/// antes do símbolo (ex.: `-R$ 1.234,56`).
String formatMoney(String? cents) {
  final value = int.tryParse(cents ?? '') ?? 0;
  final absolute = value.abs();
  final whole = (absolute ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (match) => '${match[1]}.',
  );
  return '${value < 0 ? '-' : ''}R\$ $whole,${(absolute % 100).toString().padLeft(2, '0')}';
}

/// Converte texto monetário para centavos; retorna `null` quando o texto não
/// é um valor válido. Aceita os formatos `1.234,56`, `1234,56`, `-0,01` e `R$ 5`.
int? parseMoney(String input) {
  var value = input.trim().replaceAll('R\$', '').replaceAll(' ', '');
  if (value.contains(',')) {
    value = value.replaceAll('.', '').replaceAll(',', '.');
  }
  if (!RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(value)) return null;
  final negative = value.startsWith('-');
  value = value.replaceFirst('-', '');
  final parts = value.split('.');
  final cents =
      int.parse(parts[0]) * 100 +
      (parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0);
  return negative ? -cents : cents;
}
