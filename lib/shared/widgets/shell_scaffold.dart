import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../features/videos/presentation/playback_signal.dart';
import 'design_system/gn_design_system.dart';

class ShellScaffold extends StatelessWidget {
  const ShellScaffold({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _tabs = [
    GnBottomNavItem(
      icon: GnLineIcon(GnLineIconData.home, color: AppColors.text2),
      activeIcon: GnLineIcon(
        GnLineIconData.home,
        color: AppColors.accent500,
        filled: true,
      ),
      label: 'Accueil',
    ),
    GnBottomNavItem(
      icon: GnLineIcon(GnLineIconData.video, color: AppColors.text2),
      activeIcon: GnLineIcon(
        GnLineIconData.video,
        color: AppColors.accent500,
        filled: true,
      ),
      label: 'Vidéos',
    ),
    GnBottomNavItem(
      icon: GnLineIcon(
        GnLineIconData.plus,
        color: AppColors.textInverse,
        size: 28,
        strokeWidth: 2.4,
      ),
      label: 'Publier',
      isFab: true,
    ),
    GnBottomNavItem(
      icon: GnLineIcon(GnLineIconData.wallet, color: AppColors.text2),
      activeIcon: GnLineIcon(
        GnLineIconData.wallet,
        color: AppColors.accent500,
        filled: true,
      ),
      label: 'Gains',
    ),
    GnBottomNavItem(
      icon: GnLineIcon(GnLineIconData.user, color: AppColors.text2),
      activeIcon: GnLineIcon(
        GnLineIconData.user,
        color: AppColors.accent500,
        filled: true,
      ),
      label: 'Profil',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: navigationShell,
      bottomNavigationBar: GnBottomNav(
        currentIndex: navigationShell.currentIndex,
        onTap: (index) {
          // Aucune lecture ne doit continuer d'un onglet à l'autre.
          if (index != navigationShell.currentIndex) requestStopPlayback();
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        items: _tabs,
      ),
    );
  }
}
