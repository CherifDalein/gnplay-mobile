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
/// Hauteur 86 (la zone de l'indicateur système est comprise dans ces 86 ;
/// elle ne s'y ajoute que si elle est plus grande que ce qui reste sous les
/// libellés), fond uni (pas d'effet de verre), icônes 26 px, libellés 12.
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

  /// Hauteur de la barre sans zone système.
  static const double height = 86;

  /// Hauteur minimale nécessaire au contenu (marge haute + icône + libellé).
  static const double _contentHeight = 62;

  /// Taille visuelle des icônes d'onglet.
  static const double iconSize = 26;

  /// Diamètre du bouton central de publication.
  static const double fabSize = 56;

  final List<GnBottomNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    // `viewPadding` reste renseigné même si un parent a retiré `padding`.
    final media = MediaQuery.of(context);
    final inset = math.max(media.padding.bottom, media.viewPadding.bottom);
    final totalHeight = math.max(height, _contentHeight + inset);

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.navBg,
        border: Border(top: BorderSide(color: AppColors.navBorder)),
      ),
      child: SizedBox(
        height: totalHeight,
        child: Padding(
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
                  child: InkWell(
                    onTap: () => onTap(index),
                    splashFactory: NoSplash.splashFactory,
                    highlightColor: AppColors.accentTint12,
                    hoverColor: Colors.transparent,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _BottomNavIcon(item: item, isActive: isActive),
                          const SizedBox(height: 4),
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
              );
            }),
          ),
        ),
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
      // Le bouton déborde vers le haut mais n'occupe dans la mise en page que
      // la hauteur d'une icône : son libellé reste aligné avec les autres
      // onglets, au-dessus de la barre de geste.
      return SizedBox.square(
        dimension: icon + 2,
        child: OverflowBox(
          minWidth: fab,
          maxWidth: fab,
          minHeight: fab,
          maxHeight: fab,
          child: Transform.translate(
            offset: const Offset(0, -6),
            child: Container(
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
        dimension: icon + 2,
        child: Center(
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
        ),
      ),
    );
  }
}
