import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';

/// Bloc « Solde disponible » de l'accueil : le montant retirable domine,
/// suivi du revenu du mois. Le bouton de retrait n'apparaît que s'il y a
/// quelque chose à retirer. Le solde du portefeuille (recharges) reste dans
/// l'onglet Gains : il ne se confond pas avec les gains.
class DashboardBalanceCard extends StatelessWidget {
  const DashboardBalanceCard({
    super.key,
    required this.withdrawableBalance,
    required this.revenueThisMonth,
    required this.currency,
    required this.onWithdraw,
  });

  final int withdrawableBalance;
  final int revenueThisMonth;
  final String currency;
  final VoidCallback onWithdraw;

  @override
  Widget build(BuildContext context) {
    return GnCard(
      radius: AppRadii.r18,
      padding: const EdgeInsets.all(AppSpacing.x5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Solde disponible',
            style: AppTextStyles.label.copyWith(color: AppColors.text2),
          ),
          const SizedBox(height: AppSpacing.x2),
          // Un gros montant rétrécit plutôt que de passer à la ligne.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  formatMoney(withdrawableBalance, withCurrency: false),
                  style: AppTextStyles.displayLg.copyWith(
                    color: AppColors.text1,
                    fontSize: 36,
                  ),
                ),
                const SizedBox(width: AppSpacing.x2),
                Text(
                  currency,
                  style: AppTextStyles.heading.copyWith(color: AppColors.text2),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.x2),
          Text.rich(
            TextSpan(
              style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
              children: [
                const TextSpan(text: 'Ce mois-ci : '),
                TextSpan(
                  text: '+${formatMoney(revenueThisMonth, currency: currency)}',
                  style: const TextStyle(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (withdrawableBalance > 0) ...[
            const SizedBox(height: AppSpacing.x4),
            GnButton(
              label: 'Retirer mes gains',
              variant: GnButtonVariant.secondary,
              onPressed: onWithdraw,
            ),
          ],
        ],
      ),
    );
  }
}
