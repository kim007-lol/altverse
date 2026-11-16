import 'dart:io';

import 'package:au_reader/core/widgets/loading_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Aturan produk: setiap layar yang dibuka dari layar lain wajib punya tombol
/// kembali, termasuk selama kontennya masih dimuat. Karena itu cabang loading
/// tidak boleh lagi membangun `Scaffold(body: Center(CircularProgressIndicator))`
/// polos - gunakan `LoadingScreen` yang menampilkan tombol kembali saat rute
/// bisa di-pop.
///
/// Detektor statis di bawah menutup celah itu, dan diuji sendiri dengan sampel
/// kode lama supaya tidak berubah menjadi tes kosong.
List<String> _bareFullscreenSpinners(String path, String source) {
  final lines = source.split('\n');
  final offenders = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].trim();
    if (!t.startsWith('body: Center(')) continue;
    final after = lines.skip(i).take(3).join(' ');
    if (!after.contains('CircularProgressIndicator')) continue;
    final before = lines.skip(i > 10 ? i - 10 : 0).take(i > 10 ? 10 : i).join(' ');
    if (before.contains('appBar:') || before.contains('LoadingScreen')) continue;
    offenders.add('$path:${i + 1}: $t');
  }
  return offenders;
}

Future<void> _openLoading(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoadingScreen()),
              ),
              child: const Text('OPEN'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('OPEN'));
  // `pump`, bukan `pumpAndSettle`: indikator muat beranimasi tanpa henti.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  group('LoadingScreen', () {
    testWidgets('menyediakan tombol kembali saat layarnya di-push', (tester) async {
      await _openLoading(tester);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    });

    testWidgets('tombol kembali benar-benar keluar dari layar muat', (tester) async {
      await _openLoading(tester);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.text('OPEN'), findsOneWidget);
    });

    testWidgets('tanpa tombol kembali saat dipakai sebagai root/tab', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoadingScreen()));
      expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    });
  });

  group('Detektor statis layar muat tanpa affordance', () {
    const oldPattern = '''
Widget build(BuildContext context) {
  if (_isLoading) {
    return Scaffold(
      backgroundColor: t.readerBackground,
      body: Center(
        child: CircularProgressIndicator(color: t.accent, strokeWidth: 3),
      ),
    );
  }
''';
    const fixedPattern = '''
Widget build(BuildContext context) {
  if (_isLoading) {
    return const LoadingScreen();
  }
''';
    const appBarPattern = '''
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(title: const Text('Judul')),
    body: Center(
      child: CircularProgressIndicator(),
    ),
  );
}
''';

    test('menandai pola lama', () {
      expect(_bareFullscreenSpinners('x.dart', oldPattern), hasLength(1));
    });
    test('meloloskan LoadingScreen', () {
      expect(_bareFullscreenSpinners('x.dart', fixedPattern), isEmpty);
    });
    test('meloloskan spinner di dalam layar ber-AppBar', () {
      expect(_bareFullscreenSpinners('x.dart', appBarPattern), isEmpty);
    });
  });

  test('lib/ tidak punya cabang loading Scaffold tanpa tombol kembali', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      offenders.addAll(
          _bareFullscreenSpinners(entity.path, entity.readAsStringSync()));
    }
    expect(offenders, isEmpty,
        reason:
            'Layar muat tanpa affordance kembali:\n${offenders.join('\n')}');
  });
}
