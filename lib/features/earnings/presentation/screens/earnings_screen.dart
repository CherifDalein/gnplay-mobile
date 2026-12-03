import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/locale/currency_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../creator/domain/creator_dashboard.dart';
import '../../../creator/domain/payout_request.dart';
import '../../../creator/domain/wallet_ledger_entry.dart';
import '../../../creator/presentation/providers/creator_dashboard_provider.dart';
import '../../../creator/presentation/providers/creator_wallet_provider.dart';
import '../../../creator/presentation/providers/payout_providers.dart';
import '../../../creator/presentation/widgets/creator_content_widgets.dart';
import '../widgets/topup_sheet.dart';

class EarningsScreen extends ConsumerStatefulWidget {
  const EarningsScreen({super.key});

  @override
  ConsumerState<EarningsScreen> createState() => _EarningsScreenState();
}

class _EarningsScreenState extends ConsumerState<EarningsScreen> {
  bool _showTip = false;
  bool _allPayouts = false;

  @override
  Widget build(BuildContext context) {
    final dashboardState = ref.watch(creatorDashboardProvider);
    final ledgerState = ref.watch(creatorWalletLedgerProvider);
    final payoutsState = ref.watch(payoutsProvider);
    final currency = ref.watch(userCurrencyProvider);

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: RefreshIndicator(
            color: AppColors.accent500,
            backgroundColor: AppColors.surface1,
            onRefresh: () async {
              ref.invalidate(creatorDashboardProvider);
              ref.invalidate(creatorWalletLedgerProvider);
              ref.invalidate(payoutsProvider);
              await Future.wait([
                ref
                    .read(creatorDashboardProvider.future)
                    .then((_) {})
                    .catchError((_) {}),
                ref
                    .read(creatorWalletLedgerProvider.future)
                    .then((_) {})
                    .catchError((_) {}),
                ref
                    .read(payoutsProvider.future)
                    .then((_) {})
                    .catchError((_) {}),
              ]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 116),
              children: [
                Text(
                  'Portefeuille',
                  style: AppTextStyles.title.copyWith(
                    color: AppColors.text1,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(height: 16),
                ...dashboardState.when(
                  data: (dashboard) => [
                    _BalanceCards(
                      dashboard: dashboard,
                      currency: currency,
                      onInfoTap: () => setState(() => _showTip = !_showTip),
                    ),
                    if (_showTip) ...[
                      const SizedBox(height: 10),
                      GnCard(
                        radius: AppRadii.md,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 11,
                        ),
                        child: Text(
                          'Le solde retirable ne compte que vos gains de ventes. '
                          'Il peut être inférieur au portefeuille si vous avez '
                          'rechargé votre compte pour acheter des vidéos.',
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.text2,
                            height: 16 / 11,
                          ),
                        ),
                      ),
                    ],
                  ],
                  loading: () => const [GnLoadingState(topPadding: 40)],
                  error: (error, _) => [
                    GnAsyncError(
                      message: friendlyErrorMessage(error),
                      topPadding: 24,
                      onRetry: () => ref.invalidate(creatorDashboardProvider),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: GnButton(
                        label: 'Retirer mes gains',
                        onPressed: () => context.push('/payout'),
                      ),
                    ),
                    const SizedBox(width: 11),
                    GnButton(
                      label: 'Recharger',
                      variant: GnButtonVariant.ghost,
                      expand: false,
                      onPressed: () => showTopupSheet(context),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Mes retraits',
                  style: AppTextStyles.heading.copyWith(
                    color: AppColors.text1,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                ...payoutsState.when(
                  data: (payouts) => _payoutRows(payouts, currency),
                  loading: () => const [GnLoadingState(topPadding: 20)],
                  error: (error, _) => [
                    GnAsyncError(
                      message: friendlyErrorMessage(error),
                      topPadding: 16,
                      onRetry: () => ref.invalidate(payoutsProvider),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Historique',
                  style: AppTextStyles.heading.copyWith(
                    color: AppColors.text1,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                ...ledgerState.when(
                  data: (ledger) => ledger.entries.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              'Aucune transaction pour le moment.',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.text3,
                              ),
                            ),
                          ),
                        ]
                      : [
                          for (final entry in ledger.entries)
                            _LedgerTile(
                              entry: entry,
                              onTap: entry.payoutId == null
                                  ? null
                                  : () => context.push(
                                      '/payout/${entry.payoutId}',
                                    ),
                            ),
                          if (ledger.hasMore || ledger.loadMoreError != null)
                            _LoadMore(
                              loading: ledger.loadingMore,
                              error: ledger.loadMoreError,
                              onTap: () => ref
                                  .read(creatorWalletLedgerProvider.notifier)
                                  .loadMore(),
                            ),
                        ],
                  loading: () => const [GnLoadingState(topPadding: 30)],
                  error: (error, _) => [
                    GnAsyncError(
                      message: friendlyErrorMessage(error),
                      topPadding: 24,
                      onRetry: () =>
                          ref.invalidate(creatorWalletLedgerProvider),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _payoutRows(List<PayoutRequestRecord> payouts, String currency) {
    if (payouts.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            'Aucun retrait pour le moment.',
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: AppColors.text3),
          ),
        ),
      ];
    }
    final sorted = [...payouts]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final visible = _allPayouts ? sorted : sorted.take(_payoutPreview).toList();
    return [
      for (final payout in visible)
        _PayoutTile(
          payout: payout,
          currency: currency,
          onTap: () => context.push('/payout/${payout.id}'),
        ),
      if (sorted.length > _payoutPreview)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Center(
            child: TextButton(
              onPressed: () => setState(() => _allPayouts = !_allPayouts),
              child: Text(
                _allPayouts ? 'Voir moins' : 'Voir tous les retraits',
                style: AppTextStyles.label.copyWith(color: AppColors.accent300),
              ),
            ),
          ),
        ),
    ];
  }
}

const _payoutPreview = 5;

class _BalanceCards extends StatelessWidget {
  const _BalanceCards({
    required this.dashboard,
    required this.currency,
    required this.onInfoTap,
  });

  final CreatorDashboard dashboard;
  final String currency;
  final VoidCallback onInfoTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GnCard(
            child: _BalanceCardContent(
              label: 'PORTEFEUILLE',
              value: formatMoney(dashboard.walletBalance, withCurrency: false),
              caption: '$currency · tout confondu',
              valueColor: AppColors.text1,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: AppGradients.brandSoft,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(color: AppColors.brand500),
            ),
            child: _BalanceCardContent(
              label: 'RETIRABLE',
              value: formatMoney(
                dashboard.withdrawableBalance,
                withCurrency: false,
              ),
              caption: '$currency · gains nets',
              labelColor: const Color(0xBFFFFFFF),
              captionColor: const Color(0x99FFFFFF),
              valueColor: AppColors.accent300,
              trailing: InkWell(
                onTap: onInfoTap,
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: GnLineIcon(
                    GnLineIconData.info,
                    color: AppColors.text2,
                    size: 13,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BalanceCardContent extends StatelessWidget {
  const _BalanceCardContent({
    required this.label,
    required this.value,
    required this.caption,
    required this.valueColor,
    this.labelColor = AppColors.text3,
    this.captionColor = AppColors.text3,
    this.trailing,
  });

  final String label;
  final String value;
  final String caption;
  final Color valueColor;
  final Color labelColor;
  final Color captionColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.micro.copyWith(
                  color: labelColor,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppTextStyles.displayMd.copyWith(
              color: valueColor,
              fontSize: 20,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.micro.copyWith(
            color: captionColor,
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }
}

class _LedgerTile extends StatelessWidget {
  const _LedgerTile({required this.entry, this.onTap});

  final WalletLedgerEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = _colorsFor(entry);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.surface1)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(11),
              ),
              child: GnLineIcon(
                entry.amount >= 0
                    ? GnLineIconData.arrowDown
                    : GnLineIconData.arrowUp,
                color: colors.foreground,
                size: 16,
                strokeWidth: 2,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label.copyWith(
                      color: AppColors.text1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.createdAt == null
                        ? ''
                        : formatDayTime(entry.createdAt!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.text3,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              formatSignedAmount(entry.amount),
              style: AppTextStyles.display(
                color: colors.foreground,
                size: 13,
                weight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _LedgerColors _colorsFor(WalletLedgerEntry entry) {
    return switch (entry.kind) {
      WalletLedgerKind.sale => const _LedgerColors(
        background: AppColors.successBg,
        foreground: AppColors.success,
      ),
      WalletLedgerKind.payout => const _LedgerColors(
        background: Color(0x2EA8123B),
        foreground: AppColors.brand500,
      ),
      WalletLedgerKind.topup => const _LedgerColors(
        background: AppColors.infoBg,
        foreground: AppColors.info,
      ),
      WalletLedgerKind.purchase => const _LedgerColors(
        background: Color(0xFF22222A),
        foreground: AppColors.text2,
      ),
      WalletLedgerKind.refund => const _LedgerColors(
        background: AppColors.warningBg,
        foreground: AppColors.warning,
      ),
      WalletLedgerKind.neutral => const _LedgerColors(
        background: Color(0xFF22222A),
        foreground: AppColors.text2,
      ),
    };
  }
}

class _LedgerColors {
  const _LedgerColors({required this.background, required this.foreground});

  final Color background;
  final Color foreground;
}

class _LoadMore extends StatelessWidget {
  const _LoadMore({
    required this.loading,
    required this.error,
    required this.onTap,
  });

  final bool loading;
  final Object? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                friendlyErrorMessage(error!),
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: AppColors.danger),
              ),
            ),
          if (loading)
            const SizedBox(
              height: 36,
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.accent500,
                  ),
                ),
              ),
            )
          else
            GnButton(
              label: error == null ? 'Charger plus' : 'Réessayer',
              variant: GnButtonVariant.ghost,
              expand: false,
              onPressed: onTap,
            ),
        ],
      ),
    );
  }
}

class _PayoutTile extends StatelessWidget {
  const _PayoutTile({
    required this.payout,
    required this.currency,
    required this.onTap,
  });

  final PayoutRequestRecord payout;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (payout.status) {
      PayoutStatus.pending => ('En attente', GnStatusTone.warning),
      PayoutStatus.processing => ('En cours', GnStatusTone.info),
      PayoutStatus.completed => ('Terminé', GnStatusTone.success),
      PayoutStatus.failed => ('Échoué', GnStatusTone.danger),
      PayoutStatus.cancelled => ('Annulé', GnStatusTone.neutral),
    };
    final operator = payout.operator.trim();
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.surface1)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    operator.isEmpty ? 'Retrait' : 'Retrait $operator',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.label.copyWith(
                      color: AppColors.text1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    formatDayTime(payout.createdAt),
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.text3,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatMoney(payout.amount, currency: currency),
                  style: AppTextStyles.display(
                    color: AppColors.text1,
                    size: 13,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                GnStatusPill(label: label, tone: tone),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
