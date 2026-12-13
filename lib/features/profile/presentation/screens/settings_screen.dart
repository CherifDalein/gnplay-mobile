import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/app_info.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/error_message.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../auth/presentation/providers/auth_controller.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBusy = ref.watch(authControllerProvider).isLoading;

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: Column(
            children: [
              GnScreenHeader(
                title: 'Réglages et sécurité',
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 0),
                onBack: () => _goBack(context),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 116),
                  children: [
                    const GnSectionLabel('APPAREILS ET NOTIFICATIONS'),
                    const SizedBox(height: 9),
                    GnCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          GnNavRow(
                            icon: GnLineIconData.device,
                            label: 'Appareils connectés',
                            onTap: () => context.push('/devices'),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          GnNavRow(
                            icon: GnLineIconData.bell,
                            label: 'Notifications',
                            onTap: () => context.push('/notifications'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const GnSectionLabel('SÉCURITÉ'),
                    const SizedBox(height: 9),
                    GnCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          GnNavRow(
                            icon: GnLineIconData.lock,
                            label: 'Changer le mot de passe',
                            onTap: isBusy
                                ? null
                                : () => context.push('/forgot-password'),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          GnNavRow(
                            icon: GnLineIconData.logout,
                            label: 'Se déconnecter de cet appareil',
                            onTap: isBusy
                                ? null
                                : () => _logoutThisDevice(context, ref),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          GnNavRow(
                            icon: GnLineIconData.shield,
                            label: 'Se déconnecter de tous les appareils',
                            danger: true,
                            onTap: isBusy
                                ? null
                                : () => _confirmLogoutAll(context, ref),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const GnSectionLabel('À PROPOS'),
                    const SizedBox(height: 9),
                    GnCard(
                      child: Text(
                        '${AppInfo.name} · version ${AppInfo.version}',
                        style: AppTextStyles.body.copyWith(
                          color: AppColors.text2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logoutThisDevice(BuildContext context, WidgetRef ref) async {
    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) context.go('/login');
  }

  Future<void> _confirmLogoutAll(BuildContext context, WidgetRef ref) async {
    final confirmed = await showGnConfirmSheet(
      context,
      title: 'Déconnexion de tous les appareils',
      message:
          'Toutes vos sessions actives seront révoquées, y compris celle-ci.',
      confirmLabel: 'Déconnecter',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(authControllerProvider.notifier).logoutAllDevices();
    } catch (error) {
      if (!context.mounted) return;
      showGnToast(
        context,
        '${friendlyErrorMessage(error)} Les autres appareils n’ont pas été déconnectés.',
        tone: GnToastTone.error,
      );
      return;
    }
    if (context.mounted) context.go('/login');
  }

  void _goBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/profile');
    }
  }
}
