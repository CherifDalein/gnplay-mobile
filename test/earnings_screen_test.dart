import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/features/creator/domain/payout_request.dart';
import 'package:gnplay/features/creator/domain/wallet_ledger_entry.dart';
import 'package:gnplay/features/earnings/presentation/screens/earnings_screen.dart';
import 'package:gnplay/features/profile/presentation/providers/current_user_provider.dart';
import 'package:gnplay/shared/utils/gn_formatters.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart'
    show DashboardApi, testUser, usePhoneScreen;
import 'support/api_test_support.dart';

Map<String, Object?> txJson(
  int n, {
  String type = 'earning',
  String direction = 'credit',
  int amount = 1000,
  String? at,
  String? refType,
  String? refId,
}) => {
  'id': 'tx$n',
  'amount': amount,
  'direction': direction,
  'transaction_type': type,
  'description': 'Mouvement $n',
  'reference_type': ?refType,
  'reference_id': ?refId,
  'created_at': at ?? DateTime.utc(2026, 6, 20, 9, 41 - n).toIso8601String(),
};

Map<String, Object?> payoutJson(
  String id,
  String status, {
  int amount = 50000,
  String at = '2026-06-20T09:41:00Z',
}) => {
  'id': id,
  'amount': amount,
  'status': status,
  'reference': 'PO-$id',
  'destination_phone': '+224621458807',
  'operator': 'Orange Money',
  'created_at': at,
};

class WalletApi extends DashboardApi {
  WalletApi({int ledgerSize = 5})
    : ledger = [for (var i = 0; i < ledgerSize; i++) txJson(i)];

  List<Map<String, Object?>> ledger;
  List<Map<String, Object?>> payouts = [];
  final List<Map<String, String>> ledgerQueries = [];
  int failLedger = 0;
  int failMore = 0;

  /// Backend sans pagination : renvoie tout l'historique, `limit`/`offset` ignorés.
  bool ignorePaging = false;
  Completer<void>? moreGate;

  late final http.Client walletClient = MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v1/wallets/transactions') {
      final q = request.url.queryParameters;
      ledgerQueries.add(q);
      if (failLedger > 0) {
        failLedger--;
        return jsonResponse({'detail': 'Service indisponible'}, 503);
      }
      if (ignorePaging) return jsonResponse(ledger);
      final offset = int.parse(q['offset']!);
      if (offset > 0) {
        final gate = moreGate;
        if (gate != null) await gate.future;
        if (failMore > 0) {
          failMore--;
          return jsonResponse({'detail': 'Service indisponible'}, 503);
        }
      }
      final limit = int.parse(q['limit']!);
      return jsonResponse(ledger.skip(offset).take(limit).toList());
    }
    if (path == '/api/v1/payouts') return jsonResponse(payouts);
    final copy = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    return http.Response.fromStream(await client.send(copy));
  });
}

Widget earningsApp(WalletApi api, {String phone = '+224621458807'}) {
  Widget page(String label) => Scaffold(body: Text(label));
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const EarningsScreen()),
      GoRoute(path: '/payout', builder: (_, _) => page('page /payout')),
      GoRoute(
        path: '/payout/:id',
        builder: (_, state) =>
            page('page /payout/${state.pathParameters['id']}'),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      httpClientProvider.overrideWithValue(api.walletClient),
      currentUserProvider.overrideWith((ref) async => testUser(phone: phone)),
    ],
    child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
  );
}

