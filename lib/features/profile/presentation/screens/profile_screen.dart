import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/locale/countries.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/design_system/gn_design_system.dart';
import '../../../auth/domain/user_read.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../creator/presentation/widgets/creator_content_widgets.dart';
import '../../../creator/presentation/providers/creator_dashboard_provider.dart';
import '../../domain/profile_validation.dart';
import '../providers/current_user_provider.dart';
import '../providers/notification_provider.dart';
import '../providers/profile_controller.dart';

/// Image choisie pour l'avatar : nom du fichier et chemin local.
typedef PickedImage = ({String name, String path});

Future<PickedImage?> _pickImageWithFilePicker() async {
  final result = await FilePicker.pickFiles(type: FileType.image);
  final file = result?.files.firstOrNull;
  final path = file?.path;
  if (file == null || path == null) return null;
  return (name: file.name, path: path);
}

class ProfileScreen extends ConsumerStatefulWidget {
  /// [pickImage] permet de remplacer le sélecteur de fichiers (tests).
  const ProfileScreen({super.key, this.pickImage = _pickImageWithFilePicker});

  final Future<PickedImage?> Function() pickImage;

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _uploadingAvatar = false;

  @override
  Widget build(BuildContext context) {
    // Le profil vient de `GET /users/me`, pas du tableau de bord : une panne
    // des statistiques ne doit jamais bloquer l'écran ni la déconnexion.
    final userState = ref.watch(currentUserProvider);
    final user = userState.valueOrNull;
    final analytics = ref
        .watch(creatorDashboardProvider)
        .valueOrNull
        ?.analytics;
    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.bgApp,
        body: SafeArea(
          child: GnAppBackground(
            child: userState.hasError
                ? Column(
                    children: [
                      Expanded(
                        child: GnAsyncError(
                          message: friendlyErrorMessage(userState.error!),
                          onRetry: () => ref.invalidate(currentUserProvider),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        child: _logoutButton(),
                      ),
                    ],
                  )
                : const GnLoadingState(),
          ),
        ),
      );
    }
    final unreadCount =
        ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;

