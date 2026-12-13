import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  const AppColors._();

  // --- Fonds et surfaces (palette sobre, une seule teinte neutre) ---
  /// Fond principal de l'app (#101114).
  static const bgApp = Color(0xFF101114);

  /// Surface des composants : cartes, champs, lignes (#1C1E23).
  static const surface1 = Color(0xFF1C1E23);

  /// Fond secondaire : zones en retrait, barres (#181A20).
  static const surface2 = Color(0xFF181A20);

  /// Surface élevée : feuilles, menus, toasts (#252830).
  static const surface3 = Color(0xFF252830);
  static const border1 = Color(0xFF30333B);
  static const border2 = Color(0xFF24262D);

  // --- Accent unique ---
  static const accent500 = Color(0xFFF4B942);
  static const accent600 = Color(0xFFE0A52E);
  static const accent300 = Color(0xFFF8D082);

  // --- Texte ---
  static const text1 = Color(0xFFF5F5F5);
  static const text2 = Color(0xFFA1A1AA);

  /// Texte discret (aides, métadonnées)  : plus de 4,5:1 sur toutes les surfaces.
  static const text3 = Color(0xFF9696A0);

  /// Texte désactivé uniquement.
  static const text4 = Color(0xFF5E5E68);

  /// Texte posé sur l'accent (boutons or).
  static const textInverse = Color(0xFF101114);

  // --- Statuts (réservés aux statuts) ---
  static const success = Color(0xFF35B879);
  static const warning = Color(0xFFE8B23D);
  static const danger = Color(0xFFE65D5D);
  static const info = Color(0xFF5799E8);

  static const successBg = Color(0x2435B879);
  static const warningBg = Color(0x1AE8B23D);
  static const dangerBg = Color(0x1AE65D5D);
  static const infoBg = Color(0x245799E8);

  /// Fond semi-transparent de la barre de navigation basse.
  static const navBg = Color(0xF0101114);
  static const navBorder = border2;

  // --- Nuances dérivées ---

  /// Fond des pastilles neutres / compteurs inactifs.
  static const surfaceNeutral = Color(0xFF252830);

  /// Appui sur une surface `surface1` (touches du pavé, lignes).
  static const surfaceHover = Color(0xFF23262C);

  /// Texte des onglets inactifs.
  static const fgMuted = text2;

  /// Voile derrière un bottom sheet.
  static const scrim = Color(0xB8050507);

  /// Voiles noirs posés sur les images (badges « Aperçu 15 s »).
  static const overlay55 = Color(0x8C000000);
  static const overlay60 = Color(0x99000000);

  /// Teintes translucides de l'accent (sélection, pastille d'action).
  static const accentTint12 = Color(0x1FF4B942);
  static const accentTint18 = Color(0x2EF4B942);
  static const accentTint20 = Color(0x33F4B942);
  static const accentBorder35 = Color(0x59F4B942);

  /// Bordures translucides des bandeaux et boutons dangereux.
  static const successBorder = Color(0x4D35B879);
  static const warningBorder = Color(0x59E8B23D);
  static const dangerBorder = Color(0x59E65D5D);
  static const infoBorder = Color(0x4D5799E8);

  /// Fond du bandeau d'information.
  static const infoBannerBg = Color(0x175799E8);
}

class AppSpacing {
  const AppSpacing._();

  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 20.0;
  static const x6 = 24.0;
  static const x7 = 32.0;
  static const x8 = 40.0;
}

class AppRadii {
  const AppRadii._();

  static const sm = 9.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const pill = 999.0;
  static const phone = 46.0;

  // Rayons réellement utilisés par la maquette, absents de l'échelle 9/12/16/20.
  /// Tuile d'icône (StatTile, 26x26).
  static const xs = 8.0;

  /// Boutons secondaires, miniatures, bandeaux compacts.
  static const r10 = 10.0;

  /// Touches du pavé numérique, tuiles de ledger, boutons translucides.
  static const r11 = 11.0;

  /// Tuiles de métriques, cartes de liste.
  static const r13 = 13.0;

  /// Cartes secondaires, toast.
  static const r14 = 14.0;

  /// Carte solde, zone de dépôt.
  static const r18 = 18.0;

  /// Angles hauts d'un bottom sheet.
  static const sheet = 22.0;
}

/// Ombres : seulement pour ce qui flotte (toast, feuilles).
class AppShadows {
  const AppShadows._();

  /// `0 12px 30px rgba(0,0,0,.5)` : toast, éléments flottants.
  static const card = [
    BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 12)),
  ];
}

/// Noms de familles de polices.
///
/// ATTENTION : `TextStyle(fontFamily: AppFonts.display)` (ou `'Manrope'` brut) NE
/// FONCTIONNE PAS. Le package `google_fonts` enregistre ses familles sous des
/// noms internes (`Manrope_700`, `Manrope_regular`...) et `pubspec.yaml` ne déclare
/// aucune police embarquée : Flutter retombe silencieusement sur la police
/// système. Utiliser à la place `AppTextStyles.display(...)`,
/// `AppTextStyles.bodyText(...)` ou l'un des styles prédéfinis (`title`,
/// `heading`, `body`...), qui passent par `GoogleFonts.manrope` / `GoogleFonts.inter`.
/// Ces constantes restent exposées uniquement pour compatibilité (les écrans
/// existants seront migrés plus tard) ; seule `mono` est utilisable telle quelle.
class AppFonts {
  const AppFonts._();

  /// Ne pas utiliser dans `TextStyle.fontFamily` (voir ci-dessus).
  static const display = 'Manrope';

