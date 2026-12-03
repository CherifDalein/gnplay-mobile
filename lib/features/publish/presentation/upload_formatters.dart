import 'package:flutter/services.dart';

import '../../../shared/utils/gn_formatters.dart';

const _ko = 1024;
const _mo = 1024 * 1024;
const _go = 1024 * 1024 * 1024;

/// Taille maximale acceptée : `file_size` est stocké dans une colonne
/// `Integer`, `upload/init` échoue au-delà de 2 147 483 647 octets.
const maxUploadBytes = 2 * _go - 1;

/// « 842 Mo », « 1,4 Go », « 512 Ko » (séparateur décimal français).
String formatFileSize(int bytes) {
  if (bytes >= _go) return '${_decimal(bytes / _go)} Go';
  if (bytes >= _mo) {
    final mo = bytes / _mo;
    return mo < 10 ? '${_decimal(mo)} Mo' : '${formatGrouped(mo.round())} Mo';
  }
  if (bytes >= _ko) return '${(bytes / _ko).round()} Ko';
  return '$bytes o';
}

/// « 2,4 Mo/s », « 380 Ko/s ».
String formatSpeed(double bytesPerSecond) {
  if (bytesPerSecond >= _mo) return '${_decimal(bytesPerSecond / _mo)} Mo/s';
  return '${(bytesPerSecond / _ko).round()} Ko/s';
}

/// « environ 3 min restantes », « moins d'une minute restante ».
String formatRemaining(Duration remaining) {
  final minutes = (remaining.inSeconds / 60).ceil();
  if (remaining.inSeconds < 60) return 'moins d’une minute restante';
  if (minutes < 60) return 'environ $minutes min restantes';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0
      ? 'environ $hours h restantes'
      : 'environ $hours h ${rest.toString().padLeft(2, '0')} restantes';
}

String _decimal(double value) =>
    value.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');

/// Chiffres seuls, groupés par milliers à la saisie (« 15 000 »).
class GroupedDigitsFormatter extends TextInputFormatter {
  const GroupedDigitsFormatter({this.maxDigits = 9});

  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > maxDigits) digits = digits.substring(0, maxDigits);
    digits = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final text = digits.isEmpty ? '' : formatGrouped(int.parse(digits));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Lit un montant saisi avec [GroupedDigitsFormatter] ; `null` si vide.
int? parseGroupedDigits(String text) {
  final digits = text.replaceAll(RegExp(r'\D'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}
