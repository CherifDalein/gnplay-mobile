import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/locale/currency_provider.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../creator/domain/video_upload_progress.dart';
import '../../../creator/presentation/providers/creator_content_provider.dart';
import '../../../creator/presentation/widgets/creator_content_widgets.dart';
import '../upload_formatters.dart';
import '../widgets/local_video_preview_screen.dart';

/// Sélection du fichier vidéo. Remplaçable dans les tests (pas de plateforme
/// native) ; renvoie `null` si l'utilisateur annule.
typedef VideoFilePicker = Future<PlatformFile?> Function();

Future<PlatformFile?> _pickWithFilePicker() async {
  final result = await FilePicker.pickFiles(type: FileType.video);
  final files = result?.files ?? const [];
  return files.isNotEmpty ? files.first : null;
}

final videoFilePickerProvider = Provider<VideoFilePicker>(
  (ref) => _pickWithFilePicker,
);

/// Publication d'une vidéo en 4 étapes : Sélection, Informations, Envoi,
/// Traitement. L'envoi lui-même (parties, reprise, annulation, suivi du
/// traitement) vit dans [VideoUploadController].
class PublishScreen extends ConsumerStatefulWidget {
  const PublishScreen({super.key});

  @override
  ConsumerState<PublishScreen> createState() => _PublishScreenState();
}

