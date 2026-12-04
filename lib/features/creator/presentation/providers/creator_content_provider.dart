import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/repositories.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../auth/presentation/providers/token_storage_provider.dart';
import '../../../profile/presentation/providers/current_user_provider.dart';
import '../../../publish/data/pending_upload_store.dart';
import '../../../publish/data/upload_repository.dart';
import '../../../videos/data/video_repository.dart';
import '../../domain/video_analytics.dart';
import '../../domain/video_playback_access.dart';
import '../../domain/video_upload_init_response.dart';
import '../../domain/video_upload_progress.dart';
import '../../domain/video_with_stats.dart';
import 'creator_dashboard_provider.dart';

final creatorVideosProvider = FutureProvider.autoDispose<List<VideoWithStats>>((
  ref,
) async {
  // Une vidéo supprimée reste en base (soft-delete) si elle a été achetée :
  // elle ne doit plus apparaître dans l'espace du créateur.
  final videos = await ref.watch(videoRepositoryProvider).listMyVideos();
  return [
    for (final video in videos)
      if (!video.isDeleted) video,
  ];
});

/// Résout une vidéo par id depuis la liste déjà chargée par
/// [creatorVideosProvider]. Pendant un rafraîchissement (tirer pour actualiser,
/// sondage, retour sur l'écran) la valeur précédente est conservée : l'écran
/// garde son contenu au lieu de repasser par un chargement plein écran.
///
/// - données : la vidéo, ou `null` si elle n'existe plus dans la liste (ex.
///   supprimée ailleurs) ;
/// - erreur / chargement : uniquement tant qu'aucune liste n'a été chargée.
///
/// Pour savoir si un rafraîchissement a échoué, observer aussi
/// [creatorVideosProvider] (`hasError && hasValue`).
final videoByIdProvider = Provider.autoDispose
    .family<AsyncValue<VideoWithStats?>, String>((ref, videoId) {
      final state = ref.watch(creatorVideosProvider);
      final videos = state.valueOrNull;
      if (videos != null) {
        for (final video in videos) {
          if (video.id == videoId) return AsyncData(video);
        }
        return const AsyncData(null);
      }
      return state.hasError
          ? AsyncError(state.error!, state.stackTrace ?? StackTrace.current)
          : const AsyncLoading();
    });

final videoAnalyticsProvider = FutureProvider.autoDispose
    .family<VideoAnalytics, String>((ref, videoId) {
      return ref.watch(videoRepositoryProvider).loadVideoAnalytics(videoId);
    });

/// Session de lecture de la vidéo complète (`playback-session`, valable 2 h).
///
/// L'enregistrement de l'appareil au login (voir AuthController) est
/// best-effort et non bloquant : s'il n'a pas eu le temps de se terminer
/// (ou a échoué transitoirement) avant que l'utilisateur ouvre une vidéo,
/// la session de lecture est refusée avec « device not registered ». Plutôt
/// que de faire échouer la lecture pour une simple question de timing, on
/// (ré)enregistre explicitement l'appareil une fois puis on retente.
///
/// Rafraîchir ce provider (`ref.refresh`) crée une nouvelle session : c'est
/// ainsi que le lecteur renouvelle un jeton arrivé à expiration.
final videoPlaybackAccessProvider = FutureProvider.autoDispose
    .family<VideoPlaybackAccess, String>((ref, videoId) async {
      final repository = ref.read(videoRepositoryProvider);
      try {
        return await repository.createPlaybackSession(videoId);
      } on ApiException catch (error) {
        final isUnregisteredDevice =
            error.statusCode == 403 && error.serverSays('device');
        if (!isUnregisteredDevice) rethrow;

        // Le backend désactive au besoin l'appareil le plus ancien pour faire
        // de la place : l'enregistrement ne bloque plus à 3 appareils.
        final deviceId = await ref
            .read(tokenStorageProvider)
            .readOrCreateDeviceId();
        await ref
            .read(deviceRepositoryProvider)
            .registerDevice(deviceId: deviceId);
        return repository.createPlaybackSession(videoId);
      }
    });

/// Vidéos dont une action (publication, édition, suppression, relance) est en
/// cours. Chaque carte lit uniquement son propre identifiant.
final videoMutationControllerProvider =
    StateNotifierProvider<VideoMutationController, VideoMutationState>(
      (ref) => VideoMutationController(ref),
    );

