import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/core/network/http_client_provider.dart';
import 'package:gnplay/features/auth/presentation/providers/auth_controller.dart';
import 'package:gnplay/features/auth/domain/user_read.dart';
import 'package:gnplay/features/creator/domain/video_upload_progress.dart';
import 'package:gnplay/features/creator/presentation/providers/creator_content_provider.dart';
import 'package:gnplay/features/profile/presentation/providers/current_user_provider.dart';
import 'package:gnplay/features/publish/data/pending_upload_store.dart';

import 'publish_screen_test.dart' show UploadApi;
import 'support/api_test_support.dart';
import 'videos_support.dart' show testUser;

/// L'application est fermée / le téléphone éteint pendant l'envoi : un
/// nouveau « processus » (nouveau conteneur) retrouve le brouillon.
void main() {
  late Directory dir;
  late File video;
  late Directory drafts;
  late PendingUploadStore store;

  List<String> draftFiles() => drafts.existsSync()
      ? drafts.listSync().map((e) => e.path.split('/').last).toList()
      : [];

  setUp(() {
    seedSession();
    dir = Directory.systemTemp.createTempSync('gnplay_pending');
    video = File('${dir.path}/nuits.mp4')
      ..writeAsBytesSync(List.generate(10, (i) => i));
    drafts = Directory('${dir.path}/support/pending_uploads');
    store = PendingUploadStore(directory: () async => drafts);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  ProviderContainer boot(UploadApi api, {Future<UserRead?>? user}) {
    final container = ProviderContainer(
      overrides: [
        httpClientProvider.overrideWithValue(api.client),
        pendingUploadStoreProvider.overrideWithValue(store),
        currentUserProvider.overrideWith(
          (ref) => user ?? Future.value(testUser()),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> signedIn(ProviderContainer container) async {
    container.listen(authControllerProvider, (_, _) {});
    while (container.read(authControllerProvider).valueOrNull == null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 300 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue, reason: 'condition jamais atteinte');
  }

  PlatformFile pickedFile() =>
      PlatformFile(name: 'nuits.mp4', size: 10, path: video.path);

  /// Envoi interrompu : les parties 1 et 3 sont reçues, la 2 reste suspendue,
  /// puis tout s'arrête (conteneur détruit).
  Future<void> interruptedUpload(UploadApi api) async {
    api.hangingParts.add(2);
    final first = boot(api);
    await signedIn(first);
    final controller = first.read(videoUploadControllerProvider.notifier);
    unawaited(
      controller.uploadFile(
        file: pickedFile(),
        title: 'Nuits de Conakry',
        description: '',
        price: 0,
      ),
    );
    await until(() => api.confirmed.length == 2);
    first.dispose();
    api.hangGate.complete();
    // Laisse finir le PUT resté suspendu de l'ancien « processus ».
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  test(
    'le brouillon survit à la fermeture et reprend où il s’était arrêté',
    () async {
      final api = UploadApi();
      await interruptedUpload(api);
      expect(api.confirmed.keys.toSet(), {1, 3});
      expect(api.aborts, 0);
      expect(await store.read(), isNotNull);

      api.putParts.clear();
      final second = boot(api);
      await signedIn(second);
      // Rien ne repart tout seul : le brouillon attend le choix du créateur.
      await until(
        () => second.read(videoUploadControllerProvider).uploadedParts == 2,
      );
      var state = second.read(videoUploadControllerProvider);
      expect(state.phase, UploadPhase.failed);
      expect(state.canResume, isTrue);
      expect(state.title, 'Nuits de Conakry');
      expect(state.uploadFraction, closeTo(0.6, 0.01));
      expect(api.putParts, isEmpty);

      await second.read(videoUploadControllerProvider.notifier).resume();
      await until(
        () =>
            second.read(videoUploadControllerProvider).phase ==
            UploadPhase.ready,
      );
      expect(api.putParts, [
        2,
      ], reason: 'seule la partie manquante est renvoyée');
      expect(api.completedParts?.map((p) => p['PartNumber']), [1, 2, 3]);
      expect(api.count('POST /api/v1/videos/upload/init'), 1);
      await until(() => draftFiles().isEmpty);
      expect(await store.read(), isNull);
    },
  );

  test(
    'abandonner le brouillon le supprime du serveur et de l’appareil',
    () async {
      final api = UploadApi();
      await interruptedUpload(api);
      final second = boot(api);
      await signedIn(second);
      await until(() => second.read(videoUploadControllerProvider).canResume);

      await second.read(videoUploadControllerProvider.notifier).cancel();
      expect(api.aborts, 1);
      expect(
        second.read(videoUploadControllerProvider).phase,
        UploadPhase.idle,
      );
      await until(() => draftFiles().isEmpty);
      expect(await store.read(), isNull);
    },
  );

  test('le brouillon d’un autre compte n’est pas proposé', () async {
    final api = UploadApi();
    await interruptedUpload(api);
    final copyPath = (await store.read())!.filePath;
    await store.save(
      PendingUpload(
        userId: 'autre-compte',
        videoId: 'v1',
        uploadId: 'up-1',
        chunkSize: 4,
        totalParts: 3,
        filePath: copyPath,
        fileName: 'nuits.mp4',
        fileSize: 10,
        title: 'Autre',
      ),
    );
    final second = boot(api);
    await signedIn(second);
    second.read(videoUploadControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(second.read(videoUploadControllerProvider).phase, UploadPhase.idle);
    await until(() => draftFiles().isEmpty);
    expect(await store.read(), isNull);
  });

  test('envoi disparu côté serveur (404) : le brouillon est oublié', () async {
    final api = UploadApi();
    await interruptedUpload(api);
    // Le serveur ne connaît plus cet envoi.
    final lost = UploadApi()..uploadGone = true;
    final second = boot(lost);
    await signedIn(second);
    second.read(videoUploadControllerProvider);
    await until(() {
      return lost.calls.contains('GET /api/v1/videos/upload/v1/parts');
    });
    await until(
      () =>
          second.read(videoUploadControllerProvider).phase == UploadPhase.idle,
    );
    await until(() => draftFiles().isEmpty);
    expect(await store.read(), isNull);
  });

  test(
    'fichier disparu : la reprise l’explique, sans rien supprimer',
    () async {
      final api = UploadApi();
      await interruptedUpload(api);
      for (final f in drafts.listSync()) {
        f.deleteSync();
      }
      final second = boot(api);
      await signedIn(second);
      await until(() => second.read(videoUploadControllerProvider).canResume);

      await second.read(videoUploadControllerProvider.notifier).resume();
      final state = second.read(videoUploadControllerProvider);
      expect(state.phase, UploadPhase.failed);
      expect(state.canResume, isTrue);
      expect(
        (state.error as Object).toString(),
        contains('n’est plus disponible'),
      );
      expect(api.aborts, 0);
    },
  );

  test(
    'compte connu tardivement : le brouillon apparaît dès qu’il l’est',
    () async {
      final api = UploadApi();
      await interruptedUpload(api);
      final late = Completer<UserRead?>();
      final second = boot(api, user: late.future);
      await signedIn(second);
      second.read(videoUploadControllerProvider);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        second.read(videoUploadControllerProvider).phase,
        UploadPhase.idle,
      );

      late.complete(testUser());
      await until(() => second.read(videoUploadControllerProvider).canResume);
      expect(
        second.read(videoUploadControllerProvider).title,
        'Nuits de Conakry',
      );
    },
  );

  test('410 : envoi expiré, le brouillon est oublié', () async {
    final api = UploadApi();
    await interruptedUpload(api);
    final expired = UploadApi()..goneStatus = 410;
    final second = boot(expired);
    await signedIn(second);
    second.read(videoUploadControllerProvider);
    await until(() => expired.count('GET /api/v1/videos/upload/v1/parts') == 1);
    await until(() => draftFiles().isEmpty);
    expect(await store.read(), isNull);
    expect(second.read(videoUploadControllerProvider).phase, UploadPhase.idle);
  });

  test('400 NoSuchUpload à la reprise : plus rien à reprendre', () async {
    final api = UploadApi();
    await interruptedUpload(api);
    final second = boot(api);
    await signedIn(second);
    await until(() => second.read(videoUploadControllerProvider).canResume);
    api.noSuchUploadOnList = true;
    await second.read(videoUploadControllerProvider.notifier).resume();
    final state = second.read(videoUploadControllerProvider);
    expect(state.phase, UploadPhase.failed);
    expect(state.canResume, isFalse);
    await until(() => draftFiles().isEmpty);
  });

  test('double appui sur « Reprendre » : une seule reprise', () async {
    final api = UploadApi();
    await interruptedUpload(api);
    api.putParts.clear();
    final second = boot(api);
    await signedIn(second);
    await until(() => second.read(videoUploadControllerProvider).canResume);
    final controller = second.read(videoUploadControllerProvider.notifier);
    final listBefore = api.count('GET /api/v1/videos/upload/v1/parts');

    await Future.wait([controller.resume(), controller.resume()]);
    await until(
      () =>
          second.read(videoUploadControllerProvider).phase == UploadPhase.ready,
    );
    expect(api.count('GET /api/v1/videos/upload/v1/parts') - listBefore, 1);
    expect(api.putParts, [2]);
    expect(api.count('POST /api/v1/videos/upload/v1/complete'), 1);
  });

  test('sans copie possible, pas de brouillon mais l’envoi continue', () async {
    final api = UploadApi();
    // Dossier support inutilisable : un fichier occupe son emplacement.
    File('${dir.path}/support').createSync(recursive: true);
    final container = boot(api);
    await signedIn(container);
    await container
        .read(videoUploadControllerProvider.notifier)
        .uploadFile(file: pickedFile(), title: 'T', description: '', price: 0);
    await until(
      () =>
          container.read(videoUploadControllerProvider).phase ==
          UploadPhase.ready,
    );
    expect(api.completedParts, hasLength(3));
    expect(await store.read(), isNull);
    expect(
      video.existsSync(),
      isTrue,
      reason: 'l’original n’est jamais touché',
    );
  });
}
