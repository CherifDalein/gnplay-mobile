import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';

/// Une ligne « libellé / valeur » du récapitulatif avant débit.
class PayoutSummaryLine {
  const PayoutSummaryLine(this.label, this.value);

  final String label;
  final String value;
}

/// Feuille de récapitulatif affichée avant de débiter le portefeuille :
/// montant, opérateur, numéro (sans frais : le montant reçu est le montant demandé), puis « Annuler » / « Confirmer ».
class PayoutSummarySheet extends StatelessWidget {
  const PayoutSummarySheet({
    super.key,
    required this.amountLabel,
    required this.lines,
    required this.onConfirm,
    required this.onCancel,
  });

  final String amountLabel;
  final List<PayoutSummaryLine> lines;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface1,
        border: Border(top: BorderSide(color: AppColors.border1)),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.sheet),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(22, 24, 22, 30 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Confirmer le retrait',
              style: AppTextStyles.sheetTitle.copyWith(color: AppColors.text1),
            ),
            const SizedBox(height: 6),
            Text(
              'Ce montant sera débité de votre solde retirable.',
              style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                amountLabel,
                style: AppTextStyles.amountXl.copyWith(color: AppColors.text1),
              ),
            ),
            const SizedBox(height: 16),
            GnCard(
              radius: 14,
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < lines.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: i == lines.length - 1
                            ? null
                            : const Border(
                                bottom: BorderSide(color: AppColors.border2),
                              ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            lines[i].label,
                            style: AppTextStyles.bodySm.copyWith(
                              color: AppColors.text2,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              lines[i].value,
                              textAlign: TextAlign.right,
                              style: AppTextStyles.body.copyWith(
                                color: AppColors.text1,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: GnButton(
                    label: 'Annuler',
                    onPressed: onCancel,
                    variant: GnButtonVariant.secondary,
                    height: 48,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: GnButton(
                    label: 'Confirmer',
                    onPressed: onConfirm,
                    height: 48,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Affiche le récapitulatif et renvoie `true` seulement si l'utilisateur
/// confirme (fermer la feuille ou annuler renvoie `false`).
Future<bool> showPayoutSummarySheet(
  BuildContext context, {
  required String amountLabel,
  required List<PayoutSummaryLine> lines,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: AppColors.scrim,
    elevation: 0,
    builder: (sheetContext) => PayoutSummarySheet(
      amountLabel: amountLabel,
      lines: lines,
      onConfirm: () => Navigator.of(sheetContext).pop(true),
      onCancel: () => Navigator.of(sheetContext).pop(false),
    ),
  );
  return result ?? false;
}
