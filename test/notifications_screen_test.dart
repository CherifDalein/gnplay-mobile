import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/features/profile/domain/app_notification.dart';
import 'package:gnplay/features/profile/presentation/screens/notifications_screen.dart';
import 'package:gnplay/shared/utils/relative_time.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart';
import 'support/api_test_support.dart';

Map<String, Object?> notifJson(
  String id,
  String type,
  String title, {
  bool read = false,
  String? videoId,
  String? payoutId,
}) => {
  'id': id,
  'type': type,
  'title': title,
  'body': 'Détail de $title',
  'video_id': videoId,
  'payout_id': payoutId,
  'read_at': read ? '2026-02-01T00:00:00Z' : null,
  'created_at': DateTime.now()
      .subtract(const Duration(minutes: 5))
      .toUtc()
      .toIso8601String(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppNotification.targetRoute', () {
    AppNotification parse(Map<String, Object?> json) =>
        AppNotification.fromJson(json.cast<String, dynamic>());

    test('vente, vidéo prête ou échouée : détail de la vidéo', () {
      for (final type in ['new_sale', 'video_ready', 'video_failed']) {
        expect(
          parse(notifJson('n', type, 't', videoId: 'v9')).targetRoute,
          '/videos/v9',
        );
      }
    });

    test('retrait : suivi du retrait', () {
      expect(
        parse(
          notifJson('n', 'payout_completed', 't', payoutId: 'p1'),
        ).targetRoute,
        '/payout/p1',
      );
    });

    test('new_video (autre créateur), type inconnu ou sans id : rien', () {
      expect(
        parse(notifJson('n', 'new_video', 't', videoId: 'v')).targetRoute,
        isNull,
      );
      expect(parse(notifJson('n', 'autre', 't')).targetRoute, isNull);
      expect(parse(notifJson('n', 'video_ready', 't')).targetRoute, isNull);
    });
  });

  test('relativeTimeFr', () {
    final now = DateTime(2026, 3, 1, 12);
    expect(relativeTimeFr(now, now: now), 'à l’instant');
    expect(
      relativeTimeFr(now.subtract(const Duration(minutes: 7)), now: now),
      'il y a 7 min',
    );
    expect(
      relativeTimeFr(now.subtract(const Duration(hours: 5)), now: now),
      'il y a 5 h',
    );
    expect(
      relativeTimeFr(now.subtract(const Duration(days: 3)), now: now),
      'il y a 3 j',
    );
    expect(
      relativeTimeFr(now.subtract(const Duration(days: 15)), now: now),
      'il y a 2 sem.',
    );
  });

  group('NotificationsScreen', () {
    late List<http.Request> patches;
    late Future<http.Response> Function() onList;
    late List<Uri> listCalls;
    late Future<http.Response> Function(http.Request) onPatch;
    late String? location;

    Future<void> open(WidgetTester tester) async {
      patches = [];
      listCalls = [];
      location = null;
      seedSession();
      usePhoneScreen(tester, height: 1000);
      final client = MockClient((request) async {
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/notifications') {
          listCalls.add(request.url);
          return onList();
        }
        if (request.method == 'PATCH') {
          patches.add(request);
          return onPatch(request);
        }
        return jsonResponse({'detail': 'inconnu'}, 404);
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/videos/:id',
            builder: (context, state) {
              location = state.location;
              return const Scaffold(body: Text('Détail vidéo'));
            },
          ),
          GoRoute(
            path: '/payout/:id',
            builder: (context, state) {
              location = state.location;
              return const Scaffold(body: Text('Suivi retrait'));
            },
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [httpClientProvider.overrideWithValue(client)],
          child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
    }

    setUp(() {
      onList = () async => jsonResponse([
        notifJson('n1', 'video_ready', 'Vidéo prête', videoId: 'v1'),
        notifJson('n2', 'payout_completed', 'Retrait reçu', payoutId: 'p1'),
        notifJson(
          'n3',
          'new_sale',
          'Nouvelle vente',
          videoId: 'v2',
          read: true,
        ),
      ]);
      onPatch = (_) async => jsonResponse({'message': 'ok'});
    });

    testWidgets('affiche les notifications, lues et non lues', (tester) async {
      await open(tester);
      expect(find.text('Vidéo prête'), findsOneWidget);
      expect(find.text('Retrait reçu'), findsOneWidget);
      expect(find.text('Nouvelle vente'), findsOneWidget);
      expect(find.byKey(const ValueKey('unread-dot')), findsNWidgets(2));
      expect(find.text('Tout lire'), findsOneWidget);
    });

    testWidgets('filtre « Non lues »', (tester) async {
      await open(tester);
      await tester.tap(find.text('Non lues'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle vente'), findsNothing);
      expect(find.text('Vidéo prête'), findsOneWidget);
    });

    testWidgets('liste vide', (tester) async {
      onList = () async => jsonResponse([]);
      await open(tester);
      expect(find.text('Aucune notification pour le moment'), findsOneWidget);
      expect(find.text('Tout lire'), findsNothing);
    });

    testWidgets('erreur de chargement visible avec réessai', (tester) async {
      onList = () async => jsonResponse({'detail': 'boom'}, 500);
      await open(tester);
      expect(
        find.text('Impossible de charger les notifications'),
        findsOneWidget,
      );
      onList = () async => jsonResponse([notifJson('n1', 'x', 'Revenue')]);
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Revenue'), findsOneWidget);
    });

    testWidgets('toucher une notification la marque lue et ouvre la vidéo', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Vidéo prête'));
      await tester.pumpAndSettle();
      expect(patches.single.url.path, '/api/v1/notifications/n1/read');
      expect(location, '/videos/v1');
      expect(find.text('Détail vidéo'), findsOneWidget);
    });

    testWidgets('une notification de retrait ouvre le suivi du retrait', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Retrait reçu'));
      await tester.pumpAndSettle();
      expect(location, '/payout/p1');
    });

    testWidgets('une notification déjà lue ne rappelle pas le serveur', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Nouvelle vente'));
      await tester.pumpAndSettle();
      expect(patches, isEmpty);
      expect(location, '/videos/v2');
    });

    testWidgets('« Tout marquer comme lu » appelle read-all', (tester) async {
      await open(tester);
      onList = () async => jsonResponse([
        notifJson('n1', 'video_ready', 'Vidéo prête', read: true),
      ]);
      await tester.tap(find.text('Tout lire'));
      await tester.pumpAndSettle();
      expect(patches.single.url.path, '/api/v1/notifications/read-all');
      expect(find.byKey(const ValueKey('unread-dot')), findsNothing);
      expect(find.text('Tout lire'), findsNothing);
    });

    testWidgets('échec du marquage : message d’erreur', (tester) async {
      onPatch = (_) async => jsonResponse({'detail': 'boom'}, 500);
      await open(tester);
      await tester.tap(find.text('Tout lire'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('unread-dot')), findsNWidgets(2));
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets(
      'échec du marquage en ouvrant : erreur signalée, destination ouverte, état relu',
      (tester) async {
        onPatch = (_) async => jsonResponse({'detail': 'boom'}, 500);
        await open(tester);
        final before = listCalls.length;
        await tester.tap(find.text('Vidéo prête'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(patches, hasLength(1));
        expect(listCalls.length, greaterThan(before));
        expect(location, '/videos/v1');
        await tester.pumpAndSettle(const Duration(seconds: 3));
      },
    );

    testWidgets('« Voir plus » demande la page suivante', (tester) async {
      onList = () async => jsonResponse([
        for (var i = 0; i < 100; i++) notifJson('n$i', 'x', 'Notif $i'),
      ]);
      await open(tester);
      expect(listCalls.last.queryParameters['limit'], '100');
      await tester.scrollUntilVisible(
        find.text('Voir plus'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Voir plus'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voir plus'));
      await tester.pumpAndSettle();
      expect(listCalls.last.queryParameters['limit'], '200');
    });
  });
}
