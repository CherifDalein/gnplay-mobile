import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gnplay/shared/widgets/design_system/gn_design_system.dart';

Widget _nav({required MediaQueryData media}) {
  return MaterialApp(
    home: MediaQuery(
      data: media,
      child: Scaffold(
        bottomNavigationBar: GnBottomNav(
          currentIndex: 0,
          onTap: (_) {},
          items: const [
            GnBottomNavItem(icon: Icon(Icons.home), label: 'Accueil'),
            GnBottomNavItem(
              icon: Icon(Icons.add),
              label: 'Publier',
              isFab: true,
            ),
            GnBottomNavItem(icon: Icon(Icons.person), label: 'Profil'),
          ],
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('les libellés restent au-dessus de la barre de geste', (
    tester,
  ) async {
    const inset = 34.0;
    await tester.pumpWidget(
      _nav(
        media: const MediaQueryData(
          size: Size(400, 800),
          padding: EdgeInsets.only(bottom: inset),
          viewPadding: EdgeInsets.only(bottom: inset),
        ),
      ),
    );
    final bar = tester.getRect(find.byType(GnBottomNav));
    final label = tester.getRect(find.text('Publier'));
    expect(label.bottom, lessThanOrEqualTo(bar.bottom - inset));
  });

  testWidgets('la zone système est réservée même si padding est retiré', (
    tester,
  ) async {
    const inset = 34.0;
    await tester.pumpWidget(
      _nav(
        media: const MediaQueryData(
          size: Size(400, 800),
          viewPadding: EdgeInsets.only(bottom: inset),
        ),
      ),
    );
    final bar = tester.getRect(find.byType(GnBottomNav));
    final label = tester.getRect(find.text('Publier'));
    expect(label.bottom, lessThanOrEqualTo(bar.bottom - inset));
  });
}
