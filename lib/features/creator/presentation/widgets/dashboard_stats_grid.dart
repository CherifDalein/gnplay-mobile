import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../domain/creator_analytics.dart';

/// Les trois chiffres clés du créateur sur une seule ligne : vidéos, vues,
/// abonnés. Le revenu du mois est dans le bloc de solde ; le détail est dans
/// Gains et dans la fiche de chaque vidéo.
class DashboardStatsGrid extends StatelessWidget {
  const DashboardStatsGrid({super.key, required this.analytics});

  final CreatorAnalytics analytics;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // `total_videos` compte toutes les vidéos du créateur (brouillons,
          // en traitement, échecs…), pas seulement les publiées.
          _Stat(label: 'Vidéos', value: formatGrouped(analytics.totalVideos)),
          const _Separator(),
          _Stat(label: 'Vues', value: formatGrouped(analytics.totalViews)),
          const _Separator(),
          _Stat(
            label: 'Abonnés',
            value: formatGrouped(analytics.totalFollowers),
          ),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator();

  @override
  Widget build(BuildContext context) =>
      const VerticalDivider(width: 1, thickness: 1, color: AppColors.border1);
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        container: true,
        label: '$label : $value',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Un grand nombre rétrécit au lieu d'être coupé.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: AppTextStyles.statValue.copyWith(
                    color: AppColors.text1,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x1),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
