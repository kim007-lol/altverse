import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regresi tata letak AU Modern.
///
/// Player ini dulu meluap 124 piksel ke kanan pada data yang dikirim penulis.
/// Penyebabnya: beberapa baris berisi teks dari data penulis (nama pengirim,
/// tanggal cerita, label tombol sandi) tanpa batas lebar, sehingga teks panjang
/// mendorong baris melewati lebar ponsel.
///
/// Test ini mengunci bahwa data yang sengaja dibuat ekstrem tetap muat.
///
/// Catatan teknis: sengaja memakai `tester.pump()` berulang, bukan
/// `pumpAndSettle()`. Player punya animasi yang berjalan terus, jadi
/// `pumpAndSettle` tidak pernah selesai dan test menggantung sampai timeout.
/// Galat juga dibaca lewat `tester.takeException()` supaya tidak perlu
/// menimpa `FlutterError.onError` (menimpanya adalah sumber kegagalan test
/// sebelumnya).
void main() {
  testWidgets('canonical home icon and label fit narrow reader grid', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: ModernPhonePlayer(
        seriesId: 1,
        fullScreen: true,
        onBack: () {},
        phoneConfig: const {
          'format_version': 2,
          'device': {'chat_app': 'imessage', 'home_screen': {'apps': ['chat'], 'dock': [], 'widgets': []}},
        },
        auScript: const {'format_version': 2},
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ketuk untuk membuka'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Messages'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
  for (final (width, height, appearance) in [
    (320.0, 568.0, 'light'),
    (390.0, 844.0, 'dark'),
  ]) {
    testWidgets(
      'canonical reader chrome and PIN fit $width x $height $appearance',
      (tester) async {
        tester.view.physicalSize = Size(width, height);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ModernPhonePlayer(
                seriesId: 1,
                episodeId: 1,
                fullScreen: true,
                episodeTitle: 'Episode 1: Pesan yang tertinggal',
                onBack: () {},
                phoneConfig: {
                  'format_version': 2,
                  'has_passcode': true,
                  'passcode_length': 4,
                  'device': {
                    'appearance': appearance,
                    'passcode_clue': 'Kode cerita',
                  },
                },
                auScript: const {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final back = tester.getRect(
          find.byKey(const Key('modern_reader_back')),
        );
        expect(back.height, greaterThanOrEqualTo(44));
        final screen = tester.getRect(
          find.byKey(const Key('modern_phone_screen')),
        );
        expect(screen.left, greaterThanOrEqualTo(12));
        expect(screen.right, lessThanOrEqualTo(width - 12));
        expect(screen.bottom, lessThanOrEqualTo(height));
        await tester.tap(find.text('Ketuk untuk membuka'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final zero = tester.getRect(find.text('0'));
        expect(zero.bottom, lessThanOrEqualTo(screen.bottom - 25));
        expect(find.text('Kode cerita'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }

  /// Merender player pada lebar tertentu, lalu mengembalikan galat pertama
  /// yang tertangkap. Null berarti tata letaknya aman.
  Future<Object?> renderPhone(
    WidgetTester tester, {
    required double width,
    required Map<String, dynamic> phoneConfig,
    Map<String, dynamic>? auScript,
  }) async {
    tester.view.physicalSize = Size(width, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            isTestRig: false,
            phoneConfig: phoneConfig,
            auScript:
                auScript ??
                {
                  'checkpoints': [
                    {
                      'id': 1,
                      'title': 'Checkpoint 1',
                      'scenes': [
                        {'type': 'chat', 'sender': 'Ares', 'text': 'Halo'},
                      ],
                    },
                  ],
                },
          ),
        ),
      ),
    );

    // Beberapa frame supaya layout dan efek samping async sempat jalan, tanpa
    // menunggu animasi yang tidak pernah berhenti.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    return tester.takeException();
  }

  /// Gagal dengan pesan yang menyebut lebar dan galatnya, supaya kalau
  /// regresi muncul lagi penyebabnya langsung terbaca.
  void expectNoOverflow(Object? error, double width) {
    if (error == null) return;
    final text = error.toString();
    expect(
      text.contains('overflowed'),
      isFalse,
      reason: 'Tata letak meluap pada lebar ${width.toInt()}px: $text',
    );
  }

  testWidgets('lockscreen muat pada lebar ponsel sempit', (tester) async {
    const width = 360.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {
        'story_clock': '23:15',
        'story_date': 'Sabtu, 4 November',
        'passcode_clue': 'Tanggal pertemuan',
        'has_passcode': true,
      },
    );
    expectNoOverflow(error, width);
  });

  testWidgets('nama pengirim yang panjang tidak meluap', (tester) async {
    const width = 360.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {'story_clock': '23:15'},
      auScript: {
        'checkpoints': [
          {
            'id': 1,
            'title': 'Checkpoint 1',
            'scenes': [
              {
                'type': 'chat',
                'sender':
                    'Nama Pengirim Yang Sengaja Dibuat Sangat Panjang Sekali',
                'text': 'Pesan biasa saja',
              },
            ],
          },
        ],
      },
    );
    expectNoOverflow(error, width);
  });

  testWidgets('tanggal cerita yang panjang tidak meluap', (tester) async {
    const width = 360.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {
        'story_clock': '23:15',
        'story_date':
            'Hari Sabtu Tanggal Empat Bulan November Tahun Dua Ribu Dua Puluh Enam',
      },
    );
    expectNoOverflow(error, width);
  });

  testWidgets('homescreen muat pada lebar ponsel sempit', (tester) async {
    const width = 320.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {'story_clock': '23:15'},
    );
    expectNoOverflow(error, width);
  });

  testWidgets('player tetap merender pada lebar ponsel terkecil', (
    tester,
  ) async {
    const width = 320.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {
        'story_clock': '23:15',
        'has_passcode': true,
        'passcode_clue':
            'Petunjuk yang panjangnya cukup wajar untuk sebuah cerita',
      },
    );
    expectNoOverflow(error, width);
    // Bukti bahwa player benar-benar terpasang, bukan layar kosong.
    expect(find.byType(ModernPhonePlayer), findsOneWidget);
  });
}
