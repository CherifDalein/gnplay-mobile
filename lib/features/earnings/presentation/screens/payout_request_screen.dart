import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/locale/currency_provider.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../creator/domain/payout_provider.dart';
import '../../../creator/presentation/providers/creator_dashboard_provider.dart';
import '../../../creator/presentation/providers/payout_controller.dart';
import '../../../creator/presentation/providers/payout_providers.dart';
import '../../../creator/presentation/widgets/creator_content_widgets.dart';
import '../widgets/payout_summary_sheet.dart';

/// Nombre maximal de chiffres du montant saisi au pavé.
const _maxAmountDigits = 9;

class PayoutRequestScreen extends ConsumerStatefulWidget {
  const PayoutRequestScreen({super.key});

  @override
  ConsumerState<PayoutRequestScreen> createState() =>
      _PayoutRequestScreenState();
}

class _PayoutRequestScreenState extends ConsumerState<PayoutRequestScreen> {
  final _amountController = TextEditingController();
  final _phoneController = TextEditingController();
  String? _selectedProviderShortName;
  bool _phonePrefilled = false;
  bool _submitting = false;

  /// Vrai dès qu'un récapitulatif est ouvert ou en cours d'ouverture : un
  /// double appui rapide n'en ouvre qu'un.
  bool _reviewing = false;

  @override
  void initState() {
    super.initState();
    _amountController.addListener(_onAmountChanged);
    _phoneController.addListener(_onAmountChanged);
  }

  @override
  void dispose() {
    _amountController
      ..removeListener(_onAmountChanged)
      ..dispose();
    _phoneController
      ..removeListener(_onAmountChanged)
      ..dispose();
    super.dispose();
  }

  void _onAmountChanged() => setState(() {});

  int get _amount => int.tryParse(_amountController.text) ?? 0;