class _PublishScreenState extends ConsumerState<PublishScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _priceController = TextEditingController();

  PlatformFile? _pickedFile;
  String? _fileError;
  int _step = 1;
  bool _isFree = false;
  bool _picking = false;
  String? _titleError;
  String? _priceError;

  @override
  void initState() {
    super.initState();
    _titleController.addListener(() {
      if (_titleError != null) setState(() => _titleError = null);
    });
    _priceController.addListener(() {
      if (_priceError != null) setState(() => _priceError = null);
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    super.dispose();
  }

  /// Formulaire vierge, étape 1.
  void _resetForm() {
    setState(() {
      _pickedFile = null;
      _fileError = null;
      _step = 1;
      _isFree = false;
      _titleError = null;
      _priceError = null;
      _titleController.clear();
      _descriptionController.clear();
      _priceController.clear();
    });
  }

  VideoUploadController get _upload =>
      ref.read(videoUploadControllerProvider.notifier);

  @override
  Widget build(BuildContext context) {
    final upload = ref.watch(videoUploadControllerProvider);
    final step = _stepFor(upload) ?? _step;
    // « Annuler » en haut : seulement avant l'envoi. Pendant l'envoi,
    // l'annulation (qui supprime la vidéo) passe par une confirmation.
    final canLeave = step <= 2;

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 116),
            children: [
              _Header(onCancel: canLeave ? () => _leaveForm(upload) : null),
              const SizedBox(height: 16),
              _StepBars(step: step),
              const SizedBox(height: 9),
              Text(
                'Étape $step sur 4 · ${_stepName(step)}',
                style: AppTextStyles.micro.copyWith(
                  color: AppColors.text2,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w400,
                ),
              ),
              switch (step) {
                1 => _FileStep(
                  file: _pickedFile,
                  error: _fileError,
                  isPicking: _picking,
                  onPick: _pickFile,
                  onContinue: _pickedFile == null || _fileError != null
                      ? null
                      : () => setState(() => _step = 2),
                ),
                2 => _DetailsStep(
                  file: _pickedFile,
                  titleController: _titleController,
                  descriptionController: _descriptionController,
                  priceController: _priceController,
                  currency: ref.watch(userCurrencyProvider),
                  titleError: _titleError,
                  priceError: _priceError,
                  isFree: _isFree,
                  isLoading: upload.phase == UploadPhase.initializing,
                  error: upload.phase == UploadPhase.failed
                      ? _messageFor(upload.error)
                      : null,
                  onChangeFile: () => setState(() => _step = 1),
                  onFreeChanged: (value) => setState(() {
                    _isFree = value;
                    _priceError = null;
                    if (value) _priceController.clear();
                  }),
                  onSubmit: _startUpload,
                ),
                3 => _UploadingStep(
                  progress: upload,
                  onCancel: () => _confirmAbort(upload),
                  onResume: _upload.resume,
                  errorMessage: _messageFor(upload.error),
                ),
                _ => _ProcessingStep(
                  progress: upload,
                  errorMessage: _messageFor(upload.error),
                  onFinish: () => _finish(upload),
                  onLeave: () => _continueInBackground(upload),
                ),
              },
            ],
          ),
        ),
      ),
    );
  }

  /// Étape imposée par l'envoi ; `null` quand c'est le formulaire qui décide.
  int? _stepFor(VideoUploadProgress upload) {
    return switch (upload.phase) {
      UploadPhase.resuming ||
      UploadPhase.uploadingParts ||
      UploadPhase.finalizing => 3,
      UploadPhase.processing ||
      UploadPhase.processingInBackground ||
      UploadPhase.ready => 4,
      UploadPhase.failed when upload.canResume => 3,
      UploadPhase.failed when upload.failedAt == UploadPhase.processing => 4,
      UploadPhase.failed when upload.failedAt != null => 2,
      UploadPhase.idle ||
      UploadPhase.initializing ||
      UploadPhase.failed => null,
    };
  }

  Future<void> _pickFile() async {
    setState(() => _picking = true);
    try {
      final file = await ref.read(videoFilePickerProvider)();
      if (file == null || !mounted) return;
      setState(() {
        _pickedFile = file;
        _fileError = _validateFile(file);
        if (_titleController.text.trim().isEmpty) {
          _titleController.text = _titleFromFilename(file.name);
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _fileError = 'Impossible d’ouvrir ce fichier.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  String? _validateFile(PlatformFile file) {
    if (file.size <= 0) return 'Ce fichier est vide.';
    if (file.size > maxUploadBytes) {
      return 'La vidéo dépasse 2 Go. '
          'Choisissez un fichier plus léger.';
    }
    return null;
  }

  Future<void> _startUpload() async {
    final file = _pickedFile;
    if (file == null) {
      setState(() => _step = 1);
      return;
    }
    final title = _titleController.text.trim();
    final price = _isFree ? 0 : parseGroupedDigits(_priceController.text);
    setState(() {
      _titleError = title.isEmpty ? 'Le titre est obligatoire.' : null;
      _priceError = !_isFree && (price == null || price < 1)
          ? 'Indiquez un prix, ou choisissez « Gratuite ».'
          : null;
    });
    if (_titleError != null || _priceError != null || price == null) return;

    FocusScope.of(context).unfocus();
    await _upload.uploadFile(
      file: file,
      title: title,
      description: _descriptionController.text.trim(),
      price: price,
    );
  }

  /// « Annuler » en haut (étapes 1 et 2) : retour à « Mon contenu » avec un
  /// formulaire vierge au prochain passage.
  Future<void> _leaveForm(VideoUploadProgress upload) async {
    if (upload.phase == UploadPhase.initializing) {
      await _upload.cancel();
    } else {
      _upload.reset();
    }
    if (!mounted) return;
    _resetForm();
    context.go('/videos');
  }

  /// Annuler un envoi en cours ou abandonner un envoi interrompu : la vidéo
  /// incomplète est supprimée côté serveur, on le fait donc confirmer.
  Future<void> _confirmAbort(VideoUploadProgress upload) async {
    final interrupted = upload.phase == UploadPhase.failed;
    final confirmed = await showGnConfirmSheet(
      context,
      title: interrupted ? 'Abandonner l’envoi ?' : 'Annuler l’envoi ?',
      message:
          'La partie déjà envoyée sera supprimée. '
          'Pour publier cette vidéo, il faudra la renvoyer depuis le début.',
      confirmLabel: interrupted ? 'Abandonner' : 'Annuler l’envoi',
      cancelLabel: interrupted ? 'Garder' : 'Continuer l’envoi',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await _upload.cancel();
    if (!mounted) return;
    _resetForm();
    showGnToast(context, 'Envoi annulé');
  }

  void _finish(VideoUploadProgress upload) {
    final videoId = upload.videoId;
    final ready = upload.phase == UploadPhase.ready;
    _upload.reset();
    _resetForm();
    if (ready) {
      showGnToast(context, 'Vidéo prête et publiée', tone: GnToastTone.success);
    }
    if (videoId != null && videoId.isNotEmpty) {
      context.go('/videos/$videoId');
    } else {
      context.go('/videos');
    }
  }

  void _continueInBackground(VideoUploadProgress upload) {
    _upload.reset();
    _resetForm();
    showGnToast(
      context,
      'Le traitement continue. Votre vidéo apparaîtra dans Mon contenu.',
    );
    context.go('/videos');
  }
}

String _messageFor(Object? error) {
  if (error is ApiException) return error.message;
  return 'Une erreur inattendue est survenue.';
}

String _titleFromFilename(String filename) {
  final withoutExtension = filename.contains('.')
      ? filename.substring(0, filename.lastIndexOf('.'))
      : filename;
  return withoutExtension.replaceAll(RegExp(r'[_-]+'), ' ').trim();
}

String _stepName(int step) {
  return switch (step) {
    1 => 'Sélection',
    2 => 'Informations',
    3 => 'Envoi',
    _ => 'Traitement',
  };
}

class _Header extends StatelessWidget {
  const _Header({required this.onCancel});

  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Nouvelle vidéo',
              style: AppTextStyles.screenTitle.copyWith(color: AppColors.text1),
            ),
          ),
          if (onCancel != null)
            _TextLink(
              label: 'Annuler',
              color: AppColors.text2,
              onTap: onCancel!,
            ),
        ],
      ),
    );
  }
}

