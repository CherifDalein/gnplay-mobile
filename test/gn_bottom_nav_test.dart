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

  testWidgets('l\'onglet actif affiche l\'icône pleine et un libellé en gras', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: GnBottomNav(
            currentIndex: 0,
            onTap: (_) {},
            items: const [
              GnBottomNavItem(
                icon: GnLineIcon(GnLineIconData.home),
                activeIcon: GnLineIcon(GnLineIconData.home, filled: true),
                label: 'Accueil',
              ),
              GnBottomNavItem(
                icon: GnLineIcon(GnLineIconData.user),
                activeIcon: GnLineIcon(GnLineIconData.user, filled: true),
                label: 'Profil',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final icons = tester.widgetList<GnLineIcon>(find.byType(GnLineIcon));
    expect(icons.where((i) => i.filled).map((i) => i.icon), [
      GnLineIconData.home,
    ]);
    TextStyle style(String label) =>
        tester.widget<Text>(find.text(label)).style ??
        DefaultTextStyle.of(tester.element(find.text(label))).style;
    expect(style('Accueil').fontWeight, FontWeight.w800);
    expect(style('Profil').fontWeight, FontWeight.w500);
  });

  testWidgets('le haut du bouton Publier reçoit les touchers, les libellés '
      'sont alignés', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: GnBottomNav(
            currentIndex: 0,
            onTap: (i) => tapped = i + 10,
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
    final bar = tester.getRect(find.byType(GnBottomNav));
    // Le bouton dépasse de la barre peinte : son haut est dans la zone du widget.
    await tester.tapAt(Offset(bar.center.dx, bar.top + 3));
    expect(tapped, 11);
    // Au-dessus de la barre peinte, un autre onglet ne réagit pas.
    tapped = 0;
    await tester.tapAt(Offset(bar.left + 20, bar.top + 3));
    expect(tapped, 0);
    final tops = [
      for (final l in ['Accueil', 'Publier', 'Profil'])
        tester.getRect(find.text(l)).top,
    ];
    expect(tops[1], closeTo(tops[0], 0.5));
    expect(tops[2], closeTo(tops[0], 0.5));
  });

  testWidgets('320 px, police agrandie : cinq onglets sans débordement', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: GnBottomNav(
            currentIndex: 3,
            onTap: (_) {},
            items: const [
              GnBottomNavItem(icon: Icon(Icons.home), label: 'Accueil'),
              GnBottomNavItem(icon: Icon(Icons.movie), label: 'Vidéos'),
              GnBottomNavItem(
                icon: Icon(Icons.add),
                label: 'Publier',
                isFab: true,
              ),
              GnBottomNavItem(icon: Icon(Icons.wallet), label: 'Gains'),
              GnBottomNavItem(icon: Icon(Icons.person), label: 'Profil'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