  @override
  Widget build(BuildContext context) {
    final dashboardState = ref.watch(creatorDashboardProvider);
    final dashboard = dashboardState.valueOrNull;
    final currency = ref.watch(userCurrencyProvider);

    if (dashboard == null) {
      return _Frame(
        onBack: () => _goBack(context),
        child: dashboardState.hasError
            ? GnErrorView(
                title: 'Impossible de charger votre solde',
                message: friendlyErrorMessage(dashboardState.error!),
                onRetry: () => ref.invalidate(creatorDashboardProvider),
              )
            : const GnLoadingView(),
      );
    }

    final providersState = ref.watch(payoutProviderOptionsProvider);
    final providers =
        providersState.valueOrNull ?? const <PayoutProviderOption>[];
    final payoutState = ref.watch(payoutControllerProvider);
    final isLoading = payoutState.isLoading || _submitting;

    if (!_phonePrefilled && dashboard.user.phoneNumber.isNotEmpty) {
      _phonePrefilled = true;
      _phoneController.text = dashboard.user.phoneNumber;
    }

    final selectedProvider = _selectedProvider(providers);
    final amount = _amount;
    final minAmount = selectedProvider?.minAmount ?? 0;
    final maxAmount = selectedProvider?.maxAmount ?? 0;
    final belowMin = minAmount > 0 && amount > 0 && amount < minAmount;
    final aboveMax = maxAmount > 0 && amount > maxAmount;
    final insufficient = amount > dashboard.withdrawableBalance;
    final hasError = belowMin || insufficient || aboveMax;
    final canSubmit =
        amount > 0 && !hasError && selectedProvider != null && !isLoading;

    final helper = insufficient
        ? 'Solde insuffisant'
        : aboveMax
        ? 'Maximum : ${formatMoney(maxAmount, currency: currency)}'
        : minAmount > 0
        ? 'Minimum : ${formatMoney(minAmount, currency: currency)}'
        : '';

    final buttonLabel = isLoading
        ? 'Envoi de la demande…'
        : insufficient
        ? 'Solde insuffisant'
        : belowMin
        ? 'Montant trop faible'
        : aboveMax
        ? 'Montant trop élevé'
        : 'Confirmer le retrait';

    final errorMessage = payoutState.whenOrNull(
      error: (error, _) {
        if (error is ApiException && error.statusCode == 429) {
          return 'Vous avez atteint la limite de demandes de retrait. Réessayez dans quelques minutes.';
        }
        return error is ApiException
            ? error.message
            : 'La demande de retrait a échoué.';
      },
    );

    return _Frame(
      onBack: () => _goBack(context),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          GnCard(
            radius: 14,
            child: Row(
              children: [
                Text(
                  'Solde disponible',
                  style: AppTextStyles.body.copyWith(color: AppColors.text2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    formatMoney(
                      dashboard.withdrawableBalance,
                      currency: currency,
                    ),
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.heading.copyWith(
                      color: AppColors.text1,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Montant à retirer',
            style: AppTextStyles.fieldLabel.copyWith(
              color: AppColors.text2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          GnCard(
            radius: 14,
            borderColor: hasError ? AppColors.danger : AppColors.border1,
            child: Semantics(
              label: 'Montant du retrait',
              value: amount == 0
                  ? '0'
                  : formatMoney(amount, currency: currency),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(
                    child: Text(
                      amount == 0 ? '0' : formatGrouped(amount),
                      key: const ValueKey('payout-amount'),
                      style: AppTextStyles.amountXl.copyWith(
                        color: amount == 0 ? AppColors.text3 : AppColors.text1,
                      ),
                    ),
                  ),
                  Text(
                    currency,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.text3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  helper,
                  style: AppTextStyles.bodySm.copyWith(
                    color: hasError ? AppColors.danger : AppColors.text2,
                  ),
                ),
              ),
              TextButton(
                onPressed: isLoading || dashboard.withdrawableBalance <= 0
                    ? null
                    : () => _amountController.text =
                          '${dashboard.withdrawableBalance}',
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(
                  'Tout retirer',
                  style: AppTextStyles.label.copyWith(
                    color: AppColors.accent500,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GnNumericKeypad(
            controller: _amountController,
            maxLength: _maxAmountDigits,
            enabled: !isLoading,
          ),
          const SizedBox(height: 18),
          Text(
            'Moyen de paiement (mobile money)',
            style: AppTextStyles.fieldLabel.copyWith(
              color: AppColors.text2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 9),
          if (providersState.isLoading && providers.isEmpty)
            const GnLoadingView(compact: true)
          else if (providersState.hasError && providers.isEmpty)
            GnErrorView(
              compact: true,
              title: 'Opérateurs indisponibles',
              message: friendlyErrorMessage(providersState.error!),
              onRetry: () => ref.invalidate(payoutProviderOptionsProvider),
            )
          else if (providers.isEmpty)
            Text(
              'Aucun opérateur disponible pour votre pays.',
              style: AppTextStyles.body.copyWith(color: AppColors.text2),
            )
          else
            _ProviderGrid(
              providers: providers,
              selectedShortName: selectedProvider?.shortName,
              onSelect: (provider) =>
                  setState(() => _selectedProviderShortName = provider),
            ),
          const SizedBox(height: 16),
          GnTextField(
            controller: _phoneController,
            label: 'Numéro qui recevra l’argent',
            keyboardType: TextInputType.phone,
            enabled: !isLoading,
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 14),
            GnBanner(tone: GnBannerTone.warning, message: errorMessage),
          ],
          const SizedBox(height: 18),
          GnButton(
            label: buttonLabel,
            isLoading: isLoading,
            size: GnButtonSize.lg,
            onPressed: canSubmit && _phoneController.text.trim().isNotEmpty
                ? () => _review(selectedProvider, currency)
                : null,
          ),
        ],
      ),
    );
  }

  PayoutProviderOption? _selectedProvider(List<PayoutProviderOption> list) {
    for (final p in list) {
      if (p.shortName == _selectedProviderShortName) return p;
    }
    return list.isEmpty ? null : list.first;
  }

  /// Récapitulatif avant débit, puis envoi de la demande si confirmée.
  Future<void> _review(PayoutProviderOption provider, String currency) async {
    final amount = _amount;
    final phone = _phoneController.text.trim();
    if (amount <= 0 || _submitting || _reviewing) return;
    _reviewing = true;

    final fee = provider.estimatedFee(amount);
    final bool confirmed;
    try {
      confirmed = await showPayoutSummarySheet(
        context,
        amountLabel: formatMoney(amount, currency: currency),
        lines: [
          PayoutSummaryLine('Opérateur', provider.name),
          if (provider.delayLabel != null)
            PayoutSummaryLine('Délai', provider.delayLabel!),
          PayoutSummaryLine('Numéro', phone),
          PayoutSummaryLine(
            'Frais',
            fee == null
                ? 'Selon l’opérateur'
                : '≈ ${formatMoney(fee, currency: currency)}',
          ),
        ],
      );
    } finally {
      _reviewing = false;
    }
    if (!confirmed || !mounted || _submitting) return;

    setState(() => _submitting = true);
    try {
      final record = await ref
          .read(payoutControllerProvider.notifier)
          .requestPayout(
            amount: amount,
            operator: provider.shortName,
            destinationPhone: phone,
          );
      if (record != null && mounted) {
        context.pushReplacement('/payout/${record.id}');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _goBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/earnings');
    }
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.onBack, required this.child});

  final VoidCallback onBack;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: Column(
            children: [
              GnScreenHeader(
                title: 'Retirer mes gains',
                onBack: onBack,
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 6),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tuiles d'opérateur égales (3 par ligne) : nom et délai.
class _ProviderGrid extends StatelessWidget {
  const _ProviderGrid({
    required this.providers,
    required this.selectedShortName,
    required this.onSelect,
  });

  final List<PayoutProviderOption> providers;
  final String? selectedShortName;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 9.0;
        final width = (constraints.maxWidth - gap * 2) / 3;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final provider in providers)
              SizedBox(
                width: width,
                child: _ProviderTile(
                  provider: provider,
                  selected: provider.shortName == selectedShortName,
                  onTap: () => onSelect(provider.shortName),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({
    required this.provider,
    required this.selected,
    required this.onTap,
  });

  final PayoutProviderOption provider;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final delay = provider.delayLabel;
    return Semantics(
      button: true,
      selected: selected,
      label: delay == null ? provider.name : '${provider.name}, $delay',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.accentTint20 : AppColors.surface1,
            border: Border.all(
              color: selected ? AppColors.accent500 : AppColors.border1,
            ),
            borderRadius: BorderRadius.circular(AppRadii.md),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                provider.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.label.copyWith(
                  color: selected ? AppColors.text1 : AppColors.text2,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (delay != null) ...[
                const SizedBox(height: 2),
                Text(
                  delay,
                  style: AppTextStyles.micro.copyWith(color: AppColors.text2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
