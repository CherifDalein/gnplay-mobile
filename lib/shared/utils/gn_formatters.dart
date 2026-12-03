/// Devise utilisée quand l'appelant n'en précise pas (même valeur que
/// `defaultCountry.currency`, répétée ici car un défaut de paramètre doit être
/// une constante).
const _defaultCurrency = 'GNF';

const _frMonths = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// Date et heure dans le fuseau de l'appareil : « 20 juin, 09:41 ». Le serveur
/// renvoie des dates UTC ; on les convertit avant de les afficher.
String formatDayTime(DateTime date) {
  final local = date.toLocal();
  final day = local.day == 1 ? '1er' : '${local.day}';
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day ${_frMonths[local.month - 1]}, $hour:$minute';
}

/// Montant signé pour l'historique : vrai signe moins (U+2212) pour une sortie,
/// « + » pour une entrée, sans la devise.
String formatSignedAmount(int amount) {
  final sign = amount < 0 ? '\u2212' : '+';
  return '$sign${formatGrouped(amount.abs())}';
}

String formatGrouped(int value) {
  final sign = value < 0 ? '-' : '';
  final raw = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) {
      buffer.write(' ');
    }
    buffer.write(raw[i]);
  }
  return '$sign$buffer';
}

/// Montant groupé par milliers, suivi de la devise. [currency] vaut la devise
/// du pays par défaut (GNF) quand on ne la précise pas : les écrans pas encore
/// migrés vers `userCurrencyProvider` gardent leur affichage actuel.
String formatMoney(
  int amount, {
  bool withCurrency = true,
  String currency = _defaultCurrency,
}) {
  final value = formatGrouped(amount);
  return withCurrency ? '$value $currency' : value;
}

String formatCompact(int value) {
  if (value.abs() >= 1000000) {
    final millions = value / 1000000;
    return '${millions.toStringAsFixed(2).replaceAll('.', ',')} M';
  }
  if (value.abs() >= 1000) {
    final thousands = value / 1000;
    return '${thousands.toStringAsFixed(1).replaceAll('.', ',')} k';
  }
  return formatGrouped(value);
}

String formatDurationShort(int seconds) {
  if (seconds <= 0) {
    return '0 min';
  }

  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final remainingSeconds = seconds % 60;

  if (hours > 0) {
    return '${hours}h ${minutes.toString().padLeft(2, '0')}';
  }

  return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
}