class _TextLink extends StatelessWidget {
  const _TextLink({
    required this.label,
    required this.color,
    required this.onTap,
    this.fontSize = 13.5,
    this.fontWeight = FontWeight.w400,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;
  final double fontSize;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Text(
            label,
            style: AppTextStyles.caption.copyWith(
              color: color,
              fontSize: fontSize,
              fontWeight: fontWeight,
            ),
          ),
        ),
      ),
    );
  }
}

class _StepBars extends StatelessWidget {
  const _StepBars({required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Étape $step sur 4',
      excludeSemantics: true,
      child: Row(
        children: List.generate(4, (index) {
          final active = index + 1 <= step;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: index == 3 ? 0 : 6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: active ? AppColors.accent500 : AppColors.border1,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: const SizedBox(height: 3),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Étape 1 · Sélection
// ---------------------------------------------------------------------------

class _FileStep extends StatelessWidget {
  const _FileStep({
    required this.file,
    required this.error,
    required this.isPicking,
    required this.onPick,
    required this.onContinue,
  });

  final PlatformFile? file;
  final String? error;
  final bool isPicking;
  final VoidCallback onPick;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            child: InkWell(
              onTap: isPicking ? null : onPick,
              borderRadius: BorderRadius.circular(AppRadii.r18),
              child: CustomPaint(
                painter: const _DashedBorderPainter(
                  color: AppColors.border1,
                  radius: AppRadii.r18,
                  strokeWidth: 1.5,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(AppRadii.r18),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 52,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppColors.accentTint12,
                          shape: BoxShape.circle,
                        ),
                        child: isPicking
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: AppColors.accent500,
                                ),
                              )
                            : const GnLineIcon(
                                GnLineIconData.upload,
                                color: AppColors.accent500,
                                size: 30,
                                strokeWidth: 2,
                              ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        file == null ? 'Choisir une vidéo' : 'Changer de vidéo',
                        style: AppTextStyles.heading.copyWith(
                          color: AppColors.text1,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'MP4 ou MOV · l’envoi reprend\nautomatiquement s’il est interrompu',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodySm.copyWith(
                          color: AppColors.text2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (file != null) ...[
            const SizedBox(height: 14),
            _FileRow(file: file!, error: error),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            GnBanner(tone: GnBannerTone.danger, message: error!),
          ],
          const SizedBox(height: 20),
          GnButton(label: 'Continuer', onPressed: onContinue),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, this.error, this.onChange});

  final PlatformFile file;

  void _preview(BuildContext context) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            LocalVideoPreviewScreen(path: file.path!, title: file.name),
      ),
    );
  }

  final String? error;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final canPreview = error == null && (file.path ?? '').isNotEmpty;
    return GnCard(
      radius: AppRadii.r14,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Semantics(
            button: canPreview,
            label: canPreview ? 'Aperçu de la vidéo' : null,
            child: GestureDetector(
              onTap: canPreview ? () => _preview(context) : null,
              child: const GnVideoThumbnail(width: 56, height: 40, label: ''),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.label.copyWith(
                    color: AppColors.text1,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  formatFileSize(file.size),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.text3,
                    fontSize: 12.5,
                  ),
                ),
                if (canPreview)
                  _TextLink(
                    label: 'Voir l’aperçu',
                    color: AppColors.accent500,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    onTap: () => _preview(context),
                  ),
              ],
            ),
          ),
          if (onChange != null)
            _TextLink(
              label: 'Changer',
              color: AppColors.accent500,
              fontWeight: FontWeight.w600,
              onTap: onChange!,
            )
          else
            GnLineIcon(
              error == null ? GnLineIconData.check : GnLineIconData.alert,
              color: error == null ? AppColors.success : AppColors.danger,
              size: 17,
              strokeWidth: 2.2,
            ),
        ],
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.radius,
    required this.strokeWidth,
  });

