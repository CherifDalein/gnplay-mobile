import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import 'gn_line_icon.dart';

/// Étiquette de groupe au-dessus d'une liste de lignes (« MON COMPTE »).
class GnSectionLabel extends StatelessWidget {
  const GnSectionLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        label.toUpperCase(),
        style: AppTextStyles.sectionLabel.copyWith(color: AppColors.text2),
      ),
    );
  }
}

/// Ligne de liste : icône, libellé, valeur ou pastille facultatives, chevron.
///
/// Sans [onTap], la ligne est une simple information (pas de chevron).
/// [danger] colore l'icône et le libellé en rouge (action destructive).
class GnNavRow extends StatelessWidget {
  const GnNavRow({
    super.key,
    required this.label,
    this.icon,
    this.value,
    this.badge,
    this.onTap,
    this.danger = false,
  });

  final String label;
  final GnLineIconData? icon;

  /// Valeur affichée à droite (ex. « Guinée · Français »).
  final String? value;

  /// Compteur affiché dans une pastille or (ex. non lues).
  final String? badge;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.text1;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x4,
          vertical: AppSpacing.x3,
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              GnLineIcon(
                icon!,
                size: 20,
                color: danger ? color : AppColors.text2,
              ),
              const SizedBox(width: AppSpacing.x3),
            ],
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.body.copyWith(color: color),
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: AppSpacing.x2),
              Flexible(
                child: Text(
                  value!,
                  textAlign: TextAlign.right,
                  style: AppTextStyles.body.copyWith(color: AppColors.text2),
                ),
              ),
            ],
            if (badge != null) ...[
              const SizedBox(width: AppSpacing.x2),
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                height: 22,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.accent500,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  badge!,
                  style: AppTextStyles.micro.copyWith(
                    color: AppColors.textInverse,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
            if (onTap != null) ...[
              const SizedBox(width: AppSpacing.x2),
              const GnLineIcon(
                GnLineIconData.chevronRight,
                size: 18,
                color: AppColors.text3,
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: badge == null ? label : '$label, $badge',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}