/// Pas d'`autoDispose` : l'envoi doit survivre à la fermeture de l'écran
/// Publier (lien hors des onglets, ex. une notification). Détruit, le
/// contrôleur arrêtait l'envoi sans un mot.
final videoUploadControllerProvider =
    StateNotifierProvider<VideoUploadController, VideoUploadProgress>((ref) {
      // Reconstruit (donc remis à zéro) à chaque connexion ou déconnexion, quelle
      // qu'en soit la cause : déconnexion volontaire, session expirée, etc.
      // Seule la présence d'une session compte : le renouvellement du jeton ne
      // doit pas interrompre un envoi.
      ref.watch(authControllerProvider.select((s) => s.valueOrNull != null));
      return VideoUploadController(ref);
    });

class VideoMutationState {
  const VideoMutationState({this.busyVideoIds = const {}});

  final Set<String> busyVideoIds;

  bool isBusy(String videoId) => busyVideoIds.contains(videoId);
}

/// Actions du créateur sur ses vidéos. Chaque méthode lève l'[ApiException] du
/// serveur en cas d'échec (l'écran choisit où l'afficher : toast, feuille…) et
/// ignore l'appel (en renvoyant `false`) si la même vidéo est déjà en cours de
/// modification. Elles renvoient `true` quand l'action a bien été exécutée.
class VideoMutationController extends StateNotifier<VideoMutationState> {
  VideoMutationController(this._ref) : super(const VideoMutationState());

  final Ref _ref;

  /// Publie ou masque une vidéo prête.
  Future<bool> setPublished(VideoWithStats video, bool isPublished) {
    return _run(
      video.id,
      () => _ref
          .read(videoRepositoryProvider)
          .updateVideo(video.id, isPublished: isPublished),
    );
  }

  /// Modifie titre, description et/ou prix (seuls les champs fournis sont
  /// envoyés).
  Future<bool> updateDetails({
    required String videoId,
    String? title,
    String? description,
    int? price,
  }) {
    return _run(
      videoId,
      () => _ref
          .read(videoRepositoryProvider)
          .updateVideo(
            videoId,
            title: title,
            description: description,
            price: price,
          ),
    );
  }

  /// Supprime la vidéo (définitivement si jamais achetée, sinon retrait du
  /// catalogue). N'attend pas le rechargement de la liste : l'écran de détail
  /// se ferme aussitôt.
  Future<bool> deleteVideo(String videoId) {
    return _run(
      videoId,
      () => _ref.read(videoRepositoryProvider).deleteVideo(videoId),
      waitForList: false,
    );
  }

  /// Relance le transcodage d'une vidéo en échec. Un 409 signifie que la
  /// vidéo n'est plus en échec (liste périmée), un 503 que la mise en file a
  /// échoué : dans les deux cas la liste est rechargée pour refléter l'état réel.
  Future<bool> retryTranscode(String videoId) {
    return _run(
      videoId,
      () => _ref.read(videoRepositoryProvider).retryTranscode(videoId),
      refreshOnFailure: (error) =>
          error.statusCode == 409 || error.statusCode == 503,
    );
  }

  Future<bool> _run(
    String videoId,
    Future<void> Function() action, {
    bool waitForList = true,
    bool Function(ApiException error)? refreshOnFailure,
  }) async {
    if (state.isBusy(videoId)) return false;
    _setBusy(videoId, true);
    // L'état « occupé » n'est levé qu'après le rechargement de la liste : la
    // carte ne retrouve son interrupteur qu'avec les données à jour.
    try {
      try {
        await action();
      } on ApiException catch (error) {
        if (mounted && (refreshOnFailure?.call(error) ?? false)) {
          _invalidateVideoData(videoId);
        }
        rethrow;
      }
      if (!mounted) return true;
      _invalidateVideoData(videoId);
      if (waitForList) {
        try {
          await _ref.read(creatorVideosProvider.future);
        } catch (_) {
          // Échec du rechargement : l'écran affiche l'erreur d'actualisation.
        }
      }
      return true;
    } finally {
      _setBusy(videoId, false);
    }
  }