    return Scaffold(
      backgroundColor: AppColors.bgApp,
      body: SafeArea(
        bottom: false,
        child: GnAppBackground(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 116),
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Profil',
                  style: AppTextStyles.screenTitle.copyWith(
                    color: AppColors.text1,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.x5),
              Row(
                children: [
                  _Avatar(
                    user: user,
                    isUploading: _uploadingAvatar,
                    onTap: () => _pickAvatar(user),
                  ),
                  const SizedBox(width: AppSpacing.x4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          style: AppTextStyles.title.copyWith(
                            color: AppColors.text1,
                          ),
                        ),
                        if ((user.pageName ?? '').isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.x1),
                          Text(
                            '@${user.pageName}',
                            style: AppTextStyles.body.copyWith(
                              color: AppColors.accent500,
                            ),
                          ),
                        ],
                        if ((user.bio ?? '').isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.x2),
                          Text(
                            user.bio!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodySm.copyWith(
                              color: AppColors.text2,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.x5),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ProfileStat(
                      value: analytics == null
                          ? '—'
                          : '${analytics.totalFollowers}',
                      label: 'Abonnés',
                    ),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: AppColors.border1,
                    ),
                    _ProfileStat(
                      value: analytics == null
                          ? '—'
                          : '${analytics.totalVideos}',
                      label: 'Vidéos',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x6),
              const GnSectionLabel('Mon compte'),
              const SizedBox(height: AppSpacing.x2),
              GnCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    GnNavRow(
                      icon: GnLineIconData.user,
                      label: 'Informations personnelles',
                      onTap: () => _openEditSheet(context, user),
                    ),
                    const Divider(),
                    GnNavRow(
                      icon: GnLineIconData.globe,
                      label: 'Pays et langue',
                      value: _countryAndLanguage(user),
                    ),
                    const Divider(),
                    GnNavRow(
                      icon: GnLineIconData.device,
                      label: 'Appareils connectés',
                      onTap: () => context.push('/devices'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x6),
              const GnSectionLabel('Paramètres'),
              const SizedBox(height: AppSpacing.x2),
              GnCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    GnNavRow(
                      icon: GnLineIconData.bell,
                      label: 'Notifications',
                      badge: unreadCount > 0 ? '$unreadCount' : null,
                      onTap: () => context.push('/notifications'),
                    ),
                    const Divider(),
                    GnNavRow(
                      icon: GnLineIconData.lock,
                      label: 'Réglages et sécurité',
                      onTap: () => context.push('/settings'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.x6),
              _logoutButton(),
            ],
          ),
        ),
      ),
    );
  }

  /// « Guinée · Français » : le pays vient de l'indicatif du numéro (il n'est
  /// pas forcément le pays de résidence) ; l'app n'existe qu'en français.
  String _countryAndLanguage(UserRead user) {
    final country = countryOfE164(user.phoneNumber);
    return country == null ? 'Français' : '${country.name} · Français';
  }

  Widget _logoutButton() {
    final isLoggingOut = ref.watch(authControllerProvider).isLoading;
    return GnButton(
      label: isLoggingOut ? 'Déconnexion…' : 'Se déconnecter',
      variant: GnButtonVariant.danger,
      isLoading: isLoggingOut,
      onPressed: isLoggingOut ? null : () => _logout(context),
    );
  }

  Future<void> _pickAvatar(UserRead user) async {
    final picked = await widget.pickImage();
    if (picked == null || !mounted) {
      return;
    }
    final path = picked.path;
    final file = File(path);
    // Format d'abord (sans lire le fichier), puis taille.
    final problem =
        ProfileRules.validateAvatar(fileName: picked.name, bytes: 1) ??
        ProfileRules.validateAvatar(
          fileName: picked.name,
          bytes: await file.length(),
        );
    if (!mounted) return;
    if (problem != null) {
      showGnToast(context, problem, tone: GnToastTone.error);
      return;
    }
    setState(() => _uploadingAvatar = true);
    final notifier = ref.read(profileControllerProvider.notifier);
    final ok = await notifier.uploadAvatar(file);
    final error = ref.read(profileControllerProvider).error;
    if (!mounted) return;
    setState(() => _uploadingAvatar = false);
    if (ok) {
      // Même URL, nouvelle image : on oublie l'ancienne en cache.
      final old = user.avatar;
      if (old != null && old.isNotEmpty) {
        PaintingBinding.instance.imageCache.evict(NetworkImage(old));
      }
      showGnToast(
        context,
        'Photo de profil mise à jour.',
        tone: GnToastTone.success,
      );
    } else {
      showGnToast(
        context,
        error == null
            ? 'L’envoi de la photo a échoué.'
            : friendlyErrorMessage(error),
        tone: GnToastTone.error,
      );
    }
  }

  void _openEditSheet(BuildContext context, UserRead user) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditProfileSheet(user: user),
    );
  }

  Future<void> _logout(BuildContext context) async {
    await ref.read(authControllerProvider.notifier).logout();
    if (context.mounted) {
      context.go('/login');
    }
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.user,
    required this.isUploading,
    required this.onTap,
  });

  final UserRead user;
  final bool isUploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const Key('profile-avatar'),
      onTap: isUploading ? null : onTap,
      customBorder: const CircleBorder(),
      child: Stack(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface3,
              image: user.avatar == null || user.avatar!.isEmpty
                  ? null
                  : DecorationImage(
                      image: NetworkImage(user.avatar!),
                      fit: BoxFit.cover,
                    ),
            ),
            child: user.avatar == null || user.avatar!.isEmpty
                ? Text(
                    user.initials,
                    style: AppTextStyles.heading.copyWith(
                      color: AppColors.text1,
                      fontSize: 24,
                    ),
                  )
                : null,
          ),
          if (isUploading)
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: AppColors.accent500,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.accent500,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.bgApp, width: 3),
              ),
              child: const GnLineIcon(
                GnLineIconData.plus,
                color: AppColors.textInverse,
                size: 14,
                strokeWidth: 2.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        container: true,
        label: '$label : $value',
        excludeSemantics: true,
        child: Column(
          children: [
            Text(
              value,
              style: AppTextStyles.statValue.copyWith(color: AppColors.text1),
            ),
            const SizedBox(height: AppSpacing.x1),
            Text(
              label,
              style: AppTextStyles.bodySm.copyWith(color: AppColors.text2),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({required this.user});

  final UserRead user;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _pageNameController;
  late final TextEditingController _bioController;
  String? _nameError;
  String? _pageNameError;
  String? _bioError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.user.fullName);
    _pageNameController = TextEditingController(
      text: widget.user.pageName ?? '',
    );
    _bioController = TextEditingController(text: widget.user.bio ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _pageNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileControllerProvider);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: GnCard(
          backgroundColor: AppColors.surface2,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Modifier le profil',
                style: AppTextStyles.heading.copyWith(color: AppColors.text1),
              ),
              const SizedBox(height: 14),
              GnTextField(
                controller: _nameController,
                label: 'Nom complet',
                errorText: _nameError,
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              GnTextField(
                controller: _pageNameController,
                label: 'Identifiant public',
                placeholder: 'mariama.films',
                errorText: _pageNameError,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'\s')),
                ],
              ),
              const SizedBox(height: 12),
              GnTextField(
                controller: _bioController,
                label: 'Bio',
                errorText: _bioError,
                minLines: 2,
                maxLines: 4,
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 12),
                Text(
                  _submitError!,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              GnButton(
                label: 'Enregistrer',
                isLoading: state.isLoading,
                onPressed: state.isLoading ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final user = widget.user;
    final name = _nameController.text.trim();
    final pageName = ProfileRules.normalizePageName(_pageNameController.text);
    final bio = _bioController.text.trim();

    final nameChanged = name != user.fullName;
    final pageChanged = pageName != (user.pageName ?? '');
    final bioChanged = bio != (user.bio ?? '');

    // On ne contrôle que ce qui change : un ancien identifiant qui ne
    // respecterait pas les règles actuelles ne bloque pas le reste.
    setState(() {
      _submitError = null;
      _nameError = nameChanged ? ProfileRules.validateName(name) : null;
      _pageNameError = pageChanged
          ? ProfileRules.validatePageName(pageName, current: user.pageName)
          : null;
      _bioError = bioChanged ? ProfileRules.validateBio(bio) : null;
    });
    if (_nameError != null || _pageNameError != null || _bioError != null) {
      return;
    }
    if (!nameChanged && !pageChanged && !bioChanged) {
      Navigator.of(context).pop();
      return;
    }

    final ok = await ref
        .read(profileControllerProvider.notifier)
        .updateProfile(
          fullName: nameChanged ? name : null,
          pageName: pageChanged ? pageName : null,
          bio: bioChanged ? bio : null,
        );
    if (!mounted) return;

    if (ok) {
      showGnToast(context, 'Profil mis à jour.', tone: GnToastTone.success);
      Navigator.of(context).pop();
      return;
    }
    final error = ref.read(profileControllerProvider).error;
    setState(() {
      if (pageChanged && _looksLikePageNameConflict(error)) {
        _pageNameError = 'Cet identifiant est déjà pris, essayez-en un autre.';
      } else {
        _submitError = error == null
            ? 'La modification a échoué.'
            : friendlyErrorMessage(error);
        if (pageChanged &&
            error is ApiException &&
            error.kind == ApiErrorKind.server) {
          _submitError =
              'Erreur serveur, l’identifiant est peut-être déjà pris.';
        }
      }
    });
  }

  /// Le backend ne signale pas clairement un `page_name` déjà pris : on ne
  /// l'affiche sur le champ que pour un 409 ou un message qui parle de
  /// `page_name` avec « unique », « already » ou « duplicate ». Un 500
  /// générique reste une erreur globale (il peut être une vraie panne).
  bool _looksLikePageNameConflict(Object? error) {
    if (error is! ApiException) return false;
    if (error.statusCode == 409) return true;
    return error.serverSays('page_name') &&
        (error.serverSays('unique') ||
            error.serverSays('already') ||
            error.serverSays('duplicate'));
  }
}