  /// Ne pas utiliser dans `TextStyle.fontFamily` (voir ci-dessus).
  static const body = 'Manrope';
  static const mono = 'monospace';
}

class AppTextStyles {
  const AppTextStyles._();

  /// Style Manrope (titres, montants, libellés de boutons) résolu par
  /// `google_fonts`. Préférer ceci à `fontFamily: AppFonts.display`.
  static TextStyle display({
    double? size,
    FontWeight? weight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.manrope(
      fontSize: size ?? 16,
      fontWeight: weight ?? FontWeight.w700,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0,
    );
  }

  /// Style Manrope (texte courant) résolu par `google_fonts`.
  static TextStyle bodyText({
    double? size,
    FontWeight? weight,
    Color? color,
    double? height,
    double? letterSpacing,
  }) {
    return GoogleFonts.manrope(
      fontSize: size ?? 14,
      fontWeight: weight ?? FontWeight.w400,
      color: color,
      height: height,
      letterSpacing: letterSpacing ?? 0,
    );
  }

  static TextStyle displayLg = GoogleFonts.manrope(
    fontSize: 34,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  static TextStyle displayMd = GoogleFonts.manrope(
    fontSize: 26,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  static TextStyle title = GoogleFonts.manrope(
    fontSize: 20,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  static TextStyle heading = GoogleFonts.manrope(
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  static TextStyle label = GoogleFonts.manrope(
    fontSize: 14,
    height: 1.4,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );

  static TextStyle body = GoogleFonts.manrope(
    fontSize: 14,
    height: 1.5,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  static TextStyle caption = GoogleFonts.manrope(
    fontSize: 12.5,
    height: 1.4,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );

  static TextStyle micro = GoogleFonts.manrope(
    fontSize: 11,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  );

  // --- Tailles récurrentes de la maquette, hors échelle de base ---

  /// Titre d'écran principal (Mon contenu, Portefeuille, Profil) : Manrope 700 22.
  static TextStyle screenTitle = GoogleFonts.manrope(
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  /// Titre de sous-écran / d'en-tête avec retour : Manrope 700 17.
  static TextStyle appBarTitle = GoogleFonts.manrope(
    fontSize: 17,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  /// Titre des écrans d'authentification : Manrope 700 24/32.
  static TextStyle authTitle = GoogleFonts.manrope(
    fontSize: 24,
    height: 32 / 24,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  /// Titre de feuille / modale : Manrope 700 18.
  static TextStyle sheetTitle = GoogleFonts.manrope(
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  /// Libellé de bouton : Manrope 700 15.
  static TextStyle buttonLabel = GoogleFonts.manrope(
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  /// Valeur d'une tuile de statistique : Manrope 800 22.
  static TextStyle statValue = GoogleFonts.manrope(
    fontSize: 22,
    height: 1.15,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  /// Montant mis en avant (solde, retrait) : Manrope 800 30.
  static TextStyle amountXl = GoogleFonts.manrope(
    fontSize: 30,
    height: 1.1,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  /// Pourcentage d'upload géant : Manrope 800 44.
  static TextStyle amountDisplay = GoogleFonts.manrope(
    fontSize: 44,
    height: 1.05,
    fontWeight: FontWeight.w800,
    letterSpacing: 0,
  );

  /// Texte courant compact : Manrope 400 12.5.
  static TextStyle bodySm = GoogleFonts.manrope(
    fontSize: 13.5,
    height: 20 / 13.5,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
  );

  /// Libellé de champ : Manrope 500 11.
  static TextStyle fieldLabel = GoogleFonts.manrope(
    fontSize: 13,
    height: 1.4,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  );

  /// Étiquette de section en capitales : Manrope 600 10.5, interlettrage .08em.
  static TextStyle sectionLabel = GoogleFonts.manrope(
    fontSize: 12,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
  );
}

class AppTheme {
  static ThemeData get dark {
    final base = ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      textTheme: GoogleFonts.manropeTextTheme(
        ThemeData(brightness: Brightness.dark).textTheme,
      ),
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.bgApp,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.accent500,
        secondary: AppColors.accent500,
        surface: AppColors.surface1,
        error: AppColors.danger,
        onPrimary: AppColors.textInverse,
        onSecondary: AppColors.textInverse,
        onSurface: AppColors.text1,
      ),
      textTheme: base.textTheme.copyWith(
        displayLarge: AppTextStyles.displayLg.copyWith(color: AppColors.text1),
        displayMedium: AppTextStyles.displayMd.copyWith(color: AppColors.text1),
        titleLarge: AppTextStyles.title.copyWith(color: AppColors.text1),
        titleMedium: AppTextStyles.heading.copyWith(color: AppColors.text1),
        bodyLarge: AppTextStyles.body.copyWith(color: AppColors.text1),
        bodyMedium: AppTextStyles.body.copyWith(color: AppColors.text2),
        labelLarge: AppTextStyles.label.copyWith(color: AppColors.text1),
        labelSmall: AppTextStyles.micro.copyWith(color: AppColors.text3),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: AppColors.accent500,
        selectionColor: AppColors.accentBorder35,
        selectionHandleColor: AppColors.accent500,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surface3,
        contentTextStyle: AppTextStyles.bodyText(
          size: 14,
          color: AppColors.text1,
          height: 20 / 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.r14),
          side: const BorderSide(color: AppColors.border1),
        ),
        elevation: 0,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface1,
        modalBackgroundColor: AppColors.surface1,
        modalBarrierColor: AppColors.scrim,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadii.sheet),
          ),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border1,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
