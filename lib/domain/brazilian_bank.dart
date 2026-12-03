class BrazilianBank {
  const BrazilianBank({
    required this.ispb,
    required this.code,
    required this.name,
    required this.fullName,
    required this.displayName,
    required this.popular,
    required this.popularOrder,
    required this.logoUrl,
    this.logoAsset,
  });

  factory BrazilianBank.fromJson(Map<String, dynamic> json) => BrazilianBank(
    ispb: json['ispb'] as String,
    code: json['code'] == null ? '' : '${json['code']}'.padLeft(3, '0'),
    name: json['name'] as String,
    fullName: json['fullName'] as String,
    displayName: json['displayName'] as String,
    popular: json['popular'] as bool,
    popularOrder: json['popularOrder'] as int,
    logoUrl: json['logoPngUrl'] as String? ?? '',
    logoAsset: json['logoAsset'] as String?,
  );

  final String ispb;
  final String code;
  final String name;
  final String fullName;
  final String displayName;
  final bool popular;
  final int popularOrder;
  final String logoUrl;
  final String? logoAsset;

  Map<String, String> get accountValues => {
    'name': displayName,
    'type': 'checking',
    'currency': 'BRL',
    'bank_code': code,
    'bank_ispb': ispb,
    'bank_name': fullName,
    'bank_logo_url': logoUrl,
    'bank_logo_asset': logoAsset ?? '',
  };
}
