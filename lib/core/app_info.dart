/// Informations sur l'app affichées dans les réglages.
///
/// À garder identique à `version:` de `pubspec.yaml` (un test le vérifie).
class AppInfo {
  const AppInfo._();

  static const String name = 'GNPlay Créateur';

  /// Numéro de version sans le numéro de build (`1.0.0+1` -> `1.0.0`).
  static const String version = '1.0.0';
}