  final Color color;
  final double radius;
  final double strokeWidth;

  static const _dash = 6.0;
  static const _gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final inset = strokeWidth / 2;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        inset,
        inset,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    final dashed = Path();
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + _dash, metric.length);
        dashed.addPath(metric.extractPath(distance, end), Offset.zero);
        distance = end + _gap;
      }
    }
    canvas.drawPath(dashed, paint);
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color ||
      radius != oldDelegate.radius ||
      strokeWidth != oldDelegate.strokeWidth;
}

// ---------------------------------------------------------------------------
// Étape 2 · Informations
// ---------------------------------------------------------------------------

class _DetailsStep extends StatelessWidget {
  const _DetailsStep({
    required this.file,
    required this.titleController,
    required this.descriptionController,
    required this.priceController,
    required this.currency,
    required this.titleError,
    required this.priceError,
    required this.isFree,
    required this.isLoading,
    required this.error,
    required this.onChangeFile,
    required this.onFreeChanged,
    required this.onSubmit,
  });

  final PlatformFile? file;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController priceController;
  final String currency;
  final String? titleError;
  final String? priceError;
  final bool isFree;
  final bool isLoading;
  final String? error;
  final VoidCallback onChangeFile;
  final ValueChanged<bool> onFreeChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (file != null) ...[
            _FileRow(file: file!, onChange: isLoading ? null : onChangeFile),
            const SizedBox(height: 12),
          ],
          GnTextField(
            controller: titleController,
            label: 'Titre',
            placeholder: 'Ex. : Marché de Madina',
            isRequired: true,
            errorText: titleError,
            enabled: !isLoading,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          GnTextField(
            controller: descriptionController,
            label: 'Description (facultatif)',
            placeholder: 'De quoi parle votre vidéo ?',
            enabled: !isLoading,
            minLines: 3,
            maxLines: 5,
            keyboardType: TextInputType.multiline,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: GnTextField(
                  controller: priceController,
                  label: 'Prix',
                  suffixText: currency,
                  errorText: priceError,
                  enabled: !isFree && !isLoading,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  inputFormatters: const [GroupedDigitsFormatter()],
                ),
              ),
              const SizedBox(width: 12),
              _FreeTile(
                selected: isFree,
                onTap: isLoading ? null : () => onFreeChanged(!isFree),
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 14),
            GnBanner(
              tone: GnBannerTone.danger,
              title: 'Envoi impossible',
              message: error!,
            ),
          ],
          const SizedBox(height: 20),
          GnButton(
            label: 'Envoyer la vidéo',
            isLoading: isLoading,
            onPressed: isLoading ? null : onSubmit,
          ),
        ],
      ),
    );
  }
}

