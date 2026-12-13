import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../videos/presentation/playback_signal.dart';
import '../../../videos/presentation/video_formatters.dart';
import '../local_video_player_provider.dart';

/// Aperçu plein écran de la vidéo choisie, avant son envoi : lecture,
/// pause et barre de progression. Rien n'est envoyé au serveur.
class LocalVideoPreviewScreen extends ConsumerStatefulWidget {
  const LocalVideoPreviewScreen({
    super.key,
    required this.path,
    required this.title,
  });

  final String path;
  final String title;

  @override
  ConsumerState<LocalVideoPreviewScreen> createState() =>
      _LocalVideoPreviewScreenState();
}

class _LocalVideoPreviewScreenState
    extends ConsumerState<LocalVideoPreviewScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    stopPlaybackSignal.addListener(_pause);
    _start();
  }

  Future<void> _start() async {
    final controller = ref.read(localVideoControllerFactoryProvider)(
      widget.path,
    );
    _controller = controller;
    controller.addListener(_onChanged);
    try {
      await controller.initialize();
      if (!mounted) return;
      _ready = true;
      await controller.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _pause() {
    final controller = _controller;
    if (controller != null && _ready) controller.pause();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stopPlaybackSignal.removeListener(_pause);
    _controller
      ?..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final controller = _controller;
    if (controller == null || !_ready) return;
    try {
      if (controller.value.isPlaying) {
        await controller.pause();
      } else {
        final v = controller.value;
        if (v.duration > Duration.zero && v.position >= v.duration) {
          await controller.seekTo(Duration.zero);
        }
        await controller.play();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final playing = _ready && (controller?.value.isPlaying ?? false);
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(
                children: [
                  Semantics(
                    button: true,
                    label: 'Fermer l’aperçu',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: GnLineIcon(
                          GnLineIconData.close,
                          color: AppColors.text1,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.title,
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
            Expanded(child: _body(controller, playing)),
          ],
        ),
      ),
    );
  }

  Widget _body(VideoPlayerController? controller, bool playing) {
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Impossible de lire cette vidéo sur cet appareil.',
            textAlign: TextAlign.center,
            style: AppTextStyles.body.copyWith(color: AppColors.text2),
          ),
        ),
      );
    }
    if (controller == null || !_ready) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2.4,
          color: AppColors.accent500,
        ),
      );
    }
    final value = controller.value;
    final ratio = value.aspectRatio > 0 ? value.aspectRatio : 16 / 9;
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AspectRatio(
                    aspectRatio: ratio,
                    child: VideoPlayer(controller),
                  ),
                  if (!playing)
                    Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        color: Color(0x99000000),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const GnLineIcon(
                        GnLineIconData.play,
                        color: AppColors.text1,
                        size: 28,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: playing ? 'Pause' : 'Lecture',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: _toggle,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: GnLineIcon(
                      playing ? GnLineIconData.pause : GnLineIconData.play,
                      color: AppColors.text1,
                      size: 24,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                formatPlayerTime(value.position),
                style: AppTextStyles.caption.copyWith(color: AppColors.text2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  colors: const VideoProgressColors(
                    playedColor: AppColors.accent500,
                    bufferedColor: AppColors.surface3,
                    backgroundColor: AppColors.surface2,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                formatPlayerTime(value.duration),
                style: AppTextStyles.caption.copyWith(color: AppColors.text2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