  void _setBusy(String videoId, bool busy) {
    if (!mounted) return;
    final ids = {...state.busyVideoIds};
    busy ? ids.add(videoId) : ids.remove(videoId);
    state = VideoMutationState(busyVideoIds: ids);
  }

  void _invalidateVideoData(String videoId) {
    _ref.invalidate(creatorVideosProvider);
    _ref.invalidate(videoAnalyticsProvider(videoId));
    _ref.invalidate(creatorDashboardProvider);
  }
}

const _maxParallelUploads = 3;
const _maxPartAttempts = 3;
const _processingPollInterval = Duration(seconds: 3);

/// Le backend refuse de pré-signer plus de 100 parties par appel.
const _maxPresignBatch = 100;

/// Au-delà, on arrête de suivre le traitement dans l'écran : il continue côté
/// serveur et la vidéo apparaîtra dans « Mes vidéos » une fois prête.
const _processingWatchLimit = Duration(minutes: 30);

/// Envoi en cours ou interrompu : tout ce qu'il faut pour reprendre sans
/// renvoyer les parties déjà reçues par le serveur.
class _UploadSession {
  _UploadSession({
    required this.file,
    required this.videoId,
    required this.uploadId,
    required this.chunkSize,
    required List<UploadPartTarget> parts,
  }) : partNumbers = [for (final part in parts) part.partNumber],
       urls = {for (final part in parts) part.partNumber: part.uploadUrl};

  /// Session retrouvée après un redémarrage : pas d'URL (elles sont
  /// redemandées à la reprise) ni de partie confirmée connue (relue chez le
  /// serveur).
  _UploadSession.restored(PendingUpload pending)
    : file = PlatformFile(
        name: pending.fileName,
        size: pending.fileSize,
        path: pending.filePath,
      ),
      videoId = pending.videoId,
      uploadId = pending.uploadId,
      chunkSize = pending.chunkSize,
      partNumbers = [for (var i = 1; i <= pending.totalParts; i++) i],
      urls = {};

  /// Remplacé par la copie du dossier support une fois le brouillon créé.
  PlatformFile file;
  final String videoId;
  final String uploadId;
  final int chunkSize;
  final List<int> partNumbers;

  /// URL pré-signée de chaque partie (renouvelée à la reprise).
  final Map<int, String> urls;

  /// Parties confirmées côté serveur, avec leur ETag.
  final Map<int, String> confirmed = {};

  int partSize(int partNumber) {
    final start = (partNumber - 1) * chunkSize;
    return math.max(0, math.min(chunkSize, file.size - start));
  }

  int get confirmedBytes =>
      confirmed.keys.fold(0, (sum, part) => sum + partSize(part));

  List<int> get missingParts => [
    for (final part in partNumbers)
      if (!confirmed.containsKey(part)) part,
  ];
}

class VideoUploadController extends StateNotifier<VideoUploadProgress> {
  VideoUploadController(this._ref) : super(const VideoUploadProgress()) {
    unawaited(_restorePending());
    // Le compte peut n'être connu qu'après la création du contrôleur (au
    // démarrage, `GET /users/me` n'a pas encore répondu) : on retente dès
    // qu'il est là, ou s'il change.
    _ref.listen<AsyncValue<Object?>>(currentUserProvider, (_, next) {
      if (next.valueOrNull != null) unawaited(_restorePending());
    });
  }

  bool _restoring = false;

  final Ref _ref;

  /// Incrémenté à chaque envoi et à chaque annulation : les tâches d'un envoi
  /// abandonné le voient et s'arrêtent au lieu d'écraser le nouvel état.
  int _generation = 0;

  /// Envoi pas encore finalisé ; conservé après un échec pour la reprise.
  _UploadSession? _session;

  bool _isCurrent(int generation) => mounted && generation == _generation;

  PendingUploadStore get _store => _ref.read(pendingUploadStoreProvider);

  Future<String?> _currentUserId() async {
    try {
      return (await _ref.read(currentUserProvider.future))?.id;
    } catch (_) {
      return null;
    }
  }

  /// Le serveur ne connaît plus cet envoi (404, 410 ou « NoSuchUpload ») :
  /// il n'y a plus rien à reprendre.
  bool _isUploadGone(Object error) =>
      error is ApiException &&
      (error.statusCode == 404 ||
          error.statusCode == 410 ||
          error.serverSays('NoSuchUpload'));

