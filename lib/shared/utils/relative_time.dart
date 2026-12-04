/// Durée écoulée en français, pour les listes (appareils, notifications).
String relativeTimeFr(DateTime value, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(value);
  if (diff.inMinutes < 1) return 'à l’instant';
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
  if (diff.inDays < 7) return 'il y a ${diff.inDays} j';
  if (diff.inDays < 60) return 'il y a ${(diff.inDays / 7).floor()} sem.';
  return 'il y a ${(diff.inDays / 30).floor()} mois';
}
