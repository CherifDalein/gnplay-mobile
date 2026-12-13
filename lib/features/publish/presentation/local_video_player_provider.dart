import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

/// Crée le contrôleur de lecture d'un fichier vidéo local (aperçu avant
/// l'envoi).
typedef LocalVideoControllerFactory =
    VideoPlayerController Function(String path);

/// Les écrans ne construisent jamais un `VideoPlayerController` eux-mêmes :
/// les tests remplacent cette fabrique par un contrôleur factice.
final localVideoControllerFactoryProvider =
    Provider<LocalVideoControllerFactory>(
      (ref) =>
          (path) => VideoPlayerController.file(File(path)),
    );
