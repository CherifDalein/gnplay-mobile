# GNPlay Créateur : état du projet

Document de reprise pour un développeur qui arrive sur l'app. État vérifié le 04/12/2026 sur `main` (commit 438f383) : `flutter analyze` sans problème, 421 tests verts.

L'app est la partie **créateur** de GNPlay (publier, suivre ses vidéos, portefeuille, retraits). Elle consomme l'API FastAPI de GNPlay (`https://gnplay-api.nextgenz.tech/` par défaut) sans la modifier. L'app **spectateur** n'existe pas encore.

## 1. Lancer l'app

Prérequis : **Flutter 3.35.5** (Dart 3.9.2), Android Studio ou Xcode selon la cible.

```bash
flutter pub get
flutter run                                                    # API de production
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000    # API locale depuis l'émulateur Android
```

- `10.0.2.2` est l'adresse de votre machine vue depuis l'émulateur Android. Le HTTP en clair n'est autorisé qu'en build debug.
- Identifiant Android : `tech.nextgenz.gnplay.creator`, nom affiché « GNPlay Créateur ».
- Build release : sans `android/key.properties` (non versionné, avec `storeFile`, `storePassword`, `keyAlias`, `keyPassword`), le build est signé avec la clé de debug : installable en local, refusé par le Play Store.
- La version est dans `pubspec.yaml` **et** dans `lib/core/app_info.dart` ; un test vérifie qu'elles restent égales.

## 2. Tests

```bash
flutter analyze
flutter test              # 421 tests, environ 1 minute
flutter test test/earnings_screen_test.dart    # un seul fichier
```

Les tests sont dans `test/` : un fichier par écran ou dépôt, avec de fausses réponses HTTP (`test/support/api_test_support.dart`, `test/videos_support.dart`, `test/creator_dashboard_support.dart`). Pas de test d'intégration sur appareil. **Peu couverts** : la feuille de recharge (`topup_sheet`) et son contrôleur.

## 3. Architecture en bref

```
lib/
  core/       réseau, routeur, thème, devise/pays, version
  features/<domaine>/{data,domain,presentation}
  shared/     formatters, erreurs, design system (shared/widgets/design_system)
```

- **Domaines** : `auth`, `creator` (tableau de bord, devenir créateur, recharge), `videos`, `publish`, `earnings` (portefeuille, retraits), `profile` (profil, appareils, notifications, réglages).
- **Réseau** (`core/network`) : `ApiClient` unique (timeouts, erreurs traduites en français), `AuthenticatedClient` ajoute le jeton, renouvelle la session sur 401 (refresh token **rotatif**, un seul renouvellement à la fois) et rejoue la requête ; si le refresh est refusé, retour sur `/login`.
- **État** : Riverpod (`flutter_riverpod` 2). Les dépôts sont fournis par des providers, les écrans lisent des `AsyncValue`.
- **Routage** : `go_router`, créé une seule fois (`core/router/app_router.dart`). Un spectateur n'accède qu'à devenir créateur, réglages, appareils, notifications. 5 onglets : Accueil, Vidéos, Publier, Portefeuille, Profil.
- **Design system** : `lib/shared/widgets/design_system` (boutons, cartes, champs, toasts, feuilles de confirmation, onglets, états vides/erreur/chargement, pavé numérique, icônes `GnLineIcon`). Spécification visuelle dans le dossier `GNPlay Design System/`. Pas de données d'exemple : en cas d'erreur, un état d'erreur avec « Réessayer ».
- **Devise** : celle du pays du compte (`core/locale/currency_provider.dart`, `shared/utils/gn_formatters.dart`).
- **Lecture** : `POST /videos/{id}/playback-session` (appareil enregistré requis) puis flux HLS chiffré. L'app n'appelle jamais `watch-progress`, pour que la lecture du créateur ne gonfle pas ses propres vues.
- **Envoi** : multipart par morceaux de 10 Mo vers R2 (URL pré-signées), 3 envois parallèles, 3 tentatives par morceau, brouillon sécurisé pour reprendre après fermeture de l'app.

## 4. Ce qui est fait, fonctionnalité par fonctionnalité

