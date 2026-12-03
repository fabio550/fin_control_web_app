import 'package:flutter/material.dart';

import '../../../domain/brazilian_bank.dart';
import '../../../infrastructure/bank_catalog.dart';
import '../../theme/app_icons.dart';
import '../add_record_button.dart';
import '../banks/bank_logo.dart';

class BankSelection {
  const BankSelection(this.bank, {this.accountType = 'checking'});
  final BrazilianBank? bank;
  final String accountType;
}

class BankPickerDialog extends StatefulWidget {
  const BankPickerDialog({super.key, this.showAccountOptions = true});
  final bool showAccountOptions;

  @override
  State<BankPickerDialog> createState() => _BankPickerDialogState();
}

class _BankPickerDialogState extends State<BankPickerDialog> {
  late Future<List<BrazilianBank>> _banks = BankCatalog.load();
  String _query = '';
  bool _showAll = false;

  String _normalize(String value) {
    var result = value.toLowerCase();
    const groups = {
      'áàâãä': 'a',
      'éèêë': 'e',
      'íìîï': 'i',
      'óòôõö': 'o',
      'úùûü': 'u',
      'ç': 'c',
    };
    for (final group in groups.entries) {
      for (final character in group.key.split('')) {
        result = result.replaceAll(character, group.value);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Escolha o banco'),
    content: SizedBox(
      width: 520,
      height: (MediaQuery.sizeOf(context).height * 0.6).clamp(220.0, 520.0),
      child: Column(
        children: [
          SizedBox(
            height: recordControlHeight,
            child: TextField(
              autofocus: true,
              textAlignVertical: TextAlignVertical.center,
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
                prefixIcon: PhosphorIcon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 18,
                  semanticLabel: 'Buscar banco por nome ou código',
                ),
                border: OutlineInputBorder(borderRadius: recordControlRadius),
              ),
              onChanged: (value) => setState(() => _query = value.trim()),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<BrazilianBank>>(
              future: _banks,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: TextButton.icon(
                      onPressed: () =>
                          setState(() => _banks = BankCatalog.load()),
                      icon: const PhosphorIcon(
                        PhosphorIconsRegular.arrowClockwise,
                      ),
                      label: const Text('Carregar bancos novamente'),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final query = _normalize(_query);
                final banks = snapshot.data!.where((bank) {
                  if (query.isEmpty) return _showAll || bank.popular;
                  return _normalize(
                    '${bank.displayName} ${bank.name} ${bank.fullName} ${bank.code} ${bank.ispb}',
                  ).contains(query);
                }).toList();
                if (banks.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PhosphorIcon(PhosphorIconsDuotone.bank, size: 40),
                        SizedBox(height: 12),
                        Text('Nenhum banco encontrado.'),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: banks.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final bank = banks[index];
                    return ListTile(
                      dense: true,
                      leading: BankLogo(
                        asset: bank.logoAsset,
                        url: bank.logoUrl,
                      ),
                      title: Text(
                        bank.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: bank.code.isEmpty
                          ? null
                          : Text(
                              bank.code,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                      onTap: () => Navigator.pop(context, BankSelection(bank)),
                    );
                  },
                );
              },
            ),
          ),
          if (_query.isEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _showAll = !_showAll),
                icon: PhosphorIcon(
                  _showAll
                      ? PhosphorIconsRegular.caretUp
                      : PhosphorIconsRegular.caretDown,
                  size: 18,
                ),
                label: Text(
                  _showAll
                      ? 'Mostrar principais bancos'
                      : 'Ver todos os bancos',
                ),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton.icon(
        onPressed: () => Navigator.pop(context),
        icon: const PhosphorIcon(PhosphorIconsRegular.x, size: 18),
        label: const Text('Cancelar'),
      ),
      if (widget.showAccountOptions) ...[
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(context, const BankSelection(null)),
          icon: const PhosphorIcon(PhosphorIconsRegular.wallet, size: 18),
          label: const Text('Outra conta ou carteira'),
        ),
        OutlinedButton.icon(
          onPressed: () => Navigator.pop(
            context,
            const BankSelection(null, accountType: 'payroll'),
          ),
          icon: const BankLogo(asset: mpspLogoAsset, size: 28),
          label: const Text('Folha de pagamento'),
        ),
      ],
    ],
  );
}
