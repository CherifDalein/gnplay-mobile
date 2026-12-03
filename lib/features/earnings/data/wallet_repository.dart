import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../shared/utils/json_helpers.dart';
import '../../creator/domain/payout_balances.dart';
import '../../creator/domain/topup.dart';
import '../../creator/domain/wallet_ledger_entry.dart';

/// Nombre de mouvements demandés par page.
const ledgerPageSize = 20;

/// Du plus récent au plus ancien ; l'ordre d'arrivée départage les égalités
/// et les dates inconnues restent en bas.
List<WalletLedgerEntry> sortLedger(Iterable<WalletLedgerEntry> entries) {
  final indexed = entries.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final da = a.value.createdAt;
    final db = b.value.createdAt;
    if (da != null && db != null) {
      final byDate = db.compareTo(da);
      if (byDate != 0) return byDate;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return a.key.compareTo(b.key);
  });
  return [for (final e in indexed) e.value];
}

/// Portefeuille : soldes, historique des mouvements et recharge.
class WalletRepository {
  WalletRepository(this._api);

  final ApiClient _api;

  /// Solde du portefeuille et solde retirable (`GET /payouts/balance`, le
  /// second ne compte que les gains nets de ventes).
  Future<PayoutBalances> loadBalances() async {
    final json = (await _api.get('/api/v1/payouts/balance')).asObject;
    return PayoutBalances(
      walletBalance: jsonInt(json['wallet_balance']),
      withdrawableBalance: jsonInt(json['withdrawable_balance']),
    );
  }

  /// Une page de l'historique (`GET /wallets/transactions?limit=&offset=`),
  /// triée du plus récent au plus ancien.
  Future<List<WalletLedgerEntry>> loadLedger({
    int limit = ledgerPageSize,
    int offset = 0,
  }) async {
    final json = await _api.get(
      '/api/v1/wallets/transactions',
      query: {'limit': limit, 'offset': offset},
    );
    return sortLedger(json.asObjectList.map(WalletLedgerEntry.fromJson));
  }

  /// Recharge : renvoie l'URL de paiement DexPay à ouvrir et la référence à
  /// suivre via [getTopupStatus] (le crédit arrive par webhook). `client:
  /// mobile` : après le paiement, DexPay affiche une page « revenez dans
  /// l'application » au lieu de rediriger vers le site web.
  Future<TopupCheckout> initiateTopup(int amount) async {
    final json = (await _api.post(
      '/api/v1/payments/topup/initiate',
      json: {'amount': amount, 'client': 'mobile'},
    )).asObject;
    final url = jsonNullableString(json['payment_url']);
    final reference = jsonNullableString(json['reference']);
    if (url == null || reference == null) {
      throw const ApiException(
        'Lien de paiement indisponible.',
        kind: ApiErrorKind.unexpected,
      );
    }
    return TopupCheckout(paymentUrl: url, reference: reference);
  }

  Future<TopupStatus> getTopupStatus(String reference) async {
    final json = await _api.get('/api/v1/payments/topup/status/$reference');
    return TopupStatus.parse(jsonNullableString(json.asObject['status']));
  }
}
