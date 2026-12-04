import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/error_message.dart';
import '../../../../shared/utils/relative_time.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../domain/app_notification.dart';
import '../providers/notification_provider.dart';

enum _Filter { all, unread }

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsProvider);
    final all = state.valueOrNull;
    final mutation = ref.watch(notificationMutationControllerProvider);
    final unreadCount = all?.where((n) => n.isUnread).length ?? 0;

    Widget body;
    if (all == null && state.hasError) {
      body = GnErrorView(
        title: 'Impossible de charger les notifications',
        message: friendlyErrorMessage(state.error!),
        onRetry: () => ref.invalidate(notificationsProvider),
      );
    } else if (all == null) {
      body = const GnLoadingView();
    } else {
      final shown = _filter == _Filter.unread
          ? all.where((n) => n.isUnread).toList()
          : all;
      body = RefreshIndicator(
        color: AppColors.accent500,
        backgroundColor: AppColors.surface1,
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 116),
          children: [
            GnSegmentedTabs<_Filter>(
              value: _filter,
              onChanged: (value) => setState(() => _filter = value),
              tabs: [
                const GnSegmentedTab(value: _Filter.all, label: 'Toutes'),
                GnSegmentedTab(
                  value: _Filter.unread,
                  label: 'Non lues',
                  count: unreadCount == 0 ? null : unreadCount,
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 48),
                child: GnEmptyView(
                  compact: true,
                  icon: const GnLineIcon(GnLineIconData.bell, size: 20),
                  title: _filter == _Filter.unread
                      ? 'Tout est lu'
                      : 'Aucune notification pour le moment',
                  message: _filter == _Filter.unread
                      ? 'Vous n’avez aucune notification non lue.'
                      : 'Vos alertes apparaîtront ici.',
                ),
              )
            else
              for (final notification in shown)
                _NotificationRow(
                  notification: notification,
                  onTap: () => _open(notification),
                ),
            if (all.length >= ref.watch(notificationsLimitProvider))
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: GnButton(
                  label: 'Voir plus',
                  variant: GnButtonVariant.ghost,
                  size: GnButtonSize.sm,
                  expand: false,
                  onPressed: () =>
                      ref.read(notificationsLimitProvider.notifier).state +=
                          notificationsPageSize,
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
                title: 'Notifications',
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 0),
                onBack: () => _goBack(context),
                actions: [
                  if (unreadCount > 0)
                    GnButton(
                      label: 'Tout lire',
                      variant: GnButtonVariant.ghost,
                      size: GnButtonSize.sm,
                      expand: false,
                      isLoading: mutation.isLoading,
                      onPressed: mutation.isLoading ? null : _markAllRead,
                    ),
                ],
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    try {
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadNotificationCountProvider);
      await ref.read(notificationsProvider.future);
    } catch (error) {
      if (!mounted) return;
      showGnToast(
        context,
        friendlyErrorMessage(error),
        tone: GnToastTone.error,
      );
    }
  }

  Future<void> _markAllRead() async {
    await ref
        .read(notificationMutationControllerProvider.notifier)
        .markAllRead();
    _toastOnError();
  }

  Future<void> _open(AppNotification notification) async {
    final route = notification.targetRoute;
    if (notification.isUnread) {
      await ref
          .read(notificationMutationControllerProvider.notifier)
          .markRead(notification.id);
      if (!mounted) return;
      // L'échec est signalé, mais la destination s'ouvre quand même.
      _toastOnError();
    }
    if (route != null && mounted) context.push(route);
  }

  void _toastOnError() {
    final error = ref.read(notificationMutationControllerProvider).error;
    if (error != null && mounted) {
      showGnToast(
        context,
        friendlyErrorMessage(error),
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

GnLineIconData _iconFor(AppNotification n) => switch (n.kind) {
  NotificationKind.newSale => GnLineIconData.wallet,
  NotificationKind.payoutCompleted => GnLineIconData.checkCircle,
  NotificationKind.payoutFailed => GnLineIconData.alert,
  NotificationKind.videoFailed => GnLineIconData.alert,
  NotificationKind.videoReady ||
  NotificationKind.newVideo => GnLineIconData.video,
  NotificationKind.unknown => GnLineIconData.bell,
};

Color _colorFor(AppNotification n) => switch (n.kind) {
  NotificationKind.payoutCompleted ||
  NotificationKind.videoReady ||
  NotificationKind.newSale => AppColors.success,
  NotificationKind.payoutFailed ||
  NotificationKind.videoFailed => AppColors.danger,
  _ => AppColors.text2,
};

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({required this.notification, required this.onTap});

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = notification.isUnread;
    return Semantics(
      button: true,
      label: unread ? 'Non lue. ${notification.title}' : notification.title,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.surface1)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface1,
                  border: Border.all(color: AppColors.border1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: GnLineIcon(
                  _iconFor(notification),
                  size: 17,
                  color: _colorFor(notification),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: AppTextStyles.label.copyWith(
                        color: AppColors.text1,
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    if ((notification.body ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        notification.body!,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.text3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Text(
                      relativeTimeFr(notification.createdAt),
                      style: AppTextStyles.micro.copyWith(
                        color: AppColors.text3,
                      ),
                    ),
                  ],
                ),
              ),
              if (unread)
                Padding(
                  padding: const EdgeInsets.only(left: 10, top: 6),
                  child: Container(
                    key: const ValueKey('unread-dot'),
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.accent500,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
