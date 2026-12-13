import 'package:flutter/material.dart';

import '../../core/locale/countries.dart';
import '../../core/theme/app_theme.dart';
import 'design_system/gn_design_system.dart';

/// À partir de ce nombre de pays, la feuille affiche la recherche et une
/// section « Fréquents » ; en dessous, une liste courte suffit.
const countryPickerSearchThreshold = 6;

/// Ouvre la feuille de choix du pays (drapeau, nom, indicatif, recherche par
/// nom ou indicatif). Renvoie null si elle est fermée sans choix.
///
/// Le pays choisi n'est pas forcément le pays de résidence : c'est celui du
/// numéro de téléphone.
Future<AppCountry?> showCountryPicker(
  BuildContext context, {
  required AppCountry selected,
  List<AppCountry>? countries,
  List<AppCountry>? frequent,
}) {
  return showModalBottomSheet<AppCountry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => CountryPickerSheet(
      selected: selected,
      countries: countries ?? supportedCountries,
      frequent: frequent ?? const [guinea, senegal],
    ),
  );
}

class CountryPickerSheet extends StatefulWidget {
  const CountryPickerSheet({
    super.key,
    required this.selected,
    required this.countries,
    this.frequent = const [],
  });

  final AppCountry selected;
  final List<AppCountry> countries;
  final List<AppCountry> frequent;

  @override
  State<CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<CountryPickerSheet> {
  String _query = '';

  bool get _searchable =>
      widget.countries.length >= countryPickerSearchThreshold;

  @override
  Widget build(BuildContext context) {
    final matching = widget.countries.where((c) => c.matches(_query)).toList();
    final showFrequent =
        _searchable && _query.trim().isEmpty && widget.frequent.isNotEmpty;
    final frequent = showFrequent
        ? widget.frequent.where(widget.countries.contains).toList()
        : const <AppCountry>[];
    final rest = matching.where((c) => !frequent.contains(c)).toList();
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.x6,
                  AppSpacing.x6,
                  AppSpacing.x6,
                  AppSpacing.x2,
                ),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Pays de votre numéro',
                    style: AppTextStyles.sheetTitle.copyWith(
                      color: AppColors.text1,
                    ),
                  ),
                ),
              ),
              if (_searchable)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.x6,
                    AppSpacing.x2,
                    AppSpacing.x6,
                    AppSpacing.x2,
                  ),
                  child: GnSearchField(
                    hintText: 'Nom du pays ou indicatif',
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
              Flexible(
                child: matching.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.x6),
                        child: Text(
                          'Aucun pays ne correspond. Essayez un autre nom '
                          'ou un indicatif.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.x4,
                          AppSpacing.x2,
                          AppSpacing.x4,
                          AppSpacing.x4,
                        ),
                        children: [
                          if (frequent.isNotEmpty) ...[
                            const _SectionLabel('Fréquents'),
                            for (final c in frequent) _row(c),
                            const _SectionLabel('Tous les pays'),
                          ],
                          for (final c in frequent.isNotEmpty ? rest : matching)
                            _row(c),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(AppCountry country) => _CountryRow(
    country: country,
    selected: country == widget.selected,
    onTap: () => Navigator.of(context).pop(country),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.x2,
        AppSpacing.x3,
        AppSpacing.x2,
        AppSpacing.x1,
      ),
      child: Text(
        text.toUpperCase(),
        style: AppTextStyles.sectionLabel.copyWith(color: AppColors.text3),
      ),
    );
  }
}

class _CountryRow extends StatelessWidget {
  const _CountryRow({
    required this.country,
    required this.selected,
    required this.onTap,
  });

  final AppCountry country;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${country.name}, indicatif ${country.dialPrefix}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.x2),
            child: Row(
              children: [
                Text(country.flag, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: AppSpacing.x3),
                Expanded(
                  child: Text(
                    country.name,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.text1,
                      fontWeight: selected ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                Text(
                  country.dialPrefix,
                  style: AppTextStyles.body.copyWith(color: AppColors.text2),
                ),
                const SizedBox(width: AppSpacing.x3),
                SizedBox(
                  width: 20,
                  child: selected
                      ? const GnLineIcon(
                          GnLineIconData.check,
                          size: 18,
                          color: AppColors.accent500,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
