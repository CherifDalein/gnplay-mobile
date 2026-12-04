import '../../core/network/api_exception.dart';

/// Message d'erreur affichable : celui d'une [ApiException] (déjà en français),
/// sinon un texte générique — jamais le `toString()` brut d'une exception.
String friendlyErrorMessage(Object error) {
  if (error is ApiException && error.message.trim().isNotEmpty) {
    return error.message;
  }
  return 'Une erreur inattendue est survenue.';
}