| Fonctionnalité | État | Notes |
|---|---|---|
| Connexion, session automatique | Fait | Email ou téléphone + mot de passe. |
| Inscription | Fait | OTP avec renvoi ; si l'inscription échoue après un OTP validé, on ne le redemande pas. |
| Mot de passe oublié / changement | Fait | Le « changer le mot de passe » des réglages passe par le même flux. |
| Devenir créateur | Fait | Redirige vers l'accueil après activation. |
| Tableau de bord | Fait | Stats, soldes, top vidéos, cloche avec non-lus. |
| Mon contenu | Fait | Filtres par statut, recherche, relance du traitement. |
| Publier | Fait | Choix du fichier (2 Go max), progression en octets et vitesse, annulation, reprise après extinction. |
| Détail et aperçu vidéo | Fait | Édition titre/prix/description, suppression confirmée. |
| Statistiques vidéo | Fait | Vues, revenus, complétion ; changement de vidéo. |
| Lecteur | Fait | Qualité, vitesse, ±10 s, plein écran paysage. |
| Portefeuille | Fait | Soldes, historique paginé, « Mes retraits », recharge. |
| Recharge | Fait, peu testé | Paiement DexPay dans le navigateur, suivi toutes les 3 s. « GNF » encore en dur dans la feuille. |
| Retraits | Fait | Pavé numérique, récapitulatif, délais opérateurs, suivi qui se rafraîchit. |
| Profil | Fait | Édition du nom et `page_name`, avatar 2 Mo jpg/png. |
| Appareils | Fait | Liste, révocation confirmée (le backend désactive le plus ancien au-delà de 3). |
| Notifications | Fait côté app | Liste, filtre non lues, tout lire, ouverture de la cible ; vide tant que le backend n'en envoie pas. |
| Réglages | Fait | Déconnexion de cet appareil ou de tous, version. Pas de mode sombre. |

## 5. Ce qui reste à faire (app)

1. Recharge : devise du pays dans la feuille et tests du contrôleur et de la feuille.
2. Démarrage hors-ligne : si `/users/me` échoue, le routeur laisse passer en créateur ; prévoir un écran d'erreur avec « Réessayer ».
3. Remplacer les dernières icônes Material (`topup_sheet`, `creator_content_widgets`, `full_video_player_screen`) par `GnLineIcon`.
4. Découper `publish_screen.dart` et `full_video_player_screen.dart` (≈1 200 lignes chacun) si on les retouche.
5. Mettre à jour les dépendances (60 ont des versions plus récentes, dont riverpod 3 et go_router).
6. L'app spectateur : à construire. Elle devra appeler `watch-progress` (voir A1).

## 6. Ce qui manque côté backend

| Réf. | Manque | Effet |
|---|---|---|
| A1 | Aucun client n'appelle `watch-progress` | Vues, spectateurs uniques et complétion à 0 jusqu'à l'app spectateur. |
| A2 | Aucune notification serveur pour le créateur (vente, retrait payé/échoué, vidéo prête/échouée) | L'écran Notifications reste vide. |
| A3 | Pas de route de miniature, pas de `GET /videos/{id}` | Détail reconstruit depuis `/videos/mine`, pas de miniature. |
| A4 | Recharge : échecs jamais enregistrés, page de retour | Statut « en attente » possible indéfiniment. |
| A5 | Recharge forcée en XOF, minimum de retrait en GNF pour la Guinée | Devises potentiellement incohérentes. |
| A6 | `PATCH /users/me` renvoie 500 si `page_name` pris ou nom < 6 caractères ; `upload/init` renvoie 500 au-delà de 2 Go ; `retry-transcode` peut laisser `queued` | L'app valide en amont ; erreurs génériques sinon. |
| A7 | Statut de retrait mis à jour seulement par `GET /payouts/{id}` | Pas de webhook : le retrait n'avance que si on l'ouvre. |
| A9 | Erreurs 429 en `{"error": …}`, messages en anglais | L'app traduit les cas connus. |

## 7. Pour aller plus loin

- `creator_video_management_api.md` : référence de l'API vidéo.
- `docs/audit/` : audit initial (API, app, maquette) et plan par lots (lots 0 à 11, tous livrés).
- Historique : `git log` ; un commit par lot ou correctif, PR 1 à 9.