  /// Retrouve un envoi interrompu par la fermeture de l'app ou l'extinction du
  /// téléphone : il réapparaît comme un brouillon à relancer (rien ne repart
  /// tout seul), avec sa progression côté serveur. Sans effet tant que le
  /// compte n'est pas connu ; relancé quand il l'est.
  Future<void> _restorePending() async {
    if (_restoring || _session != null || state.phase != UploadPhase.idle) {
      return;
    }
    _restoring = true;
    try {
      await _restore();
    } finally {
      _restoring = false;
    }
  }

  Future<void> _restore() async {
    final generation = _generation;
    final pending = await _store.read();
    if (pending == null || !_isCurrent(generation)) return;
    final userId = (await _currentUserId());
    if (userId == null || !_isCurrent(generation)) return;
    if (userId != pending.userId) {
      // Brouillon d'un autre compte : oublié, copie de la vidéo comprise.
      await _store.clear();
      return;
    }
    if (state.phase != UploadPhase.idle) return;

    final session = _UploadSession.restored(pending);
    _session = session;
    state = VideoUploadProgress(
      phase: UploadPhase.failed,
      failedAt: UploadPhase.uploadingParts,
      canResume: true,
      videoId: pending.videoId,
      title: pending.title.isEmpty ? pending.fileName : pending.title,
      totalParts: pending.totalParts,
      totalBytes: pending.fileSize,
      error: const ApiException(
        'L’envoi a été interrompu (application fermée ou téléphone éteint).',
        kind: ApiErrorKind.unexpected,
      ),
    );

    // Progression réelle, si le réseau répond.
    try {
      final parts = await _ref
          .read(uploadRepositoryProvider)
          .listConfirmedParts(pending.videoId);
      if (!_isCurrent(generation) || state.phase != UploadPhase.failed) return;
      for (final part in parts) {
        if (part.etag.isNotEmpty) {
          session.confirmed[part.partNumber] = part.etag;
        }
      }
      state = state.copyWith(
        phase: UploadPhase.failed,
        failedAt: UploadPhase.uploadingParts,
        canResume: true,
        error: state.error,
        uploadedParts: session.confirmed.length,
        uploadedBytes: session.confirmedBytes,
      );
    } catch (error) {
      if (_isUploadGone(error)) {
        if (!_isCurrent(generation)) return;
        _session = null;
        unawaited(_store.clear());
        state = const VideoUploadProgress();
      }
      // Autre erreur (hors-ligne) : le brouillon reste, sans pourcentage.
    }
  }

  Future<void> _persist(PendingUpload? pending) async {
    if (pending == null) return;
    await _store.save(pending);
  }

  void _update(int generation, VideoUploadProgress next) {
    if (_isCurrent(generation)) state = next;
  }

