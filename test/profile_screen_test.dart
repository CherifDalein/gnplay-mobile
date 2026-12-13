import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/features/profile/domain/profile_validation.dart';
import 'package:gnplay/features/profile/presentation/providers/current_user_provider.dart';
import 'package:gnplay/features/profile/presentation/screens/profile_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'creator_dashboard_support.dart';
import 'support/api_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProfileRules', () {
    test('nom : 6 caractères minimum', () {
      expect(ProfileRules.validateName('  '), isNotNull);
      expect(ProfileRules.validateName('Fatou'), isNotNull);
      expect(ProfileRules.validateName('Fatou Bah'), isNull);
    });

    test('identifiant : vide accepté seulement s’il n’existait pas', () {
      expect(ProfileRules.validatePageName(''), isNull);
      expect(ProfileRules.validatePageName('', current: 'mariama'), isNotNull);
    });

    test('identifiant : « @ » ignoré, caractères et longueur contrôlés', () {
      expect(
        ProfileRules.normalizePageName(' @mariama.films '),
        'mariama.films',
      );
      expect(ProfileRules.validatePageName('@mariama.films'), isNull);
      expect(ProfileRules.validatePageName('ab'), isNotNull);
      expect(ProfileRules.validatePageName('a' * 31), isNotNull);
      expect(ProfileRules.validatePageName('ma riama'), isNotNull);
      expect(ProfileRules.validatePageName('mariamé'), isNotNull);
    });

    test('bio : 300 caractères maximum', () {
      expect(ProfileRules.validateBio('a' * 300), isNull);
      expect(ProfileRules.validateBio('a' * 301), isNotNull);
    });

    test('avatar : format puis taille', () {
      expect(
        ProfileRules.validateAvatar(fileName: 'a.PNG', bytes: 1000),
        isNull,
      );
      expect(
        ProfileRules.validateAvatar(fileName: 'a.jpeg', bytes: 1000),
        isNull,
      );
      expect(
        ProfileRules.validateAvatar(fileName: 'a.gif', bytes: 1000),
        isNotNull,
      );
      expect(
        ProfileRules.validateAvatar(fileName: 'a', bytes: 1000),
        isNotNull,
      );
      expect(
        ProfileRules.validateAvatar(fileName: 'a.jpg', bytes: 0),
        isNotNull,
      );
      expect(
        ProfileRules.validateAvatar(
          fileName: 'a.jpg',
          bytes: ProfileRules.maxAvatarBytes + 1,
        ),
        contains('2 Mo'),
      );
      expect(
        ProfileRules.validateAvatar(
          fileName: 'a.jpg',
          bytes: ProfileRules.maxAvatarBytes,
        ),
        isNull,
      );
    });
  });

  group('ProfileScreen', () {
    late List<http.Request> patches;
    late Future<http.Response> Function(http.Request) onPatch;

    Future<void> open(
      WidgetTester tester, {
      Future<PickedImage?> Function()? pickImage,
    }) async {
      patches = [];
      usePhoneScreen(tester, height: 1000);
      final client = MockClient((request) async {
        if (request.method == 'PATCH' &&
            request.url.path == '/api/v1/users/me') {
          patches.add(request);
          return onPatch(request);
        }
        // Tableau de bord, soldes, notifications : tout échoue.
        return jsonResponse({'detail': 'boom'}, 500);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            httpClientProvider.overrideWithValue(client),
            currentUserProvider.overrideWith((ref) async => testUser()),
          ],
          child: MaterialApp(
            theme: AppTheme.dark,
            home: pickImage == null
                ? const ProfileScreen()
                : ProfileScreen(pickImage: pickImage),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.text('Informations personnelles'));
      await tester.pumpAndSettle();
    }

    // Le libellé est au-dessus du champ : on prend le champ de la même colonne.
    Finder field(String label) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(TextFormField),
    );

    setUp(() {
      GoogleFonts.config.allowRuntimeFetching = false;
      seedSession();
      onPatch = (_) async => jsonResponse(userJson());
    });

    testWidgets('s’affiche et permet de se déconnecter même si le tableau de '
        'bord échoue', (tester) async {
      await open(tester);

      expect(find.text('Mariama Diallo'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('Se déconnecter'), findsOneWidget);
    });

    testWidgets('360 px, police agrandie : aucun débordement', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);

      expect(tester.takeException(), isNull);
      expect(find.text('Informations personnelles'), findsOneWidget);
    });

    testWidgets('regroupé : mon compte, paramètres, pays et langue', (
      tester,
    ) async {
      await open(tester);

      expect(find.text('MON COMPTE'), findsOneWidget);
      expect(find.text('PARAMÈTRES'), findsOneWidget);
      expect(find.text('Informations personnelles'), findsOneWidget);
      expect(find.text('Pays et langue'), findsOneWidget);
      expect(find.text('Guinée · Français'), findsOneWidget);
      expect(find.text('Appareils connectés'), findsOneWidget);
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Réglages et sécurité'), findsOneWidget);
      // L'ancien raccourci vers l'accueil n'est plus une ligne de réglage.
      expect(find.text('Statistiques de la chaîne'), findsNothing);
    });

    testWidgets('nom trop court : message, aucun appel', (tester) async {
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Nom complet'), 'Fatou');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('au moins 6 caractères'), findsOneWidget);
      expect(patches, isEmpty);
    });

    testWidgets('identifiant invalide : message, aucun appel', (tester) async {
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Identifiant public'), 'ab');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('entre 3 et 30'), findsOneWidget);
      expect(patches, isEmpty);
    });

    testWidgets('n’envoie que les champs modifiés, sans « @ »', (tester) async {
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Identifiant public'), '@mariama.films');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(patches, hasLength(1));
      expect(bodyOf(patches.single), {'page_name': 'mariama.films'});
      expect(find.text('Modifier le profil'), findsNothing);
    });

    testWidgets('rien de modifié : on ferme sans appel', (tester) async {
      await open(tester);
      await openSheet(tester);

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(patches, isEmpty);
      expect(find.text('Modifier le profil'), findsNothing);
    });

    testWidgets('identifiant déjà pris (409) : erreur sur le champ', (
      tester,
    ) async {
      onPatch = (_) async => jsonResponse({'detail': 'Conflict'}, 409);
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Identifiant public'), 'mariama.films');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('déjà pris, essayez'), findsOneWidget);
      expect(find.text('Modifier le profil'), findsOneWidget);
    });

    testWidgets('erreur 500 sur l’identifiant : message global prudent', (
      tester,
    ) async {
      onPatch = (_) async => jsonResponse({'detail': 'Internal error'}, 500);
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Identifiant public'), 'mariama.films');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('peut-être déjà pris'), findsOneWidget);
      expect(find.textContaining('déjà pris, essayez'), findsNothing);
    });

    testWidgets('avatar refusé (format) : toast, aucun envoi', (tester) async {
      var uploads = 0;
      onPatch = (_) async => jsonResponse(userJson());
      await open(
        tester,
        pickImage: () async {
          uploads++;
          return (name: 'photo.gif', path: '/tmp/photo.gif');
        },
      );

      await tester.tap(find.byKey(const Key('profile-avatar')));
      await tester.pumpAndSettle();

      expect(uploads, 1);
      expect(find.textContaining('JPG ou PNG'), findsOneWidget);
    });

    testWidgets('autre erreur : message du serveur dans la feuille', (
      tester,
    ) async {
      onPatch = (_) async => jsonResponse({'detail': 'Boom'}, 500);
      await open(tester);
      await openSheet(tester);

      await tester.enterText(field('Bio'), 'Documentariste');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(find.textContaining('déjà pris'), findsNothing);
      expect(find.text('Modifier le profil'), findsOneWidget);
    });
  });
}
