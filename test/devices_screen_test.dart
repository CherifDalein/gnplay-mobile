import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/shared/widgets/design_system/gn_button.dart';
import 'package:gnplay/features/profile/presentation/providers/device_provider.dart';
import 'package:gnplay/features/profile/presentation/screens/devices_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart';
import 'support/api_test_support.dart';

Map<String, Object?> deviceJson(
  String id,
  String name, {
  bool active = true,
  String platform = 'Android',
  String? deviceId,
}) => {
  'id': id,
  'user_id': 'u1',
  'device_id': deviceId ?? 'dev-$id',
  'platform': platform,
  'device_name': name,
  'is_active': active,
  'last_seen_at': DateTime.now()
      .subtract(const Duration(hours: 3))
      .toUtc()
      .toIso8601String(),
  'created_at': '2026-01-01T00:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.Request> deletes;
  late Future<http.Response> Function(http.Request) onList;
  late Future<http.Response> Function(http.Request) onDelete;

  Future<void> open(
    WidgetTester tester, {
    Future<String> Function()? currentId,
    bool settle = true,
  }) async {
    deletes = [];
    seedSession(extra: {'gnplay_device_id': 'dev-me'});
    usePhoneScreen(tester, height: 1000);
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/api/v1/devices') {
        return onList(request);
      }
      if (request.method == 'DELETE') {
        deletes.add(request);
        return onDelete(request);
      }
      return jsonResponse({'detail': 'inconnu'}, 404);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          httpClientProvider.overrideWithValue(client),
          if (currentId != null)
            currentDeviceIdProvider.overrideWith((ref) => currentId()),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: const DevicesScreen()),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  setUp(() {
    onList = (_) async => jsonResponse([
      deviceJson('1', 'Pixel de Mariama', deviceId: 'dev-me'),
      deviceJson('2', 'iPhone 13'),
      deviceJson('3', 'Vieux Samsung', active: false),
    ]);
    onDelete = (_) async => http.Response('', 204);
  });

  testWidgets('affiche les appareils, le quota et l’appareil courant', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Pixel de Mariama'), findsOneWidget);
    expect(find.text('CET APPAREIL'), findsOneWidget);
    expect(find.text('INACTIF'), findsOneWidget);
    expect(find.text('2/3 appareils actifs'), findsOneWidget);
    // Pas de bouton de révocation pour l'appareil courant.
    expect(find.text('Révoquer'), findsOneWidget);
    expect(find.text('Retirer'), findsOneWidget);
  });

  testWidgets('erreur de chargement : message visible et réessai', (
    tester,
  ) async {
    onList = (_) async => jsonResponse({'detail': 'boom'}, 500);
    await open(tester);
    expect(find.text('Impossible de charger les appareils'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);

    onList = (_) async => jsonResponse([deviceJson('2', 'iPhone 13')]);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('iPhone 13'), findsOneWidget);
  });

  testWidgets('liste vide : état vide', (tester) async {
    onList = (_) async => jsonResponse([]);
    await open(tester);
    expect(find.text('Aucun appareil enregistré'), findsOneWidget);
  });

  testWidgets('révoquer demande une confirmation, puis supprime', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Révoquer'));
    await tester.pumpAndSettle();
    expect(find.text('Révoquer cet appareil ?'), findsOneWidget);
    expect(deletes, isEmpty);

    onList = (_) async => jsonResponse([
      deviceJson('1', 'Pixel de Mariama', deviceId: 'dev-me'),
      deviceJson('3', 'Vieux Samsung', active: false),
    ]);
    await tester.tap(find.widgetWithText(GnButton, 'Révoquer').last);
    await tester.pumpAndSettle();
    expect(deletes.single.url.path, '/api/v1/devices/2');
    expect(find.text('iPhone 13'), findsNothing);
    expect(find.text('Appareil révoqué.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('annuler la confirmation ne supprime rien', (tester) async {
    await open(tester);
    await tester.tap(find.text('Révoquer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(deletes, isEmpty);
    expect(find.text('iPhone 13'), findsOneWidget);
  });

  testWidgets('échec de révocation : message d’erreur, appareil conservé', (
    tester,
  ) async {
    onDelete = (_) async => jsonResponse({'detail': 'Device not found'}, 404);
    await open(tester);
    await tester.tap(find.text('Révoquer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GnButton, 'Révoquer').last);
    await tester.pumpAndSettle();
    expect(deletes, hasLength(1));
    expect(find.text('iPhone 13'), findsOneWidget);
    expect(find.text('Appareil révoqué.'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets(
    'l’appareil courant n’a jamais de bouton, même si son identifiant arrive tard',
    (tester) async {
      final id = Completer<String>();
      await open(tester, currentId: () => id.future, settle: false);
      // Tant que l'identifiant est inconnu, aucune ligne (donc aucun bouton).
      expect(find.text('Pixel de Mariama'), findsNothing);
      expect(find.text('Révoquer'), findsNothing);

      id.complete('dev-me');
      await tester.pumpAndSettle();
      expect(find.text('CET APPAREIL'), findsOneWidget);
      expect(find.text('Révoquer'), findsOneWidget); // iPhone seulement
      expect(deletes, isEmpty);
    },
  );
}
