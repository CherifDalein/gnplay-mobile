import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Brouillon d'envoi : tout ce qu'il faut pour reprendre une vidéo dont
/// l'envoi a été interrompu (application fermée, téléphone éteint) sans la
/// renvoyer depuis le début. Les titre, description et prix sont déjà chez le
/// serveur (envoyés à l'initialisation) ; on ne garde ici que le titre pour
/// l'affichage. Les URL pré-signées ne sont pas conservées : elles expirent et
/// sont redemandées à la reprise.
class PendingUpload {
  const PendingUpload({
    required this.userId,
    required this.videoId,
    required this.uploadId,
    required this.chunkSize,
    required this.totalParts,
    required this.filePath,
    required this.fileName,
    required this.fileSize,
    required this.title,
  });

  factory PendingUpload.fromJson(Map<String, dynamic> json) => PendingUpload(
    userId: json['user_id'] as String,
    videoId: json['video_id'] as String,
    uploadId: json['upload_id'] as String,
    chunkSize: json['chunk_size'] as int,
    totalParts: json['total_parts'] as int,
    filePath: json['file_path'] as String,
    fileName: json['file_name'] as String,
    fileSize: json['file_size'] as int,
    title: json['title'] as String? ?? '',
  );

  final String userId;
  final String videoId;
  final String uploadId;
  final int chunkSize;
  final int totalParts;
  final String filePath;
  final String fileName;
  final int fileSize;
  final String title;

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'video_id': videoId,
    'upload_id': uploadId,
    'chunk_size': chunkSize,
    'total_parts': totalParts,
    'file_path': filePath,
    'file_name': fileName,
    'file_size': fileSize,
    'title': title,
  };
}

/// Conserve sur l'appareil l'envoi en cours (un seul à la fois), pour qu'il
/// survive à la fermeture de l'application.
class PendingUploadStore {
  const PendingUploadStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'gnplay_pending_upload';

  final FlutterSecureStorage _storage;

  Future<PendingUpload?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return null;
      return PendingUpload.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Contenu illisible : on l'oublie plutôt que de bloquer l'écran.
      await clear();
      return null;
    }
  }

  Future<void> save(PendingUpload upload) async {
    try {
      await _storage.write(key: _key, value: jsonEncode(upload.toJson()));
    } catch (_) {
      // Best-effort : sans brouillon, l'envoi reste simplement non reprenable
      // après un redémarrage.
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
  }
}

final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => const PendingUploadStore(),
);
