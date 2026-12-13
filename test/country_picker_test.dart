import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gnplay/core/locale/countries.dart';
import 'package:gnplay/core/theme/app_theme.dart';
import 'package:gnplay/shared/widgets/country_picker.dart';

const _ghana = AppCountry(
  iso2: 'GH',
  name: 'Ghana',
  dialCode: '233',
  currency: 'GHS',
  nationalLength: 9,
  exampleNumber: '24 123 4567',
);
const _cote = AppCountry(
  iso2: 'CI',
  name: 'Côte d’Ivoire',
  dialCode: '225',
  currency: 'XOF',
  nationalLength: 10,
  exampleNumber: '07 12 34 56 78',
);
const _mali = AppCountry(
  iso2: 'ML',
  name: 'Mali',
  dialCode: '223',
  currency: 'XOF',
  nationalLength: 8,
  exampleNumber: '70 12 34 56',
);
const _togo = AppCountry(
  iso2: 'TG',
  name: 'Togo',
  dialCode: '228',
  currency: 'XOF',
  nationalLength: 8,
  exampleNumber: '90 12 34 56',
);
final _many = [guinea, senegal, _ghana, _cote, _mali, _togo];

Future<AppCountry?> _open(
  WidgetTester tester, {
  List<AppCountry>? countries,
}) async {
  AppCountry? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await showCountryPicker(
              context,
              selected: guinea,
              countries: countries,
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('ouvrir'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  test('drapeau emoji et recherche par nom ou indicatif', () {
    expect(guinea.flag, '🇬🇳');
    expect(senegal.flag, '🇸🇳');
    expect(_cote.matches('cote'), isTrue);
    expect(_cote.matches('Côte'), isTrue);
    expect(_cote.matches('225'), isTrue);
    expect(_cote.matches('+22'), isTrue);
    expect(_cote.matches('00225'), isTrue);
    expect(_cote.matches('233'), isFalse);
    expect(_cote.matches('mali'), isFalse);
    expect(_cote.matches('  '), isTrue);
    expect(_cote.matches('+'), isTrue);
    expect(_cote.matches('00'), isTrue);
  });

  testWidgets('liste courte : nom, indicatif, pas de recherche', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('Pays de votre numéro'), findsOneWidget);
    expect(find.text('Guinée'), findsOneWidget);
    expect(find.text('+224'), findsOneWidget);
    expect(find.text('Sénégal'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('liste longue : recherche, fréquents, état vide', (tester) async {
    await _open(tester, countries: _many);
    expect(find.text('FRÉQUENTS'), findsOneWidget);
    expect(find.text('TOUS LES PAYS'), findsOneWidget);
    expect(find.text('Ghana'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'cote');
    await tester.pumpAndSettle();
    expect(find.text('Côte d’Ivoire'), findsOneWidget);
    expect(find.text('Ghana'), findsNothing);

    await tester.enterText(find.byType(TextField), '+233');
    await tester.pumpAndSettle();
    expect(find.text('Ghana'), findsOneWidget);
    expect(find.text('Mali'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('Aucun pays ne correspond'), findsOneWidget);
  });

  testWidgets('toucher un pays le renvoie', (tester) async {
    AppCountry? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  picked = await showCountryPicker(context, selected: guinea),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sénégal'));
    await tester.pumpAndSettle();
    expect(picked, senegal);
  });
}
