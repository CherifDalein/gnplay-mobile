import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:gnplay/core/app_info.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/shared/widgets/design_system/gn_button.dart';
import 'package:gnplay/features/profile/presentation/screens/settings_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart';
import 'support/api_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la version affichée suit pubspec.yaml', () {
    final line = File(
      'pubspec.yaml',
    ).readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    final version = line.split(':').last.trim().split('+').first;
    expect(AppInfo.version, version);
  });

  group('SettingsScreen', () {
    late List<http.Request> logouts;
    String? location;

    Future<void> open(WidgetTester tester) async {
      logouts = [];
      location = null;
      seedSession();
      usePhoneScreen(tester, height: 1000);
      final client = MockClient((request) async {
        if (request.url.path == '/api/v1/auth/refresh-token') {
          return jsonResponse({
            'access_token': 'a2',
            'refresh_token': 'r2',
            'token_type': 'bearer',
          });
        }
        if (request.url.path == '/api/v1/auth/logout') {
          logouts.add(request);
          return jsonResponse({'message': 'ok'});
        }
        return jsonResponse({'detail': 'inconnu'}, 404);
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const SettingsScreen(),
          ),
          for (final path in ['/login', '/devices', '/notifications'])
            GoRoute(
              path: path,
              builder: (context, state) {
                location = path;
                return Scaffold(body: Text('page $path'));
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

    testWidgets('plus d’interrupteur inerte, version réelle affichée', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Mode sombre'), findsNothing);
      expect(find.textContaining('version ${AppInfo.version}'), findsOneWidget);
    });

    testWidgets('mène aux appareils et aux notifications', (tester) async {
      await open(tester);
      await tester.tap(find.text('Appareils connectés'));
      await tester.pumpAndSettle();
      expect(location, '/devices');
    });

    testWidgets('déconnexion de tous les appareils : confirmation requise', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Se déconnecter de tous les appareils'));
      await tester.pumpAndSettle();
      expect(logouts, isEmpty);

      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(logouts, isEmpty);
      expect(location, isNull);

      await tester.tap(find.text('Se déconnecter de tous les appareils'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(GnButton, 'Déconnecter'));
      await tester.pumpAndSettle();
      expect(logouts, hasLength(1));
      expect(bodyOf(logouts.single)['refresh_token'], isNull);
      expect(location, '/login');
    });

    testWidgets('déconnexion de cet appareil : révoque la session courante', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Se déconnecter de cet appareil'));
      await tester.pumpAndSettle();
      expect(bodyOf(logouts.single)['refresh_token'], 'r2');
      expect(location, '/login');
    });
  });
}
