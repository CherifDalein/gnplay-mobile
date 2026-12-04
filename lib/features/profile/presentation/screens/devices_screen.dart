import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/error_message.dart';
import '../../../../shared/utils/relative_time.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../auth/domain/device.dart';
import '../providers/device_provider.dart';

/// Nombre maximal d'appareils actifs (réglé côté serveur : au-delà, le plus
/// ancien est désactivé automatiquement).
const int maxActiveDevices = 3;

class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  String? _revokingId;

  @override
  Widget build(BuildContext context) {
    final devicesState = ref.watch(devicesProvider);
    final devices = devicesState.valueOrNull;
    final currentDevice = ref.watch(currentDeviceIdProvider);
    final currentDeviceId = currentDevice.valueOrNull;
    final activeCount = (devices ?? const <Device>[])
        .where((d) => d.isActive)
        .length;

    Widget body;
    if (devices == null && devicesState.hasError) {
      body = GnErrorView(
        title: 'Impossible de charger les appareils',
        message: friendlyErrorMessage(devicesState.error!),
        onRetry: () => ref.invalidate(devicesProvider),
      );
    } else if (devices == null || currentDevice.isLoading) {
      // On attend aussi l'identifiant de cet appareil : sans lui, on ne
      // saurait pas masquer « Révoquer » sur la ligne de l'appareil courant.
      body = const GnLoadingView();
    } else {
      body = RefreshIndicator(
        color: AppColors.accent500,
        backgroundColor: AppColors.surface1,
        onRefresh: () async {
          try {
            ref.invalidate(devicesProvider);
            await ref.read(devicesProvider.future);
          } catch (error) {
            if (context.mounted) {
              showGnToast(
                context,
                friendlyErrorMessage(error),
                tone: GnToastTone.error,
              );
            }
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 116),
          children: [
            _Quota(activeCount: activeCount),
            const SizedBox(height: 12),
            GnBanner(
              tone: activeCount >= maxActiveDevices
                  ? GnBannerTone.warning
                  : GnBannerTone.info,
              message:
                  'Vous pouvez avoir $maxActiveDevices appareils actifs. '
                  'Si vous en connectez un nouveau, le plus ancien est '
                  'déconnecté automatiquement.',
            ),
            const SizedBox(height: 14),
            if (devices.isEmpty)
              const GnEmptyView(
                compact: true,
                title: 'Aucun appareil enregistré',
                message: 'Reconnectez-vous pour enregistrer cet appareil.',
                icon: GnLineIcon(GnLineIconData.device, size: 20),
              )
            else
              for (final device in devices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DeviceCard(
                    device: device,
                    isCurrent: device.deviceId == currentDeviceId,
                    isRevoking: _revokingId == device.id,
                    disabled: _revokingId != null,
                    onRevoke: () => _confirmRevoke(device),
                  ),
                ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: Column(
            children: [
              GnScreenHeader(
                title: 'Appareils connectés',
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 0),
                onBack: () => _goBack(context),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmRevoke(Device device) async {
    // Garde-fou : révoquer cet appareil laisserait l'app connectée sans
    // appareil enregistré (lecture vidéo impossible).
    if (device.deviceId == ref.read(currentDeviceIdProvider).valueOrNull) {
      return;
    }
    final name = _deviceLabel(device);
    final confirmed = await showGnConfirmSheet(
      context,
      title: device.isActive
          ? 'Révoquer cet appareil ?'
          : 'Retirer cet appareil ?',
      message: device.isActive
          ? '« $name » sera déconnecté et devra se reconnecter pour '
                'accéder à votre compte.'
          : '« $name » sera retiré de la liste.',
      confirmLabel: device.isActive ? 'Révoquer' : 'Retirer',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _revokingId = device.id);
    final ok = await ref
        .read(deviceRevokeControllerProvider.notifier)
        .revoke(device.id);
    final error = ref.read(deviceRevokeControllerProvider).error;
    if (!mounted) return;
    setState(() => _revokingId = null);
    if (ok) {
      showGnToast(
        context,
        device.isActive ? 'Appareil révoqué.' : 'Appareil retiré.',
        tone: GnToastTone.success,
      );
    } else {
      showGnToast(
        context,
        error == null ? 'L’opération a échoué.' : friendlyErrorMessage(error),
        tone: GnToastTone.error,
      );
    }
  }

  void _goBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/profile');
    }
  }
}

String _deviceLabel(Device device) {
  final name = device.deviceName?.trim();
  if (name != null && name.isNotEmpty) return name;
  return device.platform ?? 'Appareil';
}

class _Quota extends StatelessWidget {
  const _Quota({required this.activeCount});

  final int activeCount;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '$activeCount/$maxActiveDevices appareils actifs',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.label.copyWith(color: AppColors.text2),
          ),
        ),
        const SizedBox(width: 8),
        for (var i = 0; i < maxActiveDevices; i++)
          Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
            child: Container(
              width: 22,
              height: 5,
              decoration: BoxDecoration(
                color: i < activeCount
                    ? AppColors.accent500
                    : AppColors.border1,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({
    required this.device,
    required this.isCurrent,
    required this.isRevoking,
    required this.disabled,
    required this.onRevoke,
  });

  final Device device;
  final bool isCurrent;
  final bool isRevoking;
  final bool disabled;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final platform = (device.platform ?? '').toLowerCase();
    final isDesktop =
        platform.contains('mac') ||
        platform.contains('windows') ||
        platform.contains('linux') ||
        platform.contains('web');
    return GnCard(
      radius: 14,
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.bgApp,
              border: Border.all(color: AppColors.border1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: GnLineIcon(
              isDesktop ? GnLineIconData.monitor : GnLineIconData.phone,
              size: 17,
              color: AppColors.text2,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 7,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _deviceLabel(device),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(
                        color: AppColors.text1,
                      ),
                    ),
                    if (isCurrent)
                      const GnStatusPill(
                        label: 'CET APPAREIL',
                        tone: GnStatusTone.success,
                      )
                    else if (!device.isActive)
                      const GnStatusPill(label: 'INACTIF'),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _metaLabel(device),
                  style: AppTextStyles.caption.copyWith(color: AppColors.text3),
                ),
              ],
            ),
          ),
          if (!isCurrent)
            GnButton(
              label: device.isActive ? 'Révoquer' : 'Retirer',
              variant: GnButtonVariant.danger,
              size: GnButtonSize.sm,
              expand: false,
              isLoading: isRevoking,
              onPressed: disabled ? null : onRevoke,
            ),
        ],
      ),
    );
  }

  String _metaLabel(Device device) {
    final platform = device.platform;
    final lastSeen = device.lastSeenAt;
    if (platform == null && lastSeen == null) {
      return 'Dernière activité inconnue';
    }
    final seen = lastSeen == null
        ? ''
        : DateTime.now().difference(lastSeen).inMinutes < 2
        ? ' · actif maintenant'
        : ' · ${relativeTimeFr(lastSeen)}';
    return '${platform ?? 'Appareil'}$seen';
  }
}
