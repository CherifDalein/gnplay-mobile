import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/utils/gn_formatters.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../domain/top_video.dart';
import 'creator_content_widgets.dart';

/// Section « Vos vidéos les plus vues » : titre, lien « Tout voir », la
/// première vidéo en grand (miniature pleine largeur) puis les suivantes en
/// liste. Pas de carte. Sans vidéo, un état vide.
class DashboardTopVideos extends StatelessWidget {
  const DashboardTopVideos({
    super.key,
    required this.videos,
    required this.currency,
    required this.onSeeAll,
    required this.onOpenVideo,
  });

  final List<TopVideo> videos;
  final String currency;
  final VoidCallback onSeeAll;
  final ValueChanged<TopVideo> onOpenVideo;

  /// Le top affiché ne dépasse jamais cinq vidéos.
  static const int maxVideos = 5;

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) {
      // Le bouton « Publier une vidéo » est juste au-dessus : pas de second.
      return GnEmptyView(
        compact: true,
        title: 'Publiez votre première vidéo',
        message: 'Vos vidéos les plus vues apparaîtront ici.',
        icon: const GnLineIcon(GnLineIconData.video, size: 20),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  'Vos vidéos les plus vues',
                  style: AppTextStyles.heading.copyWith(color: AppColors.text1),
                ),
              ),
            ),
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent500,
                textStyle: AppTextStyles.label.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(44, 44),
              ),
              child: const Text('Tout voir'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.x2),
        _FeaturedVideo(
          video: videos.first,
          currency: currency,
          onTap: () => onOpenVideo(videos.first),
        ),
        const SizedBox(height: AppSpacing.x3),
        for (final (index, video) in videos.take(maxVideos).indexed.skip(1))
          _TopVideoTile(
            rank: index + 1,
            video: video,
            currency: currency,
            onTap: () => onOpenVideo(video),
          ),
      ],
    );
  }
}

String _viewsLabel(int count) =>
    '${formatGrouped(count)} ${count > 1 ? 'vues' : 'vue'}';

/// La vidéo la plus vue : miniature pleine largeur, titre lisible, chiffres.
class _FeaturedVideo extends StatelessWidget {
  const _FeaturedVideo({
    required this.video,
    required this.currency,
    required this.onTap,
  });

  final TopVideo video;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final views = _viewsLabel(video.viewCount);
    final revenue = formatMoney(video.revenue, currency: currency);

    return Semantics(
      button: true,
      label: '${video.title}, $views, $revenue',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: GnVideoThumbnail(url: video.thumbnailUrl),
            ),
            const SizedBox(height: AppSpacing.x3),
            Text(
              video.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.heading.copyWith(color: AppColors.text1),
            ),
            const SizedBox(height: AppSpacing.x1),
            Text.rich(
              TextSpan(
                style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
                children: [
                  TextSpan(text: '$views · '),
                  TextSpan(
                    text: revenue,
                    style: const TextStyle(color: AppColors.accent300),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopVideoTile extends StatelessWidget {
  const _TopVideoTile({
    required this.rank,
    required this.video,
    required this.currency,
    required this.onTap,
  });

  final int rank;
  final TopVideo video;
  final String currency;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final views = _viewsLabel(video.viewCount);
    final revenue = formatMoney(video.revenue, currency: currency);

    return Semantics(
      button: true,
      label: '${video.title}, $views, $revenue',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.x2),
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: Text(
                  '$rank',
                  style: AppTextStyles.label.copyWith(color: AppColors.text3),
                ),
              ),
              // Repli (icône de lecture) si la miniature manque ou ne se
              // charge pas.
              GnVideoThumbnail(url: video.thumbnailUrl, width: 104, height: 62),
              const SizedBox(width: AppSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.label.copyWith(
                        color: AppColors.text1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.x1),
                    Text.rich(
                      TextSpan(
                        style: AppTextStyles.bodySm.copyWith(
                          color: AppColors.text2,
                        ),
                        children: [
                          TextSpan(text: '$views · '),
                          TextSpan(
                            text: revenue,
                            style: const TextStyle(color: AppColors.accent300),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.x2),
              const GnLineIcon(
                GnLineIconData.chevronRight,
                color: AppColors.text3,
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