  Future<void> uploadFile({
    required PlatformFile file,
    required String title,
    required String description,
    required int price,
  }) async {
    final generation = ++_generation;
    _session = null;
    state = VideoUploadProgress(
      phase: UploadPhase.initializing,
      totalBytes: file.size,
    );
    final uploads = _ref.read(uploadRepositoryProvider);

    final VideoUploadInitResponse init;
    try {
      init = await uploads.init(
        filename: file.name,
        fileSize: file.size,
        mimeType: _mimeTypeFor(file.extension),
        title: title,
        description: description,
        price: price,
      );
    } catch (error) {
      _update(
        generation,
        state.copyWith(
          phase: UploadPhase.failed,
          error: error,
          failedAt: UploadPhase.initializing,
        ),
      );
      return;
    }

    if (!_isCurrent(generation)) {
      // Annulé pendant l'initialisation : la vidéo vient d'être créée côté
      // serveur, on ne la laisse pas traîner à l'état « envoi ».
      if (init.videoId.isNotEmpty) unawaited(_abortQuietly(init.videoId));
      return;
    }
    if (init.videoId.isEmpty || init.uploadId.isEmpty || init.parts.isEmpty) {
      _update(
        generation,
        state.copyWith(
          phase: UploadPhase.failed,
          failedAt: UploadPhase.initializing,
          error: const ApiException(
            'Réponse d’initialisation d’envoi invalide.',
            kind: ApiErrorKind.unexpected,
          ),
        ),
      );
      return;
    }

    final session = _UploadSession(
      file: file,
      videoId: init.videoId,
      uploadId: init.uploadId,
      chunkSize: init.chunkSize,
      parts: init.parts,
    );
    _session = session;
    state = state.copyWith(title: title);
    // Brouillon conservé sur l'appareil, dès l'initialisation : reprenable même
    // si l'app est fermée. Impossible sans chemin de fichier (contenu en
    // mémoire seulement).
    final path = file.path;
    if (path != null) {
      final userId = await _currentUserId();
      if (userId != null && _isCurrent(generation)) {
        final draft = PendingUpload(
          userId: userId,
          videoId: init.videoId,
          uploadId: init.uploadId,
          chunkSize: init.chunkSize,
          totalParts: init.parts.length,
          filePath: path,
          fileName: file.name,
          fileSize: file.size,
          title: title,
        );
        await _persist(draft);
        // Le fichier choisi est dans un cache que le système peut vider : on
        // en garde une copie dans le dossier support de l'app.
        final copy = await _store.copyVideo(path, init.videoId);
        if (!_isCurrent(generation)) {
          unawaited(_store.clear());
          return;
        }
        if (copy != null) {
          session.file = PlatformFile(
            name: file.name,
            size: file.size,
            path: copy,
          );
          await _persist(draft.withFilePath(copy));
        } else {
          // Copie impossible (disque plein) : pas de brouillon fiable.
          await _store.clear();
        }
      }
    }
    if (!_isCurrent(generation)) return;
    await _transfer(generation, session);
  }

  /// Reprend un envoi interrompu : relit les parties reçues par le serveur,
  /// renouvelle les URLs des parties manquantes et n'envoie que celles-ci.
  Future<void> resume() async {
    final session = _session;
    if (session == null || state.phase != UploadPhase.failed) return;
    final generation = ++_generation;
    final uploads = _ref.read(uploadRepositoryProvider);
    state = state.copyWith(
      phase: UploadPhase.resuming,
      bytesPerSecond: () => null,
    );

    try {
      await _checkFileAvailable(session.file);
      final serverParts = await uploads.listConfirmedParts(session.videoId);
      for (final part in serverParts) {
        if (part.etag.isNotEmpty) {
          session.confirmed[part.partNumber] = part.etag;
        }
      }
      final missing = session.missingParts;
      for (var i = 0; i < missing.length; i += _maxPresignBatch) {
        final batch = missing.sublist(
          i,
          math.min(i + _maxPresignBatch, missing.length),
        );
        final fresh = await uploads.presignParts(
          session.videoId,
          uploadId: session.uploadId,
          partNumbers: batch,
        );
        for (final part in fresh) {
          if (part.uploadUrl.isNotEmpty) {
            session.urls[part.partNumber] = part.uploadUrl;
          }
        }
      }
    } catch (error) {
      _fail(generation, error);
      return;
    }
    if (!_isCurrent(generation)) return;
    await _transfer(generation, session);
  }

  /// Après un redémarrage, le fichier a pu être supprimé ou remplacé (cache
  /// vidé, vidéo modifiée) : on le vérifie avant de relancer l'envoi.
  Future<void> _checkFileAvailable(PlatformFile file) async {
    final path = file.path;
    if (file.bytes != null || path == null) return;
    final target = File(path);
    if (!await target.exists() || await target.length() != file.size) {
      throw const ApiException(
        'Le fichier vidéo n’est plus disponible sur l’appareil. '
        'Abandonnez cet envoi et choisissez de nouveau la vidéo.',
        kind: ApiErrorKind.unexpected,
      );
    }
  }