void main() {
  setUp(seedSession);

  test('formatDayTime : jour, mois et heure locale', () {
    final local = DateTime(2026, 6, 20, 9, 41);
    expect(formatDayTime(local), '20 juin, 09:41');
    expect(formatDayTime(DateTime(2026, 3, 1, 18, 5)), '1er mars, 18:05');
    // Une date UTC est convertie dans le fuseau de l'appareil.
    final utc = DateTime.utc(2026, 6, 20, 9, 41);
    expect(formatDayTime(utc), formatDayTime(utc.toLocal()));
  });

  test('formatSignedAmount : vrai signe moins', () {
    expect(formatSignedAmount(126000), '+126 000');
    expect(formatSignedAmount(-500000), '−500 000');
  });

  test('date serveur sans fuseau lue comme UTC', () {
    final entry = WalletLedgerEntry.fromJson({
      'amount': 10,
      'direction': 'credit',
      'transaction_type': 'topup',
      'created_at': '2026-06-20T09:41:00',
    });
    expect(entry.createdAt, DateTime.utc(2026, 6, 20, 9, 41));
    expect(entry.label, 'Recharge du compte');
  });

  test('date de retrait sans fuseau lue comme UTC', () {
    final record = PayoutRequestRecord.fromJson({
      ...payoutJson('p1', 'completed'),
      'created_at': '2026-06-20T09:41:00',
      'processed_at': '2026-06-20T09:45:00+00:00',
    });
    expect(record.createdAt, DateTime.utc(2026, 6, 20, 9, 41));
    expect(record.processedAt, DateTime.utc(2026, 6, 20, 9, 45));
  });

  testWidgets(
    'backend sans pagination : tout s’affiche, pas de « Charger plus »',
    (tester) async {
      usePhoneScreen(tester, height: 4000);
      final api = WalletApi(ledgerSize: 25)..ignorePaging = true;
      await tester.pumpWidget(earningsApp(api));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Mouvement 24'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mouvement 24'), findsOneWidget);
      expect(find.text('Charger plus'), findsNothing);
    },
  );

  testWidgets('page pleine que le serveur répète : le bouton disparaît', (
    tester,
  ) async {
    usePhoneScreen(tester, height: 3000);
    final api = WalletApi(ledgerSize: 20)..ignorePaging = true;
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Charger plus'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Charger plus'));
    await tester.pumpAndSettle();
    expect(find.text('Charger plus'), findsNothing);
    expect(find.text('Mouvement 19'), findsOneWidget, reason: 'sans doublon');
  });

  testWidgets('360 px, police agrandie, grands montants : aucun débordement', (
    tester,
  ) async {
    usePhoneScreen(tester, height: 1600);
    final api = WalletApi(ledgerSize: 0)
      ..ledger = [
        txJson(1, amount: 987654321),
        txJson(
          2,
          type: 'withdrawal',
          direction: 'debit',
          amount: 987654321,
          at: '2026-06-19T10:00:00Z',
          refType: 'payout',
          refId: 'p9',
        ),
      ]
      ..payouts = [payoutJson('p1', 'completed', amount: 987654321)];
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Solde disponible'), findsOneWidget);
  });

  testWidgets('soldes, devise du pays, montants signés et couleurs', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = WalletApi(ledgerSize: 0)
      ..ledger = [
        txJson(1, amount: 126000),
        txJson(
          2,
          type: 'withdrawal',
          direction: 'debit',
          amount: 500000,
          at: '2026-06-19T10:00:00Z',
          refType: 'payout',
          refId: 'p9',
        ),
      ];
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();

    expect(find.text('Solde disponible'), findsOneWidget);
    expect(
      find.textContaining('Portefeuille (recharges comprises)'),
      findsOneWidget,
    );
    expect(find.textContaining('Revenus ce mois-ci'), findsOneWidget);
    expect(find.text('+126 000'), findsOneWidget);
    expect(find.text('−500 000'), findsOneWidget);
    expect(find.textContaining('-500'), findsNothing);

    final payoutAmount = tester.widget<Text>(find.text('−500 000'));
    expect(payoutAmount.style?.color, AppColors.text1);
    expect(
      tester.widget<Text>(find.text('+126 000')).style?.color,
      AppColors.success,
    );

    await tester.tap(find.text('−500 000'));
    await tester.pumpAndSettle();
    expect(find.text('page /payout/p9'), findsOneWidget);
  });

  testWidgets('devise XOF pour un numéro sénégalais', (tester) async {
    usePhoneScreen(tester);
    final api = WalletApi();
    await tester.pumpWidget(earningsApp(api, phone: '+221771234567'));
    await tester.pumpAndSettle();
    expect(find.text('XOF'), findsOneWidget);
    expect(find.textContaining('GNF'), findsNothing);
  });

  testWidgets(
    'historique paginé : charger plus, du plus récent au plus ancien',
    (tester) async {
      usePhoneScreen(tester, height: 3000);
      final api = WalletApi(ledgerSize: 25);
      await tester.pumpWidget(earningsApp(api));
      await tester.pumpAndSettle();

      expect(api.ledgerQueries.first, {'limit': '20', 'offset': '0'});
      expect(find.text('Mouvement 0'), findsOneWidget);
      expect(find.text('Mouvement 19'), findsOneWidget);
      expect(find.text('Mouvement 20'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Charger plus'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Charger plus'));
      await tester.pumpAndSettle();

      expect(api.ledgerQueries.last, {'limit': '20', 'offset': '20'});
      await tester.scrollUntilVisible(
        find.text('Mouvement 24'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Mouvement 24'), findsOneWidget);
      // Dernière page incomplète : plus de bouton.
      expect(find.text('Charger plus'), findsNothing);

      // Ordre : le plus récent d'abord.
      final first = tester.getTopLeft(find.text('Mouvement 0')).dy;
      final second = tester.getTopLeft(find.text('Mouvement 1')).dy;
      expect(first, lessThan(second));
    },
  );

  testWidgets('échec de « charger plus » : liste conservée, réessai possible', (
    tester,
  ) async {
    usePhoneScreen(tester, height: 3000);
    final api = WalletApi(ledgerSize: 25)..failMore = 1;
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Charger plus'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Charger plus'));
    await tester.pumpAndSettle();
    expect(find.text('Mouvement 0'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mouvement 24'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Mouvement 24'), findsOneWidget);
  });

  testWidgets('erreur de la première page puis réessai', (tester) async {
    usePhoneScreen(tester, height: 4000);
    final api = WalletApi()..failLedger = 1;
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();
    expect(find.text('Mouvement 0'), findsNothing);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Mouvement 0'), findsOneWidget);
  });

  testWidgets('état vide de l’historique et des retraits', (tester) async {
    usePhoneScreen(tester);
    final api = WalletApi(ledgerSize: 0);
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();
    expect(find.text('Aucune transaction pour le moment.'), findsOneWidget);
    expect(find.text('Aucun retrait pour le moment.'), findsOneWidget);
  });

  testWidgets('Mes retraits : statut, date locale et lien vers le suivi', (
    tester,
  ) async {
    usePhoneScreen(tester, height: 1400);
    final api = WalletApi(ledgerSize: 0)
      ..payouts = [
        payoutJson('old', 'completed', at: '2026-05-01T08:00:00Z'),
        payoutJson('new', 'processing', amount: 75000),
        payoutJson('bad', 'failed', at: '2026-06-10T08:00:00Z'),
      ];
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();

    expect(find.text('Mes retraits'), findsOneWidget);
    expect(find.text('En cours'), findsOneWidget);
    expect(find.text('Terminé'), findsOneWidget);
    expect(find.text('Échoué'), findsOneWidget);
    expect(find.text('75 000 GNF'), findsOneWidget);
    expect(
      find.text(formatDayTime(DateTime.parse('2026-06-20T09:41:00Z'))),
      findsOneWidget,
    );
    // Le plus récent en premier.
    expect(
      tester.getTopLeft(find.text('75 000 GNF')).dy,
      lessThan(tester.getTopLeft(find.text('Échoué')).dy),
    );

    await tester.tap(find.text('En cours'));
    await tester.pumpAndSettle();
    expect(find.text('page /payout/new'), findsOneWidget);
  });

  testWidgets('Mes retraits : « Voir tous » au-delà de cinq', (tester) async {
    usePhoneScreen(tester, height: 2400);
    final api = WalletApi(ledgerSize: 0)
      ..payouts = [
        for (var i = 1; i <= 7; i++)
          payoutJson(
            'p$i',
            'completed',
            amount: i * 1000,
            at: '2026-06-0${i}T08:00:00Z',
          ),
      ];
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();
    expect(find.text('7 000 GNF'), findsOneWidget);
    expect(find.text('2 000 GNF'), findsNothing);

    await tester.tap(find.text('Voir tous les retraits'));
    await tester.pumpAndSettle();
    expect(find.text('2 000 GNF'), findsOneWidget);
    expect(find.text('1 000 GNF'), findsOneWidget);
  });

  testWidgets(
    'solde disponible à zéro : explication et pas de bouton Retirer',
    (tester) async {
      usePhoneScreen(tester);
      final api = WalletApi(ledgerSize: 0)
        ..balance = {'withdrawable_balance': 0, 'wallet_balance': 6000};
      await tester.pumpWidget(earningsApp(api));
      await tester.pumpAndSettle();

      expect(find.text('Retirer mes gains'), findsNothing);
      expect(
        find.textContaining('Aucun gain à retirer pour le moment'),
        findsOneWidget,
      );
      // Recharger reste possible.
      expect(find.text('Recharger mon portefeuille'), findsOneWidget);
    },
  );

  testWidgets(
    'solde positif : bouton Retirer, revenus et portefeuille séparés',
    (tester) async {
      usePhoneScreen(tester);
      final api = WalletApi(ledgerSize: 0);
      await tester.pumpWidget(earningsApp(api));
      await tester.pumpAndSettle();

      expect(find.text('Retirer mes gains'), findsOneWidget);
      expect(find.textContaining('Revenus ce mois-ci'), findsOneWidget);
      expect(
        find.textContaining('Portefeuille (recharges comprises)'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Recharger reste accessible si les soldes ne se chargent pas', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = WalletApi(ledgerSize: 0)..failAnalytics = 1;
    await tester.pumpWidget(earningsApp(api));
    await tester.pumpAndSettle();

    expect(find.text('Recharger mon portefeuille'), findsOneWidget);
  });
}
