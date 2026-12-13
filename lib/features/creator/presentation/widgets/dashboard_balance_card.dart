import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';

/// Bloc « Solde disponible » de l'accueil, sans carte : un libellé discret,
/// le montant en typographie dominante, puis le gain du mois et l'accès au
/// retrait sur une même ligne. Le retrait n'apparaît que s'il y a quelque
/// chose à retirer. Le solde du portefeuille (recharges) reste dans l'onglet
/// Gains : il ne se confond pas avec les gains.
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Solde disponible',
          style: AppTextStyles.label.copyWith(
            color: AppColors.text2,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: AppSpacing.x1),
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
        // `Wrap` : avec une grande police ou un long montant, le lien de
        // retrait passe sous le gain du mois au lieu de déborder.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.x1),
              child: Text.rich(
                TextSpan(
                  style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
                  children: [
                    const TextSpan(text: 'Ce mois-ci : '),
                    TextSpan(
                      text:
                          '+${formatMoney(revenueThisMonth, currency: currency)}',
                      style: const TextStyle(
                        color: AppColors.success,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (withdrawableBalance > 0)
              TextButton(
                onPressed: onWithdraw,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent500,
                  textStyle: AppTextStyles.label.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.only(left: AppSpacing.x3),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'Retirer mes gains',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(width: 2),
                    GnLineIcon(
                      GnLineIconData.chevronRight,
                      size: 16,
                      color: AppColors.accent500,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
