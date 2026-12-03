import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/locale/currency_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../creator/domain/payout_request.dart';
import '../../../creator/presentation/providers/payout_providers.dart';
import '../../../creator/presentation/widgets/creator_content_widgets.dart';

/// Intervalle de rafraîchissement d'un retrait en cours.
const payoutPollInterval = Duration(seconds: 6);

class PayoutDetailScreen extends ConsumerStatefulWidget {
  const PayoutDetailScreen({super.key, required this.payoutId});

  final String payoutId;

  @override
  ConsumerState<PayoutDetailScreen> createState() => _PayoutDetailScreenState();
}

class _PayoutDetailScreenState extends ConsumerState<PayoutDetailScreen> {
  Timer? _pollTimer;

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _schedulePollIfPending(PayoutRequestRecord record) {
    _pollTimer?.cancel();
    if (!record.status.isPending) {
      return;
    }
    _pollTimer = Timer(payoutPollInterval, () {
      if (mounted) {
        ref.invalidate(payoutDetailProvider(widget.payoutId));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final payoutState = ref.watch(payoutDetailProvider(widget.payoutId));
    final currency = ref.watch(userCurrencyProvider);

    payoutState.whenData(_schedulePollIfPending);

    // Pendant un rafraîchissement, on garde le dernier retrait connu à
    // l'écran (pas de spinner plein écran toutes les 6 secondes).
    final record = payoutState.valueOrNull;

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: Column(
            children: [
              GnScreenHeader(
                title: 'Retrait',
                onBack: () => _goBack(context),
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 6),
              ),
              Expanded(
                child: record != null
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
                        children: [
                          _Content(record: record, currency: currency),
                        ],
                      )
                    : payoutState.hasError
                    ? GnErrorView(
                        title: 'Impossible de charger le retrait',
                        message: friendlyErrorMessage(payoutState.error!),
                        onRetry: () => ref.invalidate(
                          payoutDetailProvider(widget.payoutId),
                        ),
                      )
                    : const GnLoadingView(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _goBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/earnings');
    }
  }
}

class _Content extends StatelessWidget {
  const _Content({required this.record, required this.currency});

  final PayoutRequestRecord record;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final style = _styleFor(record.status);
    final failed = record.status == PayoutStatus.failed;
    final fees = record.fees;

    return Column(
      children: [
        const SizedBox(height: 16),
        Container(
          width: 72,
          height: 72,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: style.bg, shape: BoxShape.circle),
          child: GnLineIcon(
            style.icon,
            color: style.fg,
            size: 30,
            strokeWidth: 2,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          formatMoney(record.amount, currency: currency),
          style: AppTextStyles.amountXl.copyWith(
            color: AppColors.text1,
            fontSize: 28,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          record.status.label,
          style: AppTextStyles.label.copyWith(
            color: style.fg,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (record.status.isPending) ...[
          const SizedBox(height: 8),
          const _AutoRefreshHint(),
        ],
        const SizedBox(height: 26),
        GnCard(
          radius: 16,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _Row(label: 'Opérateur', value: record.operator),
              _Row(label: 'Numéro', value: record.destinationPhone),
              _Row(label: 'Référence', value: record.reference),
              if (fees != null && fees > 0)
                _Row(
                  label: 'Frais',
                  value: formatMoney(fees, currency: currency),
                ),
              _Row(label: 'Demandé le', value: formatDayTime(record.createdAt)),
              _Row(
                label: 'Traité le',
                value: record.processedAt == null
                    ? '—'
                    : formatDayTime(record.processedAt!),
                last: !failed,
              ),
              if (failed && (record.failureReason ?? '').isNotEmpty)
                _Row(label: 'Motif', value: record.failureReason!),
              if (failed)
                const _Row(
                  label: 'Montant recrédité',
                  value: 'Au portefeuille',
                  last: true,
                ),
            ],
          ),
        ),
      ],
    );
  }

  _StatusStyle _styleFor(PayoutStatus status) {
    return switch (status) {
      PayoutStatus.completed => const _StatusStyle(
        bg: AppColors.successBg,
        fg: AppColors.success,
        icon: GnLineIconData.check,
      ),
      PayoutStatus.failed || PayoutStatus.cancelled => const _StatusStyle(
        bg: AppColors.dangerBg,
        fg: AppColors.danger,
        icon: GnLineIconData.alert,
      ),
      PayoutStatus.pending || PayoutStatus.processing => const _StatusStyle(
        bg: AppColors.infoBg,
        fg: AppColors.info,
        icon: GnLineIconData.refresh,
      ),
    };
  }
}

/// Point bleu pulsant (1,4 s) et « Actualisation automatique ».
class _AutoRefreshHint extends StatefulWidget {
  const _AutoRefreshHint();

  @override
  State<_AutoRefreshHint> createState() => _AutoRefreshHintState();
}

class _AutoRefreshHintState extends State<_AutoRefreshHint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FadeTransition(
          opacity: Tween<double>(begin: 0.35, end: 1).animate(_controller),
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.info,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          'Actualisation automatique',
          style: AppTextStyles.micro.copyWith(color: AppColors.text3),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.border2)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: AppTextStyles.caption.copyWith(color: AppColors.text3),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.body.copyWith(
                color: AppColors.text1,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusStyle {
  const _StatusStyle({required this.bg, required this.fg, required this.icon});

  final Color bg;
  final Color fg;
  final GnLineIconData icon;
}
