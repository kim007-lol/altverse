import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_flow_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows scene list and warns on dangling target', (tester) async {
    final flow = AuFlow(
      start: 'home',
      scenes: [
        AuScene(
          id: 'home',
          type: 'choice',
          title: '01 - Bukan tamu',
          choices: [AuChoice(text: 'jemput', to: 'ghost')],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (_) {})),
    ));

    expect(find.text('01 - Bukan tamu'), findsOneWidget);
    expect(find.textContaining('mengarah ke adegan yang tidak ada'), findsOneWidget);
  });

  testWidgets('adds a scene', (tester) async {
    final flow = AuFlow(start: '', scenes: []);
    AuFlow? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (f) => changed = f)),
    ));

    await tester.tap(find.byKey(const Key('au_flow_add_scene')));
    await tester.pump();

    expect(changed?.scenes.length, 1);
  });

  testWidgets('warns when a choice scene has no choices', (tester) async {
    final flow = AuFlow(
      start: 'a',
      scenes: [AuScene(id: 'a', type: 'choice', title: 'Pilih')],
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AuFlowEditor(flow: flow, onChanged: (_) {})),
    ));

    expect(find.textContaining('harus punya minimal satu pilihan'), findsOneWidget);
  });
}

