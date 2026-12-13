import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/features/creator/domain/payout_provider.dart';
import 'package:gnplay/shared/widgets/design_system/gn_design_system.dart';
import 'package:gnplay/features/creator/domain/payout_request.dart';
import 'package:gnplay/features/earnings/presentation/screens/payout_detail_screen.dart';
import 'package:gnplay/features/earnings/presentation/screens/payout_request_screen.dart';
import 'package:gnplay/features/earnings/presentation/widgets/payout_summary_sheet.dart';
import 'package:gnplay/features/profile/presentation/providers/current_user_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart'
    show DashboardApi, testUser, usePhoneScreen;
import 'support/api_test_support.dart';

Map<String, Object?> providerJson(
  String shortName,
  String name, {
  int min = 10000,
  int max = 5000000,
  String currency = 'GNF',
  String feeType = 'percentage',
  num fee = 2,
}) => {
  'provider_short_name': shortName,
  'provider_name': name,
  'provider_country': 'GN',
  'provider_currency': currency,
  'min_amount': min,
  'max_amount': max,
  'provider_fee_type': feeType,
  'provider_fee': fee,
};

Map<String, Object?> payoutRecord(
  String status, {
  int amount = 50000,
  int? fees,
  String? reason,
  String? processedAt,
}) => {
  'id': 'p1',
  'amount': amount,
  'fees': fees,
  'status': status,
  'reference': 'PO-4F82C1',
  'destination_phone': '+224621458807',
  'operator': 'Orange Money',
  'failure_reason': reason,
  'created_at': '2026-06-20T09:41:00Z',
  'processed_at': processedAt,
};

class PayoutApi extends DashboardApi {
  PayoutApi({int withdrawable = 4000}) {
    balance = {...balance, 'withdrawable_balance': withdrawable};
  }

  List<Map<String, Object?>> providers = [
    providerJson('om_gn_payout', 'Orange Money'),
    providerJson('mtn_gn_payout', 'MTN MoMo'),
  ];
  Map<String, Object?> detail = payoutRecord('processing');
  final List<Map<String, dynamic>> requests = [];
  int failProviders = 0;
  int failDetail = 0;
  int detailCalls = 0;
  int? requestStatus;
  Completer<void>? requestGate;

  late final http.Client payoutClient = MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v1/payouts/providers') {
      if (failProviders > 0) {
        failProviders--;
        return jsonResponse({'detail': 'Service indisponible'}, 503);
      }
      return jsonResponse(providers);
    }
    if (path == '/api/v1/payouts/request') {
      requests.add(bodyOf(request));
      await requestGate?.future;
      final status = requestStatus;
      if (status != null) {
        return jsonResponse({'error': 'Too many requests'}, status);
      }
      return jsonResponse(payoutRecord('processing', amount: 50000));
    }
    if (path == '/api/v1/payouts/p1') {
      detailCalls++;
      if (failDetail > 0) {
        failDetail--;
        return jsonResponse({'detail': 'Service indisponible'}, 503);
      }
      return jsonResponse(detail);
    }
    final copy = http.Request(request.method, request.url)
      ..headers.addAll(request.headers);
    return http.Response.fromStream(await client.send(copy));
  });
}

Widget payoutApp(
  PayoutApi api,
  Widget home, {
  String phone = '+224621458807',
  bool shell = true,
}) {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      GoRoute(
        path: '/payout/:id',
        builder: (_, state) =>
            Scaffold(body: Text('page /payout/${state.pathParameters['id']}')),
      ),
      GoRoute(
        path: '/earnings',
        builder: (_, _) => const Scaffold(body: Text('page /earnings')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      httpClientProvider.overrideWithValue(api.payoutClient),
      currentUserProvider.overrideWith((ref) async => testUser(phone: phone)),
    ],
    child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
  );
}

Future<void> tapKeys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await tester.tap(find.bySemanticsLabel(key));
    await tester.pump();
  }
}

