import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: ModernPhonePlayer(
          seriesId: 1,
          isTestRig: false,
          phoneConfig: phoneConfig,
          auScript: auScript ??
              {
                'checkpoints': [
                  {
                    'id': 1,
                    'title': 'Checkpoint 1',
                    'scenes': [
                      {
                        'type': 'chat',
                        'sender': 'Ares',
                        'text': 'Halo',
                      },
                    ],
                  },
                ],
              },
        ),
      ),
    ));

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
                'sender': 'Nama Pengirim Yang Sengaja Dibuat Sangat Panjang Sekali',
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

  testWidgets('player tetap merender pada lebar ponsel terkecil', (tester) async {
    const width = 320.0;
    final error = await renderPhone(
      tester,
      width: width,
      phoneConfig: {
        'story_clock': '23:15',
        'has_passcode': true,
        'passcode_clue': 'Petunjuk yang panjangnya cukup wajar untuk sebuah cerita',
      },
    );
    expectNoOverflow(error, width);
    // Bukti bahwa player benar-benar terpasang, bukan layar kosong.
    expect(find.byType(ModernPhonePlayer), findsOneWidget);
  });
}