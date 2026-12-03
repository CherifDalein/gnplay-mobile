import '../../../shared/utils/json_helpers.dart';

/// Un opérateur de versement mobile money, tel que renvoyé par
/// `GET /payouts/providers` — passthrough direct de la réponse DexPay
/// `GET /payouts-providers` (voir skills/dexpay/references/api-reference.md,
/// section "Payout Providers"), donc les noms de champs sont ceux de DexPay,
/// pas une convention interne à GNPlay.
class PayoutProviderOption {
  const PayoutProviderOption({
    required this.shortName,
    required this.name,
    required this.country,
    required this.currency,
    required this.minAmount,
    required this.maxAmount,
    this.feeType = '',
    this.fee = 0,
  });

  /// Valeur à envoyer telle quelle dans `operator` de `POST /payouts/request`
  /// (ex. `wave_sn_payout`, `om_sn_payout`, `mtn_ci_payout`).
  final String shortName;
  final String name;
  final String country;
  final String currency;
  final int minAmount;
  final int maxAmount;

  /// Type de frais DexPay (`percentage` ou `fixed`) ; vide si inconnu.
  final String feeType;

  /// Valeur des frais selon [feeType] (pourcentage ou montant fixe).
  final num fee;

  /// Délai d'arrivée des fonds affiché sous le nom de l'opérateur. DexPay ne
  /// fournit pas ce délai : on le déduit de l'opérateur (maquette : Orange
  /// Money et Wave instantanés, MTN MoMo environ 5 minutes). `null` pour un
  /// opérateur inconnu : on n'affiche alors aucun délai plutôt que d'en
  /// inventer un.
  String? get delayLabel {
    final key = shortName.toLowerCase();
    if (key.startsWith('mtn')) return '~5 min';
    if (key.startsWith('om_') ||
        key.startsWith('orange') ||
        key.startsWith('wave')) {
      return 'instantané';
    }
    return null;
  }

  /// Estimation des frais pour [amount], ou `null` quand DexPay n'en
  /// annonce pas (le montant réel est alors celui du détail du retrait).
  int? estimatedFee(int amount) {
    if (fee <= 0) return null;
    return switch (feeType.toLowerCase()) {
      'percentage' || 'percent' => (amount * fee / 100).round(),
      'fixed' || 'flat' => fee.round(),
      _ => null,
    };
  }

  factory PayoutProviderOption.fromJson(Map<String, dynamic> json) {
    return PayoutProviderOption(
      shortName: jsonString(json['provider_short_name'], fallback: ''),
      name: jsonString(json['provider_name'], fallback: ''),
      country: jsonString(json['provider_country'], fallback: ''),
      currency: jsonString(json['provider_currency'], fallback: ''),
      minAmount: jsonInt(json['min_amount']),
      maxAmount: jsonInt(json['max_amount']),
      feeType: jsonString(json['provider_fee_type'], fallback: ''),
      fee: _jsonNum(json['provider_fee']),
    );
  }
}

num _jsonNum(Object? value) {
  if (value is num) return value;
  return num.tryParse('${value ?? ''}'.replaceAll(',', '.')) ?? 0;
}
