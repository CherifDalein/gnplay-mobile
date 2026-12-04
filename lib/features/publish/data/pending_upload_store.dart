import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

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

  PendingUpload withFilePath(String path) => PendingUpload(
    userId: userId,
    videoId: videoId,
    uploadId: uploadId,
    chunkSize: chunkSize,
    totalParts: totalParts,
    filePath: path,
    fileName: fileName,
    fileSize: fileSize,
    title: title,
  );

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

/// Dossier où vivent les copies des vidéos en brouillon : le dossier support
/// de l'application, que le système ne vide pas (contrairement au cache où
/// le sélecteur de fichiers dépose la vidéo choisie).
typedef DraftDirectory = Future<Directory> Function();

Future<Directory> _defaultDraftDirectory() async {
  final support = await getApplicationSupportDirectory();
  return Directory('${support.path}/pending_uploads');
}

/// Conserve sur l'appareil l'envoi en cours (un seul à la fois), pour qu'il
/// survive à la fermeture de l'application : ses informations (stockage
/// sécurisé) et une copie de la vidéo (dossier support de l'app).
class PendingUploadStore {
  const PendingUploadStore({
    FlutterSecureStorage? storage,
    DraftDirectory? directory,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _directory = directory ?? _defaultDraftDirectory;

  static const _key = 'gnplay_pending_upload';

  final FlutterSecureStorage _storage;
  final DraftDirectory _directory;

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

  /// Copie la vidéo dans le dossier support. Renvoie le chemin de la copie, ou
  /// `null` si elle est impossible (disque plein…) : l'envoi continue alors
  /// depuis le fichier d'origine, sans brouillon.
  Future<String?> copyVideo(String sourcePath, String videoId) async {
    try {
      final dir = await _directory();
      await dir.create(recursive: true);
      final name = sourcePath.split(RegExp(r'[\\/]')).last;
      final target = '${dir.path}/${videoId}_$name';
      await File(sourcePath).copy(target);
      return target;
    } catch (_) {
      return null;
    }
  }

  /// Oublie le brouillon et supprime la copie de la vidéo (jamais le fichier
  /// d'origine : seules les copies du dossier support sont effacées).
  Future<void> clear() async {
    String? copy;
    try {
      final raw = await _storage.read(key: _key);
      if (raw != null && raw.isNotEmpty) {
        final path = (jsonDecode(raw) as Map<String, dynamic>)['file_path'];
        if (path is String) copy = path;
      }
    } catch (_) {}
    try {
      await _storage.delete(key: _key);
    } catch (_) {}
    if (copy != null) {
      try {
        await _deleteOwnedCopy(copy);
      } catch (_) {}
    }
  }

  Future<void> _deleteOwnedCopy(String path) async {
    final dir = await _directory();
    if (!path.startsWith('${dir.path}/')) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}

final pendingUploadStoreProvider = Provider<PendingUploadStore>(
  (ref) => const PendingUploadStore(),
);
