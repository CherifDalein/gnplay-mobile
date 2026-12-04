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
                title: 'Réglages & sécurité',
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 0),
                onBack: () => _goBack(context),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 116),
                  children: [
                    const _SectionLabel('APPAREILS ET NOTIFICATIONS'),
                    const SizedBox(height: 9),
                    GnCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _Row(
                            icon: GnLineIconData.device,
                            label: 'Appareils connectés',
                            onTap: () => context.push('/devices'),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          _Row(
                            icon: GnLineIconData.bell,
                            label: 'Notifications',
                            onTap: () => context.push('/notifications'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionLabel('SÉCURITÉ'),
                    const SizedBox(height: 9),
                    GnCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _Row(
                            icon: GnLineIconData.lock,
                            label: 'Changer le mot de passe',
                            onTap: isBusy
                                ? null
                                : () => context.push('/forgot-password'),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          _Row(
                            icon: GnLineIconData.logout,
                            label: 'Se déconnecter de cet appareil',
                            onTap: isBusy
                                ? null
                                : () => _logoutThisDevice(context, ref),
                          ),
                          const Divider(height: 1, color: AppColors.border2),
                          _Row(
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
                    const _SectionLabel('À PROPOS'),
                    const SizedBox(height: 9),
                    GnCard(
                      child: Text(
                        '${AppInfo.name} · version ${AppInfo.version}',
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.text3,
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: AppTextStyles.micro.copyWith(
        color: AppColors.text3,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final GnLineIconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.text1;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        child: Row(
          children: [
            GnLineIcon(icon, size: 18, color: danger ? color : AppColors.text2),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.body.copyWith(color: color),
              ),
            ),
            const GnLineIcon(
              GnLineIconData.chevronRight,
              size: 18,
              color: AppColors.text4,
            ),
          ],
        ),
      ),
    );
  }
}
