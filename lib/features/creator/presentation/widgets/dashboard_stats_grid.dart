import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../domain/creator_analytics.dart';

/// Les chiffres clés du créateur en composition asymétrique : les vues, qui
/// disent si l'audience suit, dominent à gauche ; les vidéos et les abonnés
/// sont empilés à droite, en second plan. Le revenu du mois est dans le bloc
/// de solde ; le détail est dans Gains et dans la fiche de chaque vidéo.
class DashboardStatsGrid extends StatelessWidget {
  const DashboardStatsGrid({super.key, required this.analytics});

  final CreatorAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: AppColors.border1),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.x4),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 5,
                child: _Stat(
                  label: 'Vues',
                  value: formatGrouped(analytics.totalViews),
                  big: true,
                ),
              ),
              const VerticalDivider(
                width: AppSpacing.x5,
                thickness: 1,
                color: AppColors.border1,
              ),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // `total_videos` compte toutes les vidéos du créateur
                    // (brouillons, en traitement, échecs…), pas seulement les
                    // publiées.
                    _Stat(
                      label: 'Vidéos',
                      value: formatGrouped(analytics.totalVideos),
                    ),
                    const SizedBox(height: AppSpacing.x3),
                    _Stat(
                      label: 'Abonnés',
                      value: formatGrouped(analytics.totalFollowers),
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
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.big = false});

  final String label;
  final String value;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '$label : $value',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Un grand nombre rétrécit au lieu d'être coupé.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: (big ? AppTextStyles.amountXl : AppTextStyles.statValue)
                  .copyWith(color: AppColors.text1),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
          ),
        ],
      ),
    );
  }
}
