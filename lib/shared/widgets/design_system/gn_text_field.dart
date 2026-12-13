import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

class GnTextField extends StatelessWidget {
  const GnTextField({
    super.key,
    required this.controller,
    this.label,
    this.placeholder,
    this.errorText,
    this.keyboardType,
    this.obscureText = false,
    this.enabled = true,
    this.suffixIcon,
    this.textInputAction,
    this.onFieldSubmitted,
    this.validator,
    this.inputFormatters,
    this.minLines,
    this.maxLines = 1,
    this.isRequired = false,
    this.suffixText,
  });

  final TextEditingController controller;
  final String? label;
  final String? placeholder;
  final String? errorText;
  final TextInputType? keyboardType;
  final bool obscureText;
  final bool enabled;
  final Widget? suffixIcon;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final String? Function(String?)? validator;
  final List<TextInputFormatter>? inputFormatters;
  final int? minLines;
  final int? maxLines;

  /// Ajoute une étoile rouge après le libellé (champ obligatoire).
  final bool isRequired;

  /// Unité affichée en fin de champ (ex. « GNF »).
  final String? suffixText;

  @override
  Widget build(BuildContext context) {
    final field = TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscureText,
      minLines: obscureText ? 1 : minLines,
      maxLines: obscureText ? 1 : maxLines,
      enabled: enabled,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      validator: validator,
      inputFormatters: inputFormatters,
      cursorColor: AppColors.accent500,
      style: AppTextStyles.body.copyWith(color: AppColors.text1),
      decoration: InputDecoration(
        suffixText: suffixText,
        suffixStyle: AppTextStyles.body.copyWith(color: AppColors.text2),
        hintText: placeholder,
        errorText: errorText,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: AppColors.surface1,
        hintStyle: AppTextStyles.body.copyWith(color: AppColors.text3),
        errorStyle: AppTextStyles.bodySm.copyWith(color: AppColors.danger),
        errorMaxLines: 2,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.x4,
          vertical: AppSpacing.x4,
        ),
        border: _border(AppColors.border1),
        enabledBorder: _border(AppColors.border1),
        disabledBorder: _border(AppColors.border2),
        focusedBorder: _border(AppColors.accent500),
        errorBorder: _border(AppColors.danger),
        focusedErrorBorder: _border(AppColors.danger),
      ),
    );
    if (label == null) return field;

    // Libellé toujours visible au-dessus du champ : le placeholder ne le
    // remplace jamais.
    final labelStyle = AppTextStyles.fieldLabel.copyWith(
      color: AppColors.text2,
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: isRequired
              ? Text.rich(
                  TextSpan(
                    text: label,
                    style: labelStyle,
                    children: const [
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: AppColors.danger),
                      ),
                    ],
                  ),
                )
              : Text(label!, style: labelStyle),
        ),
        const SizedBox(height: AppSpacing.x2),
        // Le libellé étant hors du champ, on l'annonce aux lecteurs d'écran.
        Semantics(
          label: isRequired ? '$label, obligatoire' : label,
          child: field,
        ),
      ],
    );
  }

  OutlineInputBorder _border(Color color) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.md),
      borderSide: BorderSide(color: color),
    );
  }
}