  /// Envoie les parties manquantes de [session], finalise puis suit le
  /// traitement.
  Future<void> _transfer(int generation, _UploadSession session) async {
    final uploads = _ref.read(uploadRepositoryProvider);
    final videos = _ref.read(videoRepositoryProvider);

    try {
      _update(
        generation,
        state.copyWith(
          phase: UploadPhase.uploadingParts,
          totalParts: session.partNumbers.length,
          uploadedParts: session.confirmed.length,
          totalBytes: session.file.size,
          uploadedBytes: session.confirmedBytes,
          bytesPerSecond: () => null,
          videoId: session.videoId,
        ),
      );

      await _uploadParts(
        generation: generation,
        repository: uploads,
        session: session,
      );
      if (!_isCurrent(generation)) return;

      _update(generation, state.copyWith(phase: UploadPhase.finalizing));
      final ordered = session.confirmed.keys.toList()..sort();
      await uploads.complete(
        session.videoId,
        uploadId: session.uploadId,
        parts: [
          for (final partNumber in ordered)
            (partNumber: partNumber, etag: session.confirmed[partNumber]!),
        ],
      );
      if (!_isCurrent(generation)) return;
      // À partir d'ici la vidéo existe pour de bon : une annulation ne doit
      // plus la supprimer, et il n'y a plus rien à reprendre.
      _session = null;
      unawaited(_store.clear());
      _ref.invalidate(creatorVideosProvider);

      _update(
        generation,
        state.copyWith(phase: UploadPhase.processing, processingPercent: 0),
      );
      final finished = await _watchProcessing(
        generation,
        videos,
        session.videoId,
      );
      if (!_isCurrent(generation)) return;

      _update(
        generation,
        state.copyWith(
          phase: finished
              ? UploadPhase.ready
              : UploadPhase.processingInBackground,
          processingPercent: finished ? 100 : state.processingPercent,
        ),
      );
      _ref.invalidate(creatorVideosProvider);
      _ref.invalidate(creatorDashboardProvider);
    } catch (error) {
      _fail(generation, error);
    }
  }

  void _fail(int generation, Object error) {
    if (!_isCurrent(generation)) return;
    final session = _session;
    // 404 : la vidéo ou sa session d'envoi n'existe plus côté serveur, il n'y
    // a plus rien à reprendre.
    final gone = _isUploadGone(error);
    if (gone) {
      _session = null;
      unawaited(_store.clear());
    }
    state = state.copyWith(
      phase: UploadPhase.failed,
      error: error,
      failedAt: state.phase,
      canResume: session != null && !gone,
      bytesPerSecond: () => null,
    );
  }

  Future<void> _uploadParts({
    required int generation,
    required UploadRepository repository,
    required _UploadSession session,
  }) async {
    final queue = session.missingParts;
    var nextIndex = 0;
    var stopped = false;
    final stopwatch = Stopwatch()..start();
    final bytesAtStart = session.confirmedBytes;

    Future<void> worker() async {
      try {
        while (!stopped && nextIndex < queue.length && _isCurrent(generation)) {
          final partNumber = queue[nextIndex++];
          final start = (partNumber - 1) * session.chunkSize;
          final bytes = await _readChunk(
            session.file,
            start,
            session.partSize(partNumber),
          );
          final etag = await _uploadPartWithRetry(
            generation: generation,
            repository: repository,
            session: session,
            partNumber: partNumber,
            bytes: bytes,
          );
          if (!_isCurrent(generation)) return;
          await repository.confirmPart(
            session.videoId,
            partNumber: partNumber,
            etag: etag,
            size: bytes.length,
          );
          session.confirmed[partNumber] = etag;

          final uploaded = session.confirmedBytes;
          final seconds = stopwatch.elapsedMilliseconds / 1000;
          _update(
            generation,
            state.copyWith(
              uploadedParts: session.confirmed.length,
              uploadedBytes: uploaded,
              bytesPerSecond: seconds >= 1
                  ? () => (uploaded - bytesAtStart) / seconds
                  : null,
            ),
          );
        }
      } catch (_) {
        // Les autres envois terminent leur partie en cours puis s'arrêtent :
        // ce qui est confirmé servira à la reprise.
        stopped = true;
        rethrow;
      }
    }

    await Future.wait(
      List.generate(
        math.min(_maxParallelUploads, queue.length),
        (_) => worker(),
      ),
    );
  }

