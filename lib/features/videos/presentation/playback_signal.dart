import 'package:flutter/foundation.dart';

/// Signal « arrêtez toute lecture » : émis quand on change d'onglet. Les
/// lecteurs (aperçu du détail, lecteur plein écran) l'écoutent et se mettent
/// en pause, même si leur écran reste monté sous un autre.
final ValueNotifier<int> stopPlaybackSignal = ValueNotifier<int>(0);

/// Demande à tous les lecteurs actifs de se mettre en pause.
void requestStopPlayback() => stopPlaybackSignal.value++;