String amountShown(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('payout-amount'))).data!;

void main() {
  setUp(seedSession);

  group('PayoutProviderOption', () {
    test('délais selon l’opérateur, inconnu sans délai', () {
      PayoutProviderOption of(String s) =>
          PayoutProviderOption.fromJson(providerJson(s, s));
      expect(of('om_sn_payout').delayLabel, 'instantané');
      expect(of('wave_sn_payout').delayLabel, 'instantané');
      expect(of('mtn_ci_payout').delayLabel, '~5 min');
      expect(of('autre_payout').delayLabel, isNull);
    });

    test('frais estimés : pourcentage, fixe, inconnu', () {
      PayoutProviderOption of(String type, num fee) =>
          PayoutProviderOption.fromJson(
            providerJson('x', 'X', feeType: type, fee: fee),
          );
      expect(of('percentage', 2).estimatedFee(50000), 1000);
      expect(of('fixed', 150).estimatedFee(50000), 150);
      expect(of('percentage', 0).estimatedFee(50000), isNull);
      expect(of('weird', 3).estimatedFee(50000), isNull);
      final noFee = PayoutProviderOption.fromJson({
        'provider_short_name': 'x',
        'provider_name': 'X',
      });
      expect(noFee.estimatedFee(50000), isNull);
    });

    test('frais fournis en texte', () {
      final p = PayoutProviderOption.fromJson({
        ...providerJson('x', 'X', feeType: 'percentage'),
        'provider_fee': '1,5',
      });
      expect(p.estimatedFee(10000), 150);
    });

    test('statuts en attente et en cours : « En cours de traitement »', () {
      expect(PayoutStatus.pending.label, 'En cours de traitement');
      expect(PayoutStatus.processing.label, 'En cours de traitement');
    });
  });

  group('écran Retrait', () {
    testWidgets('pavé numérique : montant groupé, effacement, devise', (
      tester,
    ) async {
      usePhoneScreen(tester, height: 1400);
      await tester.pumpWidget(
        payoutApp(PayoutApi(), const PayoutRequestScreen()),
      );
      await tester.pumpAndSettle();

      expect(amountShown(tester), '0');
      expect(find.text('Solde disponible'), findsOneWidget);
      expect(find.text('4 000 GNF'), findsOneWidget);
      await tapKeys(tester, ['2', '5', '000']);
      expect(amountShown(tester), '25 000');
      expect(find.text('Solde insuffisant'), findsWidgets);
      await tapKeys(tester, ['Effacer']);
      expect(amountShown(tester), '2 500');
      expect(find.text('Solde insuffisant'), findsNothing);
    });

    testWidgets('devise du pays du créateur (XOF au Sénégal)', (tester) async {
      usePhoneScreen(tester, height: 1400);
      await tester.pumpWidget(
        payoutApp(
          PayoutApi(),
          const PayoutRequestScreen(),
          phone: '+221771234567',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('4 000 XOF'), findsOneWidget);
      expect(find.text('Minimum : 10 000 XOF'), findsOneWidget);
      expect(find.textContaining('GNF'), findsNothing);
    });

    testWidgets('opérateurs avec délais et choix', (tester) async {
      usePhoneScreen(tester, height: 1400);
      await tester.pumpWidget(
        payoutApp(PayoutApi(), const PayoutRequestScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Orange Money'), findsOneWidget);
      expect(find.text('instantané'), findsOneWidget);
      expect(find.text('MTN MoMo'), findsOneWidget);
      expect(find.text('~5 min'), findsOneWidget);
    });

    testWidgets('libellés du bouton : trop faible, insuffisant', (
      tester,
    ) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000);
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Confirmer le retrait'), findsOneWidget);
      await tapKeys(tester, ['5', '000']);
      expect(find.text('Montant trop faible'), findsOneWidget);
      expect(find.text('Minimum : 10 000 GNF'), findsOneWidget);

      await tester.tap(find.text('Tout retirer'));
      await tester.pump();
      expect(amountShown(tester), '100 000');
      await tapKeys(tester, ['0']);
      expect(find.text('Solde insuffisant'), findsWidgets);
      expect(api.requests, isEmpty);
    });

    testWidgets('récapitulatif avant débit : annuler n’envoie rien', (
      tester,
    ) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000);
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();

      await tapKeys(tester, ['5', '000', '0']);
      await tester.tap(find.text('MTN MoMo'));
      await tester.pump();
      await tester.ensureVisible(find.text('Confirmer le retrait'));
      await tester.tap(find.text('Confirmer le retrait'));
      await tester.pumpAndSettle();

      expect(
        find.text('Ce montant sera débité de votre solde retirable.'),
        findsOneWidget,
      );
      expect(find.text('50 000 GNF'), findsWidgets);
      expect(find.text('~5 min'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(PayoutSummarySheet),
          matching: find.text('+224621458807'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('≈'), findsNothing);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(api.requests, isEmpty);
      expect(find.text('Confirmer le retrait'), findsOneWidget);
    });

    testWidgets('double appui rapide : un seul récapitulatif', (tester) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000);
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      await tapKeys(tester, ['5', '000', '0']);
      await tester.ensureVisible(find.text('Confirmer le retrait'));

      // Deux appuis dans la même image, avant que la feuille n'apparaisse.
      final onPressed = tester
          .widget<GnButton>(
            find.widgetWithText(GnButton, 'Confirmer le retrait'),
          )
          .onPressed!;
      onPressed();
      onPressed();
      await tester.pumpAndSettle();
      expect(find.byType(PayoutSummarySheet), findsOneWidget);

      // Annuler referme la feuille ; un nouvel appui la rouvre.
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.byType(PayoutSummarySheet), findsNothing);
      expect(api.requests, isEmpty);
      await tester.tap(find.text('Confirmer le retrait'));
      await tester.pumpAndSettle();
      expect(find.byType(PayoutSummarySheet), findsOneWidget);
    });

    testWidgets('confirmation : demande envoyée puis écran de suivi', (
      tester,
    ) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000);
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();

      await tapKeys(tester, ['5', '000', '0']);
      await tester.ensureVisible(find.text('Confirmer le retrait'));
      await tester.tap(find.text('Confirmer le retrait'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmer'));
      await tester.pumpAndSettle();

      expect(api.requests, hasLength(1));
      expect(api.requests.single, {
        'amount': 50000,
        'operator': 'om_gn_payout',
        'destination_phone': '+224621458807',
      });
      expect(find.text('page /payout/p1'), findsOneWidget);
    });

    testWidgets('récapitulatif : aucune ligne de frais', (tester) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000)
        ..providers = [
          {
            'provider_short_name': 'x_payout',
            'provider_name': 'Autre',
            'min_amount': 10000,
            'max_amount': 0,
          },
        ];
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      await tapKeys(tester, ['2', '000', '0']);
      await tester.ensureVisible(find.text('Confirmer le retrait'));
      await tester.tap(find.text('Confirmer le retrait'));
      await tester.pumpAndSettle();
      expect(find.byType(PayoutSummarySheet), findsOneWidget);
      expect(find.text('Frais'), findsNothing);
      expect(find.text('Selon l’opérateur'), findsNothing);
    });

    testWidgets('limite de demandes (429) : bandeau, pas de redirection', (
      tester,
    ) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi(withdrawable: 100000)..requestStatus = 429;
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      await tapKeys(tester, ['5', '000', '0']);
      await tester.ensureVisible(find.text('Confirmer le retrait'));
      await tester.tap(find.text('Confirmer le retrait'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmer'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Vous avez atteint la limite de demandes de retrait. Réessayez dans quelques minutes.',
        ),
        findsOneWidget,
      );
      expect(find.text('page /payout/p1'), findsNothing);
    });

    testWidgets('opérateurs en erreur : message et Réessayer', (tester) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi()..failProviders = 1;
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Opérateurs indisponibles'), findsOneWidget);
      await tester.ensureVisible(find.text('Réessayer'));
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Orange Money'), findsOneWidget);
    });

    testWidgets('aucun opérateur pour le pays', (tester) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi()..providers = [];
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      expect(
        find.text('Aucun opérateur disponible pour votre pays.'),
        findsOneWidget,
      );
    });

    testWidgets('solde en erreur : Réessayer', (tester) async {
      usePhoneScreen(tester, height: 1400);
      final api = PayoutApi()..failAnalytics = 1;
      await tester.pumpWidget(payoutApp(api, const PayoutRequestScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Impossible de charger votre solde'), findsOneWidget);
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Solde disponible'), findsOneWidget);
    });
  });

  group('écran Suivi du retrait', () {
    testWidgets('en cours : statut, actualisation toutes les 6 s', (
      tester,
    ) async {
      usePhoneScreen(tester);
      final api = PayoutApi();
      await tester.pumpWidget(
        payoutApp(api, const PayoutDetailScreen(payoutId: 'p1')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('50 000 GNF'), findsOneWidget);
      expect(find.text('En cours de traitement'), findsOneWidget);
      expect(find.text('Actualisation automatique'), findsOneWidget);
      expect(
        find.text('20 juin, ${_hm(DateTime.utc(2026, 6, 20, 9, 41))}'),
        findsOneWidget,
      );
      expect(api.detailCalls, 1);

      api.detail = payoutRecord(
        'completed',
        processedAt: '2026-06-20T09:45:00Z',
      );
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
      await tester.pump();
      expect(api.detailCalls, 2);
      expect(find.text('Retrait terminé'), findsOneWidget);
      expect(find.text('Actualisation automatique'), findsNothing);

      // Terminé : plus d'actualisation.
      await tester.pump(const Duration(seconds: 12));
      expect(api.detailCalls, 2);
    });

    testWidgets('l’actualisation garde le contenu, sans spinner', (
      tester,
    ) async {
      usePhoneScreen(tester);
      final api = PayoutApi();
      await tester.pumpWidget(
        payoutApp(api, const PayoutDetailScreen(payoutId: 'p1')),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('50 000 GNF'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('échec : motif, frais et montant recrédité', (tester) async {
      usePhoneScreen(tester);
      final api = PayoutApi()
        ..detail = payoutRecord(
          'failed',
          fees: 500,
          reason: 'Compte destinataire injoignable',
        );
      await tester.pumpWidget(
        payoutApp(api, const PayoutDetailScreen(payoutId: 'p1')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Retrait échoué'), findsOneWidget);
      expect(find.text('Compte destinataire injoignable'), findsOneWidget);
      expect(find.text('Montant recrédité'), findsOneWidget);
      expect(find.text('Au portefeuille'), findsOneWidget);
      expect(find.text('500 GNF'), findsOneWidget);
      expect(find.text('Actualisation automatique'), findsNothing);
    });

    testWidgets('devise du pays dans le suivi', (tester) async {
      usePhoneScreen(tester);
      await tester.pumpWidget(
        payoutApp(
          PayoutApi(),
          const PayoutDetailScreen(payoutId: 'p1'),
          phone: '+221771234567',
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('50 000 XOF'), findsOneWidget);
    });

    testWidgets('erreur de chargement : message lisible et Réessayer', (
      tester,
    ) async {
      usePhoneScreen(tester);
      final api = PayoutApi()..failDetail = 1;
      await tester.pumpWidget(
        payoutApp(api, const PayoutDetailScreen(payoutId: 'p1')),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Impossible de charger le retrait'), findsOneWidget);
      expect(find.text('Service indisponible'), findsOneWidget);
      await tester.tap(find.text('Réessayer'));
      await tester.pump();
      await tester.pump();
      expect(find.text('50 000 GNF'), findsOneWidget);
    });
  });
}

String _hm(DateTime utc) {
  final l = utc.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}
