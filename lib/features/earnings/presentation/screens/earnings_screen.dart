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
                Semantics(
                  header: true,
                  child: Text(
                    'Gains',
                    style: AppTextStyles.screenTitle.copyWith(
                      color: AppColors.text1,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.x4),
                ...dashboardState.when(
                  data: (dashboard) => [
                    _BalanceBlock(dashboard: dashboard, currency: currency),
                    const SizedBox(height: AppSpacing.x4),
                    if (dashboard.withdrawableBalance > 0)
                      GnButton(
                        label: 'Retirer mes gains',
                        onPressed: () => context.push('/payout'),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.x2,
                        ),
                        child: Text(
                          'Aucun gain à retirer pour le moment. '
                          'Vos gains de ventes apparaîtront ici.',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.body.copyWith(
                            color: AppColors.text2,
                          ),
                        ),
                      ),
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
                // La recharge ne dépend pas du chargement des soldes.
                const SizedBox(height: AppSpacing.x2),
                GnButton(
                  label: 'Recharger mon portefeuille',
                  variant: GnButtonVariant.ghost,
                  onPressed: () => showTopupSheet(context),
                ),
                const SizedBox(height: 24),
                Text(
                  'Mes retraits',
                  style: AppTextStyles.heading.copyWith(color: AppColors.text1),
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
                  style: AppTextStyles.heading.copyWith(color: AppColors.text1),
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
                              style: AppTextStyles.body.copyWith(
                                color: AppColors.text2,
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
            style: AppTextStyles.body.copyWith(color: AppColors.text2),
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

/// Gains : le montant retirable domine ; le revenu du mois et le solde du
/// portefeuille (qui comprend aussi les recharges) sont distingués par leur
/// libellé, jamais mélangés.
class _BalanceBlock extends StatelessWidget {
  const _BalanceBlock({required this.dashboard, required this.currency});

  final CreatorDashboard dashboard;
  final String currency;

  @override
  Widget build(BuildContext context) {
    // Pas de carte : libellé, montant dominant, puis deux lignes de détail
    // séparées par un filet.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Solde disponible',
            style: AppTextStyles.label.copyWith(color: AppColors.text2),
          ),
          const SizedBox(height: AppSpacing.x2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatMoney(
                    dashboard.withdrawableBalance,
                    withCurrency: false,
                  ),
                  style: AppTextStyles.displayLg.copyWith(
                    color: AppColors.text1,
                    fontSize: 52,
                    height: 1.05,
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Text(
                  currency,
                  style: AppTextStyles.title.copyWith(color: AppColors.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x1),
          Text(
            'Gains de vos ventes, que vous pouvez retirer.',
            style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
          ),
          const SizedBox(height: AppSpacing.x4),
          const Divider(),
          const SizedBox(height: AppSpacing.x3),
          _BalanceLine(
            label: 'Revenus ce mois-ci',
            value:
                '+${formatMoney(dashboard.analytics.revenueThisMonth, currency: currency)}',
            valueColor: AppColors.success,
          ),
          const SizedBox(height: AppSpacing.x2),
          _BalanceLine(
            label: 'Portefeuille (recharges comprises)',
            value: formatMoney(dashboard.walletBalance, currency: currency),
          ),
        ],
      ),
    );
  }
}

class _BalanceLine extends StatelessWidget {
  const _BalanceLine({
    required this.label,
    required this.value,
    this.valueColor = AppColors.text1,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
          ),
        ),
        const SizedBox(width: AppSpacing.x3),
        Text(
          value,
          style: AppTextStyles.label.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w700,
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
    // Une ligne de relevé : nature et date à gauche, montant signé à droite.
    // Le signe (+ / −) porte l'information, la couleur ne fait que l'appuyer.
    final credit = entry.amount >= 0;
    final amountColor = switch (entry.kind) {
      WalletLedgerKind.sale || WalletLedgerKind.refund => AppColors.success,
      _ => credit ? AppColors.success : AppColors.text1,
    };

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border1)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.label,
                    maxLines: 2,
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
                    style: AppTextStyles.bodySm.copyWith(
                      color: AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  formatSignedAmount(entry.amount),
                  maxLines: 1,
                  style: AppTextStyles.display(
                    color: amountColor,
                    size: 15,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const GnLineIcon(
                GnLineIconData.chevronRight,
                size: 16,
                color: AppColors.text3,
              ),
            ],
          ],
        ),
      ),
    );
  }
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
                style: AppTextStyles.bodySm.copyWith(color: AppColors.danger),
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
          border: Border(bottom: BorderSide(color: AppColors.border1)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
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
                    style: AppTextStyles.bodySm.copyWith(
                      color: AppColors.text2,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Souple : un grand montant ou une police agrandie rétrécit le
            // montant au lieu de déborder.
            Flexible(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formatMoney(payout.amount, currency: currency),
                      maxLines: 1,
                      style: AppTextStyles.display(
                        color: AppColors.text1,
                        size: 14,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  GnStatusPill(label: label, tone: tone),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
