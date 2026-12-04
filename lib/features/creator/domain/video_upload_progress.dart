enum UploadPhase {
  idle,
  initializing,

  /// Lecture de l'état côté serveur avant de reprendre un envoi interrompu.
  resuming,
  uploadingParts,
  finalizing,
  processing,

  /// Le suivi a été interrompu (délai dépassé) mais le traitement continue
  /// côté serveur.
  processingInBackground,
  ready,
  failed,
}

class VideoUploadProgress {
  const VideoUploadProgress({
    this.phase = UploadPhase.idle,
    this.uploadedParts = 0,
    this.totalParts = 0,
    this.uploadedBytes = 0,
    this.totalBytes = 0,
    this.bytesPerSecond,
    this.processingPercent = 0,
    this.videoId,
    this.title,
    this.error,
    this.canResume = false,
    this.failedAt,
  });

  final UploadPhase phase;
  final int uploadedParts;
  final int totalParts;

  /// Octets confirmés par le serveur (parties entières).
  final int uploadedBytes;
  final int totalBytes;

  /// Débit moyen de l'envoi en cours, `null` tant qu'il n'est pas mesurable.
  final double? bytesPerSecond;
  final int processingPercent;
  final String? videoId;

  /// Titre de la vidéo en cours d'envoi (affiché sur le brouillon).
  final String? title;
  final Object? error;

  /// Vrai après un échec pendant l'envoi des parties ou la finalisation :
  /// la vidéo existe côté serveur avec ses parties déjà reçues, l'envoi peut
  /// reprendre là où il s'est arrêté.
  final bool canResume;

  /// Étape en cours au moment de l'échec ([phase] vaut alors `failed`).
  final UploadPhase? failedAt;

  bool get isBusy =>
      phase != UploadPhase.idle &&
      phase != UploadPhase.ready &&
      phase != UploadPhase.processingInBackground &&
      phase != UploadPhase.failed;

  /// Vrai tant que la vidéo n'est pas finalisée : l'abandonner la supprime
  /// côté serveur.
  bool get isTransferring =>
      phase == UploadPhase.initializing ||
      phase == UploadPhase.resuming ||
      phase == UploadPhase.uploadingParts;

  double get uploadFraction {
    if (totalBytes > 0) return (uploadedBytes / totalBytes).clamp(0, 1);
    return totalParts == 0 ? 0 : uploadedParts / totalParts;
  }

  /// Temps restant estimé d'après le débit moyen.
  Duration? get remaining {
    final speed = bytesPerSecond;
    if (speed == null || speed <= 0 || totalBytes <= uploadedBytes) {
      return null;
    }
    return Duration(seconds: ((totalBytes - uploadedBytes) / speed).ceil());
  }

  VideoUploadProgress copyWith({
    UploadPhase? phase,
    int? uploadedParts,
    int? totalParts,
    int? uploadedBytes,
    int? totalBytes,
    double? Function()? bytesPerSecond,
    int? processingPercent,
    String? videoId,
    String? title,
    Object? error,
    bool? canResume,
    UploadPhase? failedAt,
  }) {
    return VideoUploadProgress(
      phase: phase ?? this.phase,
      uploadedParts: uploadedParts ?? this.uploadedParts,
      totalParts: totalParts ?? this.totalParts,
      uploadedBytes: uploadedBytes ?? this.uploadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      bytesPerSecond: bytesPerSecond != null
          ? bytesPerSecond()
          : this.bytesPerSecond,
      processingPercent: processingPercent ?? this.processingPercent,
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      error: error,
      canResume: canResume ?? false,
      failedAt: failedAt,
    );
  }
}
