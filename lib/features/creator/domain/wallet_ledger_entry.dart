import '../../../shared/utils/json_helpers.dart';

class WalletLedgerEntry {
  const WalletLedgerEntry({
    required this.label,
    required this.createdAt,
    this.id,
    required this.amount,
    required this.kind,
    this.payoutId,
  });

  final String label;
  final DateTime? createdAt;
  final String? id;
  final int amount;
  final WalletLedgerKind kind;

  /// `reference_id` quand `reference_type == "payout"` — permet le lien vers
  /// l'écran de suivi du retrait.
  final String? payoutId;

  /// Champs confirmés depuis app/models/wallets.py::LedgerEntry (l'endpoint
  /// renvoie l'ORM directement, sans schéma Pydantic) : amount, direction
  /// (credit/debit), transaction_type, reference_id, reference_type,
  /// description, created_at.
  factory WalletLedgerEntry.fromJson(Map<String, dynamic> json) {
    final type = jsonNullableString(json['transaction_type'])?.toLowerCase();
    final direction = jsonNullableString(json['direction'])?.toLowerCase();
    var amount = jsonInt(json['amount']);
    if (direction == 'debit' && amount > 0) {
      amount = -amount;
    }
    final referenceType = jsonNullableString(
      json['reference_type'],
    )?.toLowerCase();

    final kind = WalletLedgerKind.fromType(type);
    return WalletLedgerEntry(
      label: jsonString(json['description'], fallback: kind.fallbackLabel),
      id: jsonNullableString(json['id']),
      createdAt: _parseUtc(json['created_at']),
      amount: amount,
      kind: kind,
      payoutId: referenceType == 'payout'
          ? jsonNullableString(json['reference_id'])
          : null,
    );
  }

  /// Le serveur renvoie des dates UTC ; sans indicateur de fuseau on les lit
  /// quand même comme UTC (sinon elles seraient décalées).
  static DateTime? _parseUtc(Object? raw) {
    final text = jsonNullableString(raw);
    if (text == null) return null;
    final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(text);
    return DateTime.tryParse(hasZone ? text : '${text}Z');
  }
}

/// Miroir de WalletTransactionType (app/enums/wallets.py) : topup, purchase,
/// earning, commission, refund, withdrawal.
enum WalletLedgerKind {
  sale,
  payout,
  topup,
  purchase,
  refund,
  neutral;

  /// Libellé de repli quand le serveur n'envoie pas de description.
  String get fallbackLabel => switch (this) {
    sale => 'Gain sur vente',
    payout => 'Retrait',
    topup => 'Recharge du compte',
    purchase => 'Achat',
    refund => 'Remboursement',
    neutral => 'Mouvement',
  };

  static WalletLedgerKind fromType(String? type) {
    return switch (type) {
      'earning' => WalletLedgerKind.sale,
      'withdrawal' => WalletLedgerKind.payout,
      'topup' => WalletLedgerKind.topup,
      'purchase' => WalletLedgerKind.purchase,
      'refund' => WalletLedgerKind.refund,
      _ => WalletLedgerKind.neutral,
    };
  }
}