  /// Un envoi de 10 Mo sur réseau mobile échoue souvent ponctuellement : on
  /// retente avec une attente croissante et une URL pré-signée fraîche (la
  /// précédente a pu expirer).
  Future<String> _uploadPartWithRetry({
    required int generation,
    required UploadRepository repository,
    required _UploadSession session,
    required int partNumber,
    required List<int> bytes,
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final url = session.urls[partNumber] ?? '';
        if (url.isEmpty) throw const ApiException('URL d’envoi manquante.');
        return await repository.uploadPart(url, bytes);
      } catch (error) {
        if (attempt >= _maxPartAttempts || !_isCurrent(generation)) rethrow;
        await Future<void>.delayed(Duration(seconds: attempt * 2));
        try {
          final fresh = await repository.presignParts(
            session.videoId,
            uploadId: session.uploadId,
            partNumbers: [partNumber],
          );
          if (fresh.isNotEmpty && fresh.first.uploadUrl.isNotEmpty) {
            session.urls[partNumber] = fresh.first.uploadUrl;
          }
        } catch (_) {
          // On retente avec l'URL précédente.
        }
      }
    }
  }

  Future<List<int>> _readChunk(PlatformFile file, int start, int length) async {
    final bytes = file.bytes;
    if (bytes != null) {
      final end = math.min(start + length, bytes.length);
      return bytes.sublist(start, end);
    }

    final path = file.path;
    if (path == null) {
      throw const ApiException('Fichier vidéo introuvable sur l’appareil.');
    }

    final raf = await File(path).open();
    try {
      await raf.setPosition(start);
      return await raf.read(length);
    } finally {
      await raf.close();
    }
  }

  /// Suit le transcodage. Renvoie true si la vidéo est prête, false si l'on a
  /// cessé de suivre (délai dépassé) alors qu'elle est toujours en cours.
  /// Les erreurs réseau ponctuelles sont ignorées ; un échec du traitement
  /// lève une [ApiException].
  Future<bool> _watchProcessing(
    int generation,
    VideoRepository repository,
    String videoId,
  ) async {
    final deadline = DateTime.now().add(_processingWatchLimit);
    var consecutiveErrors = 0;
    while (_isCurrent(generation) && DateTime.now().isBefore(deadline)) {
      try {
        final status = await repository.getProcessingStatus(videoId);
        consecutiveErrors = 0;
        _update(generation, state.copyWith(processingPercent: status.progress));
        if (status.isDone) return true;
        if (status.isFailed) {
          throw ApiException(
            status.errorMessage == null
                ? 'Le traitement de la vidéo a échoué.'
                : 'Le traitement de la vidéo a échoué : ${status.errorMessage}',
            kind: ApiErrorKind.server,
          );
        }
      } on ApiException catch (error) {
        if (!error.isNetwork || ++consecutiveErrors >= 5) rethrow;
      }
      await Future<void>.delayed(_processingPollInterval);
    }
    return false;
  }

  /// Revient au formulaire vierge (après une publication réussie ou un échec).
  /// Un envoi interrompu est oublié sans être supprimé : utiliser [cancel]
  /// pour l'abandonner côté serveur.
  void reset() {
    _generation++;
    // Plus de brouillon : l'envoi est terminé, annulé ou abandonné.
    if (_session != null) unawaited(_store.clear());
    _session = null;
    state = const VideoUploadProgress();
  }

  /// Annule l'envoi. Tant que la vidéo n'est pas finalisée (envoi en cours ou
  /// interrompu), l'envoi est abandonné côté serveur, ce qui supprime la
  /// vidéo incomplète : l'écran le fait confirmer avant. Pendant le
  /// traitement, la vidéo est déjà enregistrée : on arrête seulement de
  /// suivre sa progression, sans rien supprimer.
  Future<void> cancel() async {
    final videoId = _session?.videoId ?? state.videoId;
    final abortOnServer =
        state.isTransferring ||
        (state.phase == UploadPhase.failed && state.canResume);
    reset();
    if (abortOnServer && videoId != null && videoId.isNotEmpty) {
      await _abortQuietly(videoId);
    }
  }

  Future<void> _abortQuietly(String videoId) async {
    try {
      await _ref.read(uploadRepositoryProvider).abort(videoId);
    } catch (_) {
      // Best-effort : l'envoi incomplet restera visible dans « Mes vidéos ».
    }
  }

  String _mimeTypeFor(String? extension) {
    switch (extension?.toLowerCase()) {
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'mp4':
      default:
        return 'video/mp4';
    }
  }
}
