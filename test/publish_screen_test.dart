import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/features/auth/presentation/providers/auth_controller.dart';
import 'package:gnplay/features/creator/domain/video_upload_progress.dart';
import 'package:gnplay/features/creator/presentation/providers/creator_content_provider.dart';
import 'package:gnplay/features/profile/presentation/providers/current_user_provider.dart';
import 'package:gnplay/features/publish/presentation/local_video_player_provider.dart';
import 'package:gnplay/features/publish/presentation/screens/publish_screen.dart';
import 'package:gnplay/features/publish/presentation/upload_formatters.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:video_player/video_player.dart';

import 'support/api_test_support.dart';
import 'videos_support.dart'
    show
        FakePlayers,
        FakeVideoController,
        testUser,
        usePhoneScreen,
        settleToast;

/// Backend d'envoi simulé : `upload/init` découpe le fichier en parties de
/// [chunkSize] octets, R2 répond à chaque PUT avec un ETag.
class UploadApi {
  UploadApi({this.chunkSize = 4});

  final int chunkSize;
  int fileSize = 0;

  final List<String> calls = [];

  /// Numéros des parties reçues par R2 (PUT réussis), dans l'ordre.
  final List<int> putParts = [];

  /// Parties confirmées côté API.
  final Map<int, String> confirmed = {};
  List<Map<String, dynamic>>? completedParts;
  Map<String, dynamic>? initBody;
  int aborts = 0;

  /// Nombre des prochains `upload/init` qui échouent (503).
  int failInit = 0;

  /// Parties dont le PUT échoue (503) tant qu'elles sont dans l'ensemble.
  final Set<int> failingParts = {};

  /// Tant que cette porte est posée, les PUT attendent.
  Completer<void>? putGate;

  /// Parties dont le PUT reste suspendu (téléphone éteint en plein envoi)
  /// jusqu'à ce que [hangGate] soit libérée.
  final Set<int> hangingParts = {};

  /// Le serveur ne connaît plus l'envoi : la lecture des parties répond 404.
  bool uploadGone = false;

  /// Statut de la lecture des parties quand [uploadGone] (404 par défaut).
  int goneStatus = 404;

  /// La lecture des parties répond 400 « NoSuchUpload » (envoi expiré).
  bool noSuchUploadOnList = false;
  final Completer<void> hangGate = Completer();

  /// Réponses successives de `processing-status` (la dernière est répétée).
  List<Map<String, Object?>> processing = [
    {'status': 'ready', 'progress': 100},
  ];

  int count(String prefix) => calls.where((c) => c.startsWith(prefix)).length;

  int get totalParts => (fileSize / chunkSize).ceil();

  late final http.Client client = MockClient((request) async {
    final path = request.url.path;
    final key = '${request.method} $path';
    calls.add(key);

    if (request.url.host == 'r2.test') {
      final part = int.parse(path.split('part').last);
      final gate = putGate;
      if (gate != null) await gate.future;
      if (hangingParts.contains(part)) await hangGate.future;
      if (failingParts.contains(part)) {
        return http.Response('unavailable', 503);
      }
      putParts.add(part);
      return http.Response('', 200, headers: {'etag': '"etag-$part"'});
    }

    switch (key) {
      case 'POST /api/v1/auth/refresh-token':
        return jsonResponse({
          'access_token': 'access-token',
          'refresh_token': 'refresh-token',
          'token_type': 'bearer',
        });
      case 'POST /api/v1/videos/upload/init':
        if (failInit > 0) {
          failInit--;
          return jsonResponse({'detail': 'Service indisponible'}, 503);
        }
        initBody = bodyOf(request);
        fileSize = initBody!['file_size'] as int;
        return jsonResponse({
          'video_id': 'v1',
          'upload_id': 'up-1',
          'object_key': 'videos/u1/v1.mp4',
          'chunk_size': chunkSize,
          'total_parts': totalParts,
          'max_parallel_uploads': 3,
          'expires_in': 3600,
          'parts': [
            for (var i = 1; i <= totalParts; i++)
              {'part_number': i, 'url': 'https://r2.test/v1/part$i'},
          ],
        });
      case 'POST /api/v1/videos/upload/v1/parts/presign':
        final parts = (bodyOf(request)['parts'] as List).cast<int>();
        return jsonResponse({
          'parts': [
            for (final part in parts)
              {
                'part_number': part,
                'upload_url': 'https://r2.test/v1/part$part',
                'expires_in': 3600,
              },
          ],
        });
      case 'POST /api/v1/videos/upload/v1/parts/confirm':
        final body = bodyOf(request);
        confirmed[body['part_number'] as int] = body['etag'] as String;
        return jsonResponse({'status': 'confirmed'});
      case 'GET /api/v1/videos/upload/v1/parts':
        if (uploadGone || goneStatus != 404) {
          return jsonResponse({'detail': 'Not Found'}, goneStatus);
        }
        if (noSuchUploadOnList) {
          return jsonResponse({'detail': 'NoSuchUpload'}, 400);
        }
        final numbers = confirmed.keys.toList()..sort();
        return jsonResponse({
          'parts': [
            for (final n in numbers) {'part_number': n, 'etag': confirmed[n]},
          ],
        });
      case 'POST /api/v1/videos/upload/v1/complete':
        completedParts = (bodyOf(request)['parts'] as List)
            .cast<Map<String, dynamic>>();
        return jsonResponse({
          'message': 'Upload completed',
          'video_id': 'v1',
          'status': 'uploaded_waiting_r2_notification',
        }, 202);
      case 'POST /api/v1/videos/upload/v1/abort':
        aborts++;
        return jsonResponse({'message': 'Upload aborted successfully'});
      case 'GET /api/v1/videos/v1/processing-status':
        final next = processing.length > 1
            ? processing.removeAt(0)
            : processing.first;
        return jsonResponse({
          'video_id': 'v1',
          'attempts': 1,
          'error_message': null,
          ...next,
        });
      case 'GET /api/v1/videos/mine':
        return jsonResponse([]);
    }
    return jsonResponse({'detail': 'Not Found'}, 404);
  });
}

