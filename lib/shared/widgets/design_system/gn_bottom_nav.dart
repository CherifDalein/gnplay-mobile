import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

class GnBottomNavItem {
  const GnBottomNavItem({
    required this.label,
    required this.icon,
    this.activeIcon,
    this.isFab = false,
  });

  final String label;
  final Widget icon;
  final Widget? activeIcon;
  final bool isFab;
}

/// Barre de navigation basse.
///
/// Hauteur visible 86 (la zone de l'indicateur système est comprise dans ces
/// 86 ; elle ne s'y ajoute que si elle est plus grande que ce qui reste sous
/// les libellés), fond uni (pas d'effet de verre), icônes 26 px, libellés 12.
/// Le bouton central dépasse de la barre de [lift] px : cette zone fait
/// partie du widget (elle reçoit les touchers) mais n'est pas peinte.
/// L'onglet actif passe à l'icône pleine, à la couleur d'accent et à un
/// libellé plus gras. Les icônes fournies sont redimensionnées à 26 px
/// quelle que soit leur taille ; le bouton central mesure 56 px.
class GnBottomNav extends StatelessWidget {
  const GnBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  /// Hauteur de la barre peinte, sans zone système.
  static const double height = 86;

  /// Hauteur minimale nécessaire au contenu de la barre peinte.
  static const double _contentHeight = 64;

  /// Hauteur dont le bouton central dépasse au-dessus de la barre peinte.
  static const double lift = 14;

  /// Taille visuelle des icônes d'onglet.
  static const double iconSize = 26;

  /// Diamètre du bouton central de publication.
  static const double fabSize = 56;

  // Les libellés sont tous à la même hauteur : sous le bouton central
  // (diamètre + 4) et sous les icônes (haut de l'icône + taille + 4).
  static const double _labelGap = 4;
  static const double _iconTop = fabSize - iconSize;

  final List<GnBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    // `viewPadding` reste renseigné même si un parent a retiré `padding`.
    final media = MediaQuery.of(context);
    final inset = math.max(media.padding.bottom, media.viewPadding.bottom);
    final barHeight = math.max(height, _contentHeight + inset);

    return SizedBox(
      height: lift + barHeight,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: lift,
            bottom: 0,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.navBg,
                border: Border(top: BorderSide(color: AppColors.navBorder)),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.x2,
              right: AppSpacing.x2,
              bottom: inset,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(items.length, (index) {
                final item = items[index];
                final isActive = index == currentIndex;

                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: isActive,
                    label: item.label,
                    excludeSemantics: true,
                    onTap: () => onTap(index),
                    // Hors bouton central, la zone au-dessus de la barre
                    // peinte ne réagit pas.
                    child: Padding(
                      padding: EdgeInsets.only(top: item.isFab ? 0 : lift),
                      child: InkWell(
                        onTap: () => onTap(index),
                        splashFactory: NoSplash.splashFactory,
                        highlightColor: AppColors.accentTint12,
                        hoverColor: Colors.transparent,
                        child: Padding(
                          padding: EdgeInsets.only(
                            top: item.isFab ? 0 : _iconTop - lift,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _BottomNavIcon(item: item, isActive: isActive),
                              const SizedBox(height: _labelGap),
                              AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 160),
                                style: AppTextStyles.micro.copyWith(
                                  color: isActive
                                      ? AppColors.accent500
                                      : AppColors.text2,
                                  fontSize: 12,
                                  fontWeight: isActive
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavIcon extends StatelessWidget {
  const _BottomNavIcon({required this.item, required this.isActive});

  final GnBottomNavItem item;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    const icon = GnBottomNav.iconSize;
    const fab = GnBottomNav.fabSize;

    if (item.isFab) {
      // Le bouton est entièrement dans la mise en page (donc tactile) : il
      // commence tout en haut de la zone, au-dessus de la barre peinte.
      return Container(
        width: fab,
        height: fab,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.accent500,
        ),
        child: Center(
          child: SizedBox.square(
            dimension: 28,
            child: FittedBox(
              child: IconTheme(
                data: const IconThemeData(
                  color: AppColors.textInverse,
                  size: 28,
                ),
                child: item.icon,
              ),
            ),
          ),
        ),
      );
    }

    return AnimatedScale(
      scale: isActive ? 1.08 : 1,
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      child: SizedBox.square(
        dimension: icon,
        child: FittedBox(
          child: IconTheme(
            data: IconThemeData(
              color: isActive ? AppColors.accent500 : AppColors.text2,
              size: icon,
            ),
            child: isActive ? (item.activeIcon ?? item.icon) : item.icon,
          ),
        ),
      ),
    );
  }
}
