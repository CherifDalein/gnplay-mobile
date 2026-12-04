/// Règles de saisie du profil, vérifiées avant tout appel réseau : le backend
/// répond par des erreurs 500 opaques quand `full_name` est trop court ou que
/// `page_name` est déjà pris (audit A6).
class ProfileRules {
  const ProfileRules._();

  // Seul le minimum du nom (6) vient du backend. Les autres limites (nom 80,
  // identifiant 3-30, bio 300) sont des choix côté mobile : le backend ne les
  // documente pas.
  static const minNameLength = 6;
  static const maxNameLength = 80;
  static const minPageNameLength = 3;
  static const maxPageNameLength = 30;
  static const maxBioLength = 300;

  /// 2 Mo, extensions jpeg / jpg / png (config backend `MAX_IMAGE_SIZE`).
  static const maxAvatarBytes = 2 * 1024 * 1024;
  static const avatarExtensions = ['jpg', 'jpeg', 'png'];

  static final _pageNamePattern = RegExp(r'^[A-Za-z0-9._-]+$');

  /// Ôte les espaces autour et le « @ » qu'on tape par habitude.
  static String normalizePageName(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('@') ? trimmed.substring(1).trim() : trimmed;
  }

  static String? validateName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return 'Saisissez votre nom.';
    if (name.length < minNameLength) {
      return 'Le nom doit contenir au moins $minNameLength caractères.';
    }
    if (name.length > maxNameLength) {
      return 'Le nom ne peut pas dépasser $maxNameLength caractères.';
    }
    return null;
  }

  /// [current] : identifiant déjà enregistré. Un identifiant défini ne peut
  /// plus être vidé (le serveur ne sait pas l'effacer).
  static String? validatePageName(String raw, {String? current}) {
    final value = normalizePageName(raw);
    if (value.isEmpty) {
      return (current ?? '').isEmpty
          ? null
          : 'L’identifiant public ne peut pas être vidé.';
    }
    if (value.length < minPageNameLength || value.length > maxPageNameLength) {
      return 'L’identifiant doit faire entre $minPageNameLength et '
          '$maxPageNameLength caractères.';
    }
    if (!_pageNamePattern.hasMatch(value)) {
      return 'Utilisez seulement des lettres, chiffres, points, tirets et '
          'tirets bas (sans espace ni accent).';
    }
    return null;
  }

  static String? validateBio(String raw) {
    if (raw.trim().length > maxBioLength) {
      return 'La bio ne peut pas dépasser $maxBioLength caractères.';
    }
    return null;
  }

  /// Contrôle d'une photo choisie : format puis taille.
  static String? validateAvatar({
    required String fileName,
    required int bytes,
  }) {
    final dot = fileName.lastIndexOf('.');
    final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    if (!avatarExtensions.contains(ext)) {
      return 'Format non pris en charge : choisissez une image JPG ou PNG.';
    }
    if (bytes <= 0) return 'Cette image est vide.';
    if (bytes > maxAvatarBytes) {
      final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
      return 'Image trop lourde ($mb Mo) : 2 Mo maximum.';
    }
    return null;
  }
}