PlatformFile videoFile({String name = 'nuits_de-conakry.mp4', int size = 10}) =>
    PlatformFile(
      name: name,
      size: size,
      bytes: Uint8List.fromList(List.generate(size, (i) => i % 256)),
    );

Widget publishApp(UploadApi api, {PlatformFile? file, FakePlayers? players}) {
  final router = GoRouter(
    initialLocation: '/publish',
    routes: [
      GoRoute(path: '/publish', builder: (_, _) => const PublishScreen()),
      GoRoute(
        path: '/videos',
        builder: (_, _) => const Scaffold(body: Text('page /videos')),
        routes: [
          GoRoute(
            path: ':id',
            builder: (_, state) => Scaffold(
              body: Text('page /videos/${state.pathParameters['id']}'),
            ),
          ),
        ],
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      httpClientProvider.overrideWithValue(api.client),
      currentUserProvider.overrideWith((ref) async => testUser()),
      videoFilePickerProvider.overrideWithValue(
        () async => file ?? videoFile(),
      ),
      if (players != null)
        localVideoControllerFactoryProvider.overrideWithValue(
          (path) => players.factory(Uri.file(path)),
        ),
    ],
    child: MaterialApp.router(theme: AppTheme.dark, routerConfig: router),
  );
}

/// Étapes 1 et 2 : choisit le fichier, passe aux informations, rend la vidéo
/// gratuite et lance l'envoi.
Future<void> startFreeUpload(WidgetTester tester) async {
  await tester.tap(find.text('Choisir une vidéo'));
  await tester.pump();
  await tester.tap(find.text('Continuer'));
  await tester.pump();
  await tester.tap(find.text('Prix = 0'));
  await tester.pump();
  await tester.tap(find.text('Envoyer la vidéo'));
  await tester.pump();
}

Future<void> pumpFor(WidgetTester tester, Duration duration) async {
  const step = Duration(milliseconds: 100);
  for (var t = Duration.zero; t < duration; t += step) {
    await tester.pump(step);
  }
}

void main() {
  setUp(seedSession);

  testWidgets('aperçu local : lecture du fichier choisi avant l’envoi', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi();
    final players = FakePlayers();
    final file = PlatformFile(
      name: 'nuits.mp4',
      size: 10,
      path: '/tmp/nuits.mp4',
    );
    await tester.pumpWidget(publishApp(api, file: file, players: players));
    await tester.pump();
    expect(find.text('Voir l’aperçu'), findsNothing);

    await tester.tap(find.text('Choisir une vidéo'));
    await tester.pump();
    await tester.tap(find.text('Voir l’aperçu'));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(players.urls.single.path, '/tmp/nuits.mp4');
    expect(players.last!.initialized, isTrue);
    expect(players.last!.value.isPlaying, isTrue);
    expect(api.calls.any((c) => c.contains('upload')), isFalse);

    // Toucher la vidéo la met en pause.
    await tester.tap(find.byType(VideoPlayer));
    await tester.pump();
    expect(players.last!.value.isPlaying, isFalse);

    await tester.tap(find.bySemanticsLabel('Fermer l’aperçu'));
    await tester.pumpAndSettle();
    expect(players.last!.disposed, isTrue);
    expect(find.text('Voir l’aperçu'), findsOneWidget);
  });

  testWidgets('aperçu local : absent sans chemin de fichier ou si invalide', (
    tester,
  ) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(publishApp(UploadApi()));
    await tester.pump();
    await tester.tap(find.text('Choisir une vidéo'));
    await tester.pump();
    expect(find.text('nuits_de-conakry.mp4'), findsOneWidget);
    expect(find.text('Voir l’aperçu'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('aperçu local : message si le fichier ne peut pas être lu', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final players = FakePlayers()
      ..build = () => FakeVideoController(failInitialize: true);
    final file = PlatformFile(name: 'x.mp4', size: 10, path: '/tmp/x.mp4');
    await tester.pumpWidget(
      publishApp(UploadApi(), file: file, players: players),
    );
    await tester.pump();
    await tester.tap(find.text('Choisir une vidéo'));
    await tester.pump();
    await tester.tap(find.text('Voir l’aperçu'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(
      find.text('Impossible de lire cette vidéo sur cet appareil.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('parcours complet : sélection, informations, envoi, traitement', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()
      ..processing = [
        {'status': 'processing', 'progress': 40},
        {'status': 'ready', 'progress': 100},
      ];
    await tester.pumpWidget(publishApp(api));
    await tester.pump();

    expect(find.text('Étape 1 sur 4 · Sélection'), findsOneWidget);
    expect(find.text('Choisir une vidéo'), findsOneWidget);

    await tester.tap(find.text('Choisir une vidéo'));
    await tester.pump();
    expect(find.text('nuits_de-conakry.mp4'), findsOneWidget);
    expect(find.text('10 o'), findsOneWidget);

    await tester.tap(find.text('Continuer'));
    await tester.pump();
    expect(find.text('Étape 2 sur 4 · Informations'), findsOneWidget);
    // Titre déduit du nom de fichier, plus de champ miniature.
    expect(find.text('nuits de conakry'), findsOneWidget);
    expect(find.textContaining('Miniature'), findsNothing);

    // Prix obligatoire tant que « Gratuite » n'est pas choisie.
    await tester.tap(find.text('Envoyer la vidéo'));
    await tester.pump();
    expect(
      find.text('Indiquez un prix, ou choisissez « Gratuite ».'),
      findsOneWidget,
    );
    expect(api.count('POST /api/v1/videos/upload/init'), 0);

    await tester.enterText(find.byType(TextFormField).at(2), '15000');
    await tester.pump();
    expect(find.text('15 000'), findsOneWidget);

    await tester.tap(find.text('Envoyer la vidéo'));
    await tester.pump();
    await tester.pump();
    expect(api.initBody?['price'], 15000);
    expect(api.initBody?['title'], 'nuits de conakry');

    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(api.putParts..sort(), [1, 2, 3]);
    expect(api.completedParts, [
      {'PartNumber': 1, 'ETag': 'etag-1'},
      {'PartNumber': 2, 'ETag': 'etag-2'},
      {'PartNumber': 3, 'ETag': 'etag-3'},
    ]);

    expect(find.text('Étape 4 sur 4 · Traitement'), findsOneWidget);
    expect(find.text('Traitement en cours'), findsOneWidget);
    expect(find.text('40 % · vous pouvez fermer l’app'), findsOneWidget);
    expect(find.text('Traitement…'), findsOneWidget);

    await pumpFor(tester, const Duration(seconds: 3));
    expect(find.text('Vidéo prête'), findsOneWidget);

    await tester.tap(find.text('Terminer'));
    await tester.pump();
    await tester.pump();
    expect(find.text('page /videos/v1'), findsOneWidget);
    expect(find.text('Vidéo prête et publiée'), findsOneWidget);
    await settleToast(tester);
  });

  testWidgets('progression en octets pendant l’envoi, annulation confirmée', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi(chunkSize: 4 * 1024 * 1024)..putGate = Completer();
    await tester.pumpWidget(
      publishApp(api, file: videoFile(size: 10 * 1024 * 1024)),
    );
    await tester.pump();
    await startFreeUpload(tester);
    await tester.pump();

    expect(find.text('Étape 3 sur 4 · Envoi'), findsOneWidget);
    expect(find.text('Envoi en cours…'), findsOneWidget);
    expect(find.text('0 o sur 10 Mo'), findsOneWidget);
    // Plus d'« Annuler » en haut : l'annulation passe par le lien rouge.
    expect(find.text('Annuler'), findsNothing);

    // Refus dans la feuille : l'envoi continue.
    await tester.tap(find.text('Annuler l’envoi'));
    await tester.pumpAndSettle();
    expect(find.text('Annuler l’envoi ?'), findsOneWidget);
    await tester.tap(find.text('Continuer l’envoi'));
    await tester.pumpAndSettle();
    expect(api.aborts, 0);
    expect(find.text('Envoi en cours…'), findsOneWidget);

    await tester.tap(find.text('Annuler l’envoi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Annuler l’envoi').last);
    await tester.pump();
    await tester.pump();
    expect(api.aborts, 1);
    expect(find.text('Étape 1 sur 4 · Sélection'), findsOneWidget);
    expect(find.text('Envoi annulé'), findsOneWidget);
    api.putGate!.complete();
    await settleToast(tester);
  });

  testWidgets('quitter l’écran Publier par un lien ne coupe pas l’envoi', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()..putGate = Completer();
    await tester.pumpWidget(publishApp(api));
    await tester.pump();
    await startFreeUpload(tester);
    await tester.pump();
    expect(find.text('Étape 3 sur 4 · Envoi'), findsOneWidget);

    // Lien hors des onglets (ex. notification) : l'écran Publier disparaît.
    GoRouter.of(tester.element(find.byType(PublishScreen))).go('/videos');
    await pumpFor(tester, const Duration(seconds: 1));
    expect(find.byType(PublishScreen), findsNothing);

    api.putGate!.complete();
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(api.putParts..sort(), [1, 2, 3]);
    expect(api.completedParts, hasLength(3));
    expect(api.aborts, 0);

    // De retour sur Publier, l'état de l'envoi est toujours là.
    GoRouter.of(tester.element(find.text('page /videos'))).go('/publish');
    await pumpFor(tester, const Duration(milliseconds: 300));
    expect(find.text('Étape 4 sur 4 · Traitement'), findsOneWidget);
  });

  testWidgets('session expirée : l’envoi du compte précédent disparaît', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()..putGate = Completer();
    await tester.pumpWidget(publishApp(api));
    await pumpFor(tester, const Duration(milliseconds: 300));
    await startFreeUpload(tester);
    await tester.pump();
    expect(find.text('Étape 3 sur 4 · Envoi'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(PublishScreen)),
    );
    container.read(authControllerProvider.notifier).handleSessionExpired();
    await pumpFor(tester, const Duration(milliseconds: 300));

    expect(
      container.read(videoUploadControllerProvider).phase,
      UploadPhase.idle,
    );
    expect(find.text('Étape 3 sur 4 · Envoi'), findsNothing);
    api.putGate!.complete();
    await pumpFor(tester, const Duration(milliseconds: 300));
    expect(api.completedParts, isNull, reason: 'l’ancien envoi est abandonné');
  });

  testWidgets('un envoi interrompu reprend sans renvoyer les parties reçues', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()..failingParts.add(2);
    await tester.pumpWidget(publishApp(api));
    await tester.pump();
    await startFreeUpload(tester);
    // 3 tentatives pour la partie 2 (attentes de 2 s puis 4 s).
    await pumpFor(tester, const Duration(seconds: 7));

    expect(find.text('Envoi interrompu'), findsOneWidget);
    expect(find.text('Reprendre l’envoi'), findsOneWidget);
    expect(api.completedParts, isNull);
    expect(api.aborts, 0, reason: 'aucune suppression silencieuse');
    expect(api.confirmed.keys.toSet(), {1, 3});

    api.failingParts.clear();
    api.putParts.clear();
    await tester.tap(find.text('Reprendre l’envoi'));
    await pumpFor(tester, const Duration(milliseconds: 500));

    expect(api.count('GET /api/v1/videos/upload/v1/parts'), 1);
    expect(api.putParts, [2], reason: 'seule la partie manquante est renvoyée');
    expect(api.completedParts?.map((p) => p['PartNumber']), [1, 2, 3]);
    expect(api.count('POST /api/v1/videos/upload/init'), 1);
    expect(find.text('Vidéo prête'), findsOneWidget);
  });

  testWidgets('abandonner un envoi interrompu demande confirmation', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()..failingParts.add(1);
    await tester.pumpWidget(publishApp(api));
    await tester.pump();
    await startFreeUpload(tester);
    await pumpFor(tester, const Duration(seconds: 7));

    await tester.tap(find.text('Abandonner l’envoi'));
    await tester.pumpAndSettle();
    expect(find.text('Abandonner l’envoi ?'), findsOneWidget);
    await tester.tap(find.text('Abandonner'));
    await tester.pump();
    await tester.pump();

    expect(api.aborts, 1);
    expect(find.text('Étape 1 sur 4 · Sélection'), findsOneWidget);
    await settleToast(tester);
  });

  testWidgets('échec du traitement : message et accès à la fiche', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()
      ..processing = [
        {'status': 'failed', 'progress': 10},
      ];
    await tester.pumpWidget(publishApp(api));
    await tester.pump();
    await startFreeUpload(tester);
    await pumpFor(tester, const Duration(milliseconds: 500));

    expect(find.text('Le traitement a échoué'), findsOneWidget);
    expect(api.aborts, 0);
    await tester.tap(find.text('Voir la vidéo'));
    await tester.pump();
    await tester.pump();
    expect(find.text('page /videos/v1'), findsOneWidget);
  });

  testWidgets('échec de l’initialisation : bandeau et nouvel essai', (
    tester,
  ) async {
    usePhoneScreen(tester);
    final api = UploadApi()..failInit = 1;
    await tester.pumpWidget(publishApp(api));
    await tester.pump();
    await startFreeUpload(tester);
    await tester.pump();

    expect(find.text('Étape 2 sur 4 · Informations'), findsOneWidget);
    expect(find.text('Envoi impossible'), findsOneWidget);

    await tester.tap(find.text('Envoyer la vidéo'));
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(find.text('Vidéo prête'), findsOneWidget);
  });

  testWidgets('fichier trop lourd refusé dès la sélection', (tester) async {
    usePhoneScreen(tester);
    final api = UploadApi();
    // Exactement 2 Go : déjà refusé par le backend (colonne `Integer`).
    final big = PlatformFile(name: 'film.mov', size: 2 * 1024 * 1024 * 1024);
    await tester.pumpWidget(publishApp(api, file: big));
    // Laisse finir la restauration de session (refresh simulé).
    await pumpFor(tester, const Duration(milliseconds: 300));
    await tester.tap(find.text('Choisir une vidéo'));
    await tester.pump();

    expect(find.textContaining('La vidéo dépasse 2 Go'), findsOneWidget);
    await tester.tap(find.text('Continuer'));
    await tester.pump();
    expect(find.text('Étape 1 sur 4 · Sélection'), findsOneWidget);
  });

  group('formats', () {
    test('tailles, débit et temps restant en français', () {
      expect(formatFileSize(842 * 1024 * 1024), '842 Mo');
      expect(formatFileSize((1.4 * 1024 * 1024 * 1024).round()), '1,4 Go');
      expect(formatFileSize(2 * 1024 * 1024 * 1024), '2 Go');
      expect(formatFileSize((2.5 * 1024 * 1024).round()), '2,5 Mo');
      expect(formatFileSize(1500 * 1024 * 1024), '1,5 Go');
      expect(formatSpeed(2.4 * 1024 * 1024), '2,4 Mo/s');
      expect(formatSpeed(380 * 1024), '380 Ko/s');
      expect(
        formatRemaining(const Duration(seconds: 30)),
        'moins d’une minute restante',
      );
      expect(
        formatRemaining(const Duration(seconds: 150)),
        'environ 3 min restantes',
      );
      expect(
        formatRemaining(const Duration(minutes: 75)),
        'environ 1 h 15 restantes',
      );
    });

    test('saisie du prix groupée par milliers', () {
      const formatter = GroupedDigitsFormatter();
      final value = formatter.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '0015000a'),
      );
      expect(value.text, '15 000');
      expect(parseGroupedDigits(value.text), 15000);
      expect(parseGroupedDigits(''), isNull);
    });
  });
}
