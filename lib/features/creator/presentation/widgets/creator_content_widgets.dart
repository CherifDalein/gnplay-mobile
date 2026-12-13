import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';

// Ré-exporté : de nombreux écrans l'importent encore d'ici.
export '../../../../shared/utils/error_message.dart';

class GnVideoThumbnail extends StatelessWidget {
  const GnVideoThumbnail({
    super.key,
    this.url,
    this.width,
    this.height,
    this.durationLabel,
    this.label = 'miniature',
  });

  final String? url;
  final double? width;
  final double? height;
  final String? durationLabel;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url == null || url!.isEmpty)
              _ThumbnailFallback(label: label)
            else
              Image.network(
                url!,
                fit: BoxFit.cover,
                frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
                  if (wasSynchronouslyLoaded) return child;
                  return AnimatedOpacity(
                    opacity: frame == null ? 0 : 1,
                    duration: const Duration(milliseconds: 180),
                    child: child,
                  );
                },
                loadingBuilder: (context, child, progress) {
                  if (progress == null) {
                    return child;
                  }
                  return _ThumbnailFallback(label: label);
                },
                errorBuilder: (context, error, stackTrace) =>
                    _ThumbnailFallback(label: label),
              ),
            if (durationLabel != null)
              Positioned(
                right: 5,
                bottom: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    child: Text(
                      durationLabel!,
                      style: AppTextStyles.micro.copyWith(
                        color: AppColors.text1,
                        fontSize: 9,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class GnContentSwitch extends StatelessWidget {
  const GnContentSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.isLoading = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final background = value ? AppColors.accent500 : AppColors.border1;
    final knobLeft = value ? 22.0 : 3.0;

    return GestureDetector(
      onTap: onChanged == null || isLoading ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 46,
        height: 26,
        decoration: BoxDecoration(
          color: isLoading ? AppColors.surface3 : background,
          borderRadius: BorderRadius.circular(AppRadii.pill),
        ),
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: const Duration(milliseconds: 160),
              top: 3,
              left: knobLeft,
              child: Container(
                width: 20,
                height: 20,
                decoration: const BoxDecoration(
                  color: AppColors.text1,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GnMetricTile extends StatelessWidget {
  const GnMetricTile({
    super.key,
    required this.value,
    required this.label,
    this.valueColor = AppColors.text1,
  });

  final String value;
  final String label;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return GnCard(
      padding: const EdgeInsets.all(11),
      radius: 13,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppTextStyles.heading.copyWith(
                color: valueColor,
                fontSize: 17,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.micro.copyWith(
              color: AppColors.text3,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class GnProgressBar extends StatelessWidget {
  const GnProgressBar({
    super.key,
    required this.value,
    this.height = 7,
    this.color = AppColors.accent500,
  });

  final double value;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.border1),
            FractionallySizedBox(
              widthFactor: value.clamp(0, 1).toDouble(),
              alignment: Alignment.centerLeft,
              child: DecoratedBox(decoration: BoxDecoration(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}

class GnCompletionRing extends StatelessWidget {
  const GnCompletionRing({super.key, required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    final normalized = (percent / 100).clamp(0, 1).toDouble();

    return Semantics(
      container: true,
      label: 'Taux de complétion moyen : ${percent.round()} %',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: 170,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // L'anneau se remplit en 0,7 s à chaque nouvelle valeur.
            TweenAnimationBuilder<double>(
              tween: Tween<double>(end: normalized),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOut,
              builder: (context, value, _) => SizedBox.square(
                dimension: 170,
                child: CustomPaint(painter: _RingPainter(progress: value)),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${percent.round()}%',
                  style: AppTextStyles.displayLg.copyWith(
                    color: AppColors.text1,
                    fontSize: 34,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: 110,
                  child: Text(
                    'taux de complétion moyen',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.micro.copyWith(
                      color: AppColors.text3,
                      fontWeight: FontWeight.w500,
                    ),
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

/// État de chargement plein écran, à utiliser à la place d'un repli
/// silencieux sur des données d'exemple pendant qu'un [FutureProvider]
/// résout sa première valeur.
class GnLoadingState extends StatelessWidget {
  const GnLoadingState({super.key, this.topPadding = 100});

  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: topPadding),
      child: const Center(
        child: CircularProgressIndicator(color: AppColors.accent500),
      ),
    );
  }
}

/// État d'erreur explicite avec action de reprise — jamais de repli
/// silencieux sur des données d'exemple : une erreur réseau doit se voir.
class GnAsyncError extends StatelessWidget {
  const GnAsyncError({
    super.key,
    required this.message,
    required this.onRetry,
    this.topPadding = 80,
  });

  final String message;
  final VoidCallback onRetry;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: topPadding, left: 24, right: 24),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.dangerBg,
              shape: BoxShape.circle,
            ),
            child: const GnLineIcon(
              GnLineIconData.wifiOff,
              color: AppColors.danger,
              size: 26,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Impossible de charger le contenu',
            textAlign: TextAlign.center,
            style: AppTextStyles.label.copyWith(color: AppColors.text1),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(color: AppColors.text3),
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: onRetry,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text1,
              side: const BorderSide(color: AppColors.border1),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.pill),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: Text(
              'Réessayer',
              style: AppTextStyles.label.copyWith(color: AppColors.text1),
            ),
          ),
        ],
      ),
    );
  }
}

/// Repli de la miniature (image absente, en cours de chargement ou en
/// erreur) : surface unie avec une icône de lecture, lisible même à petite
/// taille. Le libellé n'est lu que par les lecteurs d'écran.
class _ThumbnailFallback extends StatelessWidget {
  const _ThumbnailFallback({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      image: true,
      child: ExcludeSemantics(
        child: ColoredBox(
          color: AppColors.surface3,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final smallest = constraints.biggest.shortestSide;
              final size = smallest.isFinite
                  ? (smallest * 0.38).clamp(18.0, 40.0)
                  : 28.0;
              return Center(
                child: GnLineIcon(
                  GnLineIconData.play,
                  size: size,
                  color: AppColors.text3,
                  filled: true,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    // Maquette : trait de 11 px sur un anneau de 120 px, ramené à 170 px.
    const stroke = 15.6;
    final radius = size.shortestSide / 2 - stroke / 2 - 3.5;
    final track = Paint()
      ..color = AppColors.border1
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final progressPaint = Paint()
      ..color = AppColors.accent500
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;

    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 2 * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
