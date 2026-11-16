import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_home_screen_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const catalog = {
    'notes': 'Notes',
    'photos': 'Photos',
    'phone': 'Phone',
    'music': 'Music',
    'calendar': 'Calendar',
  };

  testWidgets('lists apps in three zones', (tester) async {
    final hs = AuHomeScreen(
      apps: ['notes', 'photos'],
      dock: ['phone'],
      widgets: ['calendar'],
      hidden: ['music'],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (_) {},
        ),
      ),
    ));

    expect(find.text('Layar utama'), findsOneWidget);
    expect(find.text('Bottom bar'), findsOneWidget);
    expect(find.text('Disembunyikan'), findsOneWidget);
  });

  testWidgets('hiding an app moves it out of apps and into hidden', (tester) async {
    final hs = AuHomeScreen(apps: ['notes'], dock: [], widgets: [], hidden: []);
    AuHomeScreen? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (h) => changed = h,
        ),
      ),
    ));

    await tester.tap(find.byKey(const Key('au_hide_notes')));
    await tester.pump();

    expect(changed?.hidden, contains('notes'));
    expect(changed?.apps, isNot(contains('notes')));
  });

  testWidgets('reports when home screen is full', (tester) async {
    final hs = AuHomeScreen(
      apps: List.generate(12, (i) => 'app$i'),
      dock: [],
      widgets: [],
      hidden: [],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuHomeScreenEditor(
          homeScreen: hs,
          appCatalog: catalog,
          onChanged: (_) {},
        ),
      ),
    ));

    expect(find.text('Layar utama sudah penuh. Sembunyikan satu aplikasi dulu.'),
        findsOneWidget);
  });
}