/// Tuile « Gratuite / Prix = 0 » : un appui met la vidéo en accès libre, un
/// second rend le prix modifiable.
class _FreeTile extends StatelessWidget {
  const _FreeTile({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      toggled: selected,
      label: 'Vidéo gratuite',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 104,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: selected ? AppColors.accentTint12 : AppColors.surface1,
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(
              color: selected ? AppColors.accent500 : AppColors.border1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Gratuite',
                style: AppTextStyles.micro.copyWith(
                  color: selected ? AppColors.accent500 : AppColors.text3,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Prix = 0',
                style: AppTextStyles.caption.copyWith(
                  color: selected ? AppColors.text1 : AppColors.text2,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Étape 3 · Envoi
// ---------------------------------------------------------------------------

class _UploadingStep extends StatelessWidget {
  const _UploadingStep({
    required this.progress,
    required this.onCancel,
    required this.onResume,
    required this.errorMessage,
  });

  final VideoUploadProgress progress;
  final VoidCallback onCancel;
  final VoidCallback onResume;
  final String errorMessage;

  @override
  Widget build(BuildContext context) {
    final phase = progress.phase;
    final failed = phase == UploadPhase.failed;
    final finalizing = phase == UploadPhase.finalizing;
    final percent = finalizing ? 100 : (progress.uploadFraction * 100).floor();

    final status = switch (phase) {
      UploadPhase.failed => 'Envoi interrompu',
      UploadPhase.resuming => 'Reprise de l’envoi…',
      UploadPhase.finalizing => 'Finalisation…',
      _ => 'Envoi en cours…',
    };

    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: '$percent pour cent envoyés',
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                text: '$percent',
                children: [
                  TextSpan(
                    text: '%',
                    style: AppTextStyles.displayLg.copyWith(
                      color: AppColors.text3,
                      fontSize: 20,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: AppTextStyles.displayLg.copyWith(
                color: AppColors.text1,
                fontSize: 44,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (failed && (progress.title ?? '').isNotEmpty) ...[
            Text(
              'Brouillon · ${progress.title}',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.label.copyWith(
                color: AppColors.text1,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            status,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: failed ? AppColors.danger : AppColors.text2,
              fontSize: 13.5,
              fontWeight: failed ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 22),
          GnProgressBar(value: percent / 100, height: 8),
          const SizedBox(height: 10),
          Text(
            _transferLine(progress, finalizing),
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.text2,
              fontSize: 13,
            ),
          ),
          if (failed) ...[
            const SizedBox(height: 18),
            GnBanner(
              tone: GnBannerTone.danger,
              title: 'L’envoi s’est arrêté à $percent %',
              message:
                  '$errorMessage Votre vidéo reste en brouillon, avec les parties '
                  'déjà envoyées : la reprise continue là où l’envoi s’est '
                  'arrêté.',
            ),
            const SizedBox(height: 18),
            GnButton(label: 'Reprendre l’envoi', onPressed: onResume),
            const SizedBox(height: 12),
            Center(
              child: _TextLink(
                label: 'Abandonner l’envoi',
                color: AppColors.danger,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                onTap: onCancel,
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              'Ne quittez pas l’application.\n'
              'En cas de coupure, l’envoi reprendra où il s’est arrêté.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.text3,
                fontSize: 12.5,
                height: 17 / 11,
              ),
            ),
            // Pendant la finalisation la vidéo est en train d'être assemblée :
            // on ne propose plus de l'annuler.
            if (!finalizing) ...[
              const SizedBox(height: 20),
              Center(
                child: _TextLink(
                  label: 'Annuler l’envoi',
                  color: AppColors.danger,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  onTap: onCancel,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  /// « 312 Mo sur 842 Mo · 2,4 Mo/s · environ 3 min restantes ».
  static String _transferLine(VideoUploadProgress progress, bool finalizing) {
    final total = progress.totalBytes;
    if (total <= 0) return ' ';
    final sent = finalizing ? total : progress.uploadedBytes;
    final parts = ['${formatFileSize(sent)} sur ${formatFileSize(total)}'];
    final speed = progress.bytesPerSecond;
    if (!finalizing && progress.phase == UploadPhase.uploadingParts) {
      if (speed != null && speed > 0) parts.add(formatSpeed(speed));
      final remaining = progress.remaining;
      if (remaining != null) parts.add(formatRemaining(remaining));
    }
    return parts.join(' · ');
  }
}

// ---------------------------------------------------------------------------
// Étape 4 · Traitement
// ---------------------------------------------------------------------------

class _ProcessingStep extends StatelessWidget {
  const _ProcessingStep({
    required this.progress,
    required this.errorMessage,
    required this.onFinish,
    required this.onLeave,
  });

  final VideoUploadProgress progress;
  final String errorMessage;
  final VoidCallback onFinish;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final phase = progress.phase;
    final ready = phase == UploadPhase.ready;
    final background = phase == UploadPhase.processingInBackground;
    final failed = phase == UploadPhase.failed;
    final percent = ready ? 100 : progress.processingPercent.clamp(0, 100);

    final title = switch (phase) {
      UploadPhase.ready => 'Vidéo prête',
      UploadPhase.failed => 'Le traitement a échoué',
      UploadPhase.processingInBackground => 'Traitement toujours en cours',
      _ => 'Traitement en cours',
    };
    final message = switch (phase) {
      UploadPhase.ready =>
        'Qualités vidéo et aperçu de 15 secondes générés. '
            'Elle est en ligne dans votre catalogue.',
      UploadPhase.failed =>
        '$errorMessage Vous pouvez relancer le traitement depuis la fiche '
            'de la vidéo.',
      UploadPhase.processingInBackground =>
        'Le traitement continue sur nos serveurs. Votre vidéo apparaîtra '
            'dans Mon contenu dès qu’elle sera prête.',
      _ => 'Génération des qualités vidéo et de l’aperçu de 15 secondes.',
    };

    return Padding(
      padding: const EdgeInsets.only(top: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: _PulsingCircle(
              animate: phase == UploadPhase.processing,
              color: failed ? AppColors.danger : AppColors.accent500,
              child: GnLineIcon(
                failed ? GnLineIconData.alert : GnLineIconData.play,
                color: failed ? AppColors.danger : AppColors.accent500,
                size: 32,
                filled: !failed,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTextStyles.title.copyWith(
              color: AppColors.text1,
              fontSize: 19,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.text3,
                fontSize: 13.5,
                height: 18 / 12,
              ),
            ),
          ),
          if (!failed) ...[
            const SizedBox(height: 24),
            _SolidBar(value: percent / 100, color: AppColors.warning),
            const SizedBox(height: 10),
            Text(
              ready
                  ? '100 % · vidéo en ligne'
                  : '$percent % · vous pouvez fermer l’app',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.warning,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 28),
          GnButton(
            label: switch (phase) {
              UploadPhase.processing => 'Traitement…',
              UploadPhase.failed => 'Voir la vidéo',
              _ => 'Terminer',
            },
            onPressed: phase == UploadPhase.processing ? null : onFinish,
          ),
          if (phase == UploadPhase.processing && !background) ...[
            const SizedBox(height: 12),
            Center(
              child: _TextLink(
                label: 'Continuer en arrière-plan',
                color: AppColors.text2,
                fontSize: 13.5,
                onTap: onLeave,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Barre pleine d'une seule couleur (jaune pendant le traitement).
class _SolidBar extends StatelessWidget {
  const _SolidBar({required this.value, required this.color});

  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 8,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: AppColors.border1),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: value.clamp(0, 1).toDouble(),
              child: ColoredBox(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rond de 78 px qui pulse pendant le traitement (désactivé quand le système
/// demande de réduire les animations).
class _PulsingCircle extends StatefulWidget {
  const _PulsingCircle({
    required this.animate,
    required this.color,
    required this.child,
  });

  final bool animate;
  final Color color;
  final Widget child;

  @override
  State<_PulsingCircle> createState() => _PulsingCircleState();
}

class _PulsingCircleState extends State<_PulsingCircle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_PulsingCircle oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.animate && !reduce) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(
          scale: 1 + 0.06 * t,
          child: Container(
            width: 78,
            height: 78,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: widget.color.withValues(alpha: 0.25 + 0.25 * t),
                width: 2,
              ),
            ),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
