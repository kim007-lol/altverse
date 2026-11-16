import 'package:au_reader/features/author/models/au_modern_schema.dart';
import 'package:au_reader/features/author/widgets/au_device_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders fields and reports changes', (tester) async {
    AuDevice? changed;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const ['assets/w.svg'],
          onChanged: (d) => changed = d,
        ),
      ),
    ));

    expect(find.text('Nama perangkat'), findsOneWidget);
    expect(find.text('Kode buka'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('au_device_name')), 'HP Minji');
    await tester.pump();
    expect(changed?.name, 'HP Minji');
  });

  testWidgets('shows friendly error when passcode is not digits', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const [],
          onChanged: (_) {},
        ),
      ),
    ));

    await tester.enterText(find.byKey(const Key('au_device_passcode')), 'abcd');
    await tester.pump();
    expect(find.text('Kode buka hanya boleh berisi angka.'), findsOneWidget);
  });

  testWidgets('shows friendly error when passcode is too short', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AuDeviceEditor(
          device: AuDevice.empty(),
          wallpapers: const [],
          onChanged: (_) {},
        ),
      ),
    ));

    await tester.enterText(find.byKey(const Key('au_device_passcode')), '12');
    await tester.pump();
    expect(find.text('Kode buka harus 4 sampai 8 digit.'), findsOneWidget);
  });
}

