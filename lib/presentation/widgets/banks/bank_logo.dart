import 'package:flutter/material.dart';

import '../../theme/app_icons.dart';
import '../../theme/app_shapes.dart';

const mpspLogoAsset = 'assets/institutions/mpsp.png';

/// Resolve os campos de logo (asset/url) de uma conta, incluindo o caso
/// especial de conta de folha de pagamento (MPSP), que não tem banco próprio.
({String asset, String url}) accountBankLogo(Map<String, String>? account) {
  if (account == null) return (asset: '', url: '');
  final payroll = (account['type'] ?? '') == 'payroll';
  final payrollInstitution = payroll && !account.containsKey('bank_name');
  return (
    asset: payrollInstitution
        ? mpspLogoAsset
        : (account['bank_logo_asset'] ?? ''),
    url: account['bank_logo_url'] ?? '',
  );
}

/// Nome com o logo do banco à esquerda; sem ícone quando não há logo.
class BankNameLabel extends StatelessWidget {
  const BankNameLabel({
    super.key,
    required this.name,
    this.asset,
    this.url,
    this.size = 20,
    this.softWrap = false,
  });

  final String name;
  final String? asset;
  final String? url;
  final double size;
  final bool softWrap;

  @override
  Widget build(BuildContext context) {
    final hasLogo = (asset ?? '').isNotEmpty || (url ?? '').isNotEmpty;
    final label = Tooltip(
      message: name,
      child: Text(
        name,
        maxLines: softWrap ? null : 1,
        softWrap: softWrap,
        overflow: softWrap ? null : TextOverflow.ellipsis,
      ),
    );
    if (!hasLogo) return label;
    return Row(
      children: [
        BankLogo(asset: asset, url: url, size: size),
        const SizedBox(width: 8),
        Flexible(child: label),
      ],
    );
  }
}

class BankLogo extends StatelessWidget {
  const BankLogo({super.key, this.asset, this.url, this.size = 32});

  final String? asset;
  final String? url;
  final double size;

  Widget _fallback(BuildContext context) => PhosphorIcon(
    PhosphorIconsDuotone.bank,
    size: size * 0.7,
    color: Theme.of(context).colorScheme.primary,
  );

  Widget _remote(BuildContext context) => (url ?? '').isEmpty
      ? _fallback(context)
      : Image.network(
          url!,
          width: size,
          height: size,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _fallback(context),
        );

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: appBorderRadius,
    child: SizedBox.square(
      dimension: size,
      child: (asset ?? '').isNotEmpty
          ? Image.asset(
              asset!,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => _remote(context),
            )
          : _remote(context),
    ),
  );
}
