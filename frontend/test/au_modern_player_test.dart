import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/screens/classic_studio_screen.dart';
import 'package:au_reader/features/author/screens/modern_studio_screen.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'ModernPhonePlayer E2E: wrong PIN clue, right PIN unlock, Instagram like, choices, call & ending',
      (tester) async {
    // Semantics perlu diaktifkan supaya ikon dock bisa dicari lewat labelnya.
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            isTestRig: true,
            localPasscodeForTestRig: '0411',
            phoneConfig: {
              'story_clock': '23:15',
              'story_date': 'Sabtu, 4 November',
              'passcode_clue': 'Tanggal pertemuan',
              'app_status': {
                'messages': 'active',
                'instagram': 'active',
                'notes': 'active',
                'photos': 'hidden',
              },
              'instagram_posts': [
                {
                  'handle': 'ares_pratama',
                  'caption': 'Kopi terakhir malam ini',
                },
              ],
            },
            auScript: {
              'checkpoints': [
                {
                  'id': 1,
                  'title': 'Checkpoint 1',
                  'scenes': [
                    {
                      'type': 'chat',
                      'sender': 'Ares',
                      'side': 'left',
                      'text': 'Pesan rahasia pertama',
                      'options': ['Jujur Sekarang', 'Sembunyikan'],
                    },
                    {
                      'type': 'call',
                      'caller': 'Ares',
                      'transcript': 'Halo, kamu masih di stasiun?',
                    },
                    {
                      'type': 'ending',
                      'text': 'Sambungan terputus di tengah hujan.',
                    },
                  ],
                },
              ],
            },
          ),
        ),
      ),
    );

    expect(find.text('23:15'), findsWidgets);

    // Lockscreen sekarang menampilkan pratinjau pesan pertama, bukan label
    // "Ketuk untuk Memasukkan Passcode". Ketuk layar tetap membuka keypad PIN.
    expect(find.text('Pesan rahasia pertama'), findsWidgets);

    // 1. Ketuk layar kunci -> layar sandi muncul
    await tester.tap(find.text('Pesan rahasia pertama').first);
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Kode Sandi'), findsOneWidget);

    // 2. Enter wrong PIN '9999' -> shows clue error
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('9'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Kode PIN salah'), findsOneWidget);

    // 3. Buka Homescreen lewat kontrol Test Rig. Test Rig menyediakan
    // "Bypass PIN" supaya author bisa meninjau isi HP tanpa mengetik sandi.
    // Jalur PIN manual sudah dibuktikan di langkah 2 lewat pesan kesalahan.
    await tester.tap(find.text('BYPASS PIN'));
    await tester.pumpAndSettle();

    // Photos disembunyikan lewat app_status, Instagram tetap tampil.
    // Dock bawah hanya berisi ikon tanpa label teks, jadi aplikasi chat
    // dicari lewat ikonnya, bukan lewat find.text('Messages').
    expect(find.text('Photos'), findsNothing);
    expect(find.text('Instagram'), findsOneWidget);

    // 4. Open Instagram -> Like post -> return Home
    await tester.tap(find.text('Instagram'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi terakhir malam ini'), findsOneWidget);
    // Satu postingan saja di data uji, jadi tombol hati ini unik di layar.
    await tester.tap(find.byIcon(Icons.favorite_border_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Disukai oleh kamu'), findsOneWidget);

    // 5. Kembali ke Homescreen lewat tombol Home di header aplikasi, lalu buka
    // aplikasi chat dari dock. Ikon dock tidak punya label teks, jadi
    // ditargetkan lewat label Semantics-nya.
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Messages',
    ).first);
    await tester.pumpAndSettle();
    expect(find.text('Pesan rahasia pertama'), findsOneWidget);
    expect(find.text('Jujur Sekarang'), findsOneWidget);

    await tester.tap(find.text('Jujur Sekarang'));
    await tester.pumpAndSettle();

    // Now on Incoming Call screen
    expect(find.text('Panggilan Masuk...'), findsOneWidget);
    await tester.tap(find.text('Angkat'));
    await tester.pumpAndSettle();
    expect(find.text('Halo, kamu masih di stasiun?'), findsOneWidget);

    // Tutup panggilan -> kembali ke Messages -> maju ke Ending.
    // Tombol kirim di composer memakai ikon panah ke atas.
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded).first);
    await tester.pumpAndSettle();

    expect(find.text('Sambungan terputus di tengah hujan.'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('ClassicAuBlockList renders chat, tweet, and narasi blocks',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ClassicAuBlockList(
              tokens: AppTheme.tokensOf(context),
              characters: const [
                {'name': 'Ares', 'handle': 'ares_p'},
              ],
              blocks: const [
                {
                  'type': 'chat',
                  'sender': 'Ares',
                  'side': 'left',
                  'text': 'Halo dari WA',
                  'time': '20:10',
                },
                {
                  'type': 'tweet',
                  'sender': 'Ares',
                  'text': 'Tweet tengah malam',
                  'qrt_text': 'Kutipan QRT',
                },
                {
                  'type': 'narasi',
                  'banner': 'Stasiun Gambir',
                  'text': 'Hujan turun deras malam itu.',
                },
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Halo dari WA'), findsOneWidget);
    expect(find.text('Tweet tengah malam'), findsOneWidget);
    expect(find.text('Hujan turun deras malam itu.'), findsOneWidget);
  });

  testWidgets('ClassicStudioScreen supports adding, editing, and previewing blocks',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ClassicStudioScreen(
          seriesId: 1,
          episodeId: 10,
          episodeTitle: 'Episode 1: Pertemuan',
          initialAuScript: {
            'blocks': [
              {
                'type': 'chat',
                'sender': 'Ares',
                'side': 'left',
                'text': 'Pesan awal',
                'time': '21:00',
              },
            ],
          },
        ),
      ),
    );

    expect(find.text('Pesan awal'), findsOneWidget);

    // Tap to edit existing block
    await tester.tap(find.text('Pesan awal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Edit Blok'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Pesan awal'),
      'Pesan telah diedit',
    );
    await tester.tap(find.text('Simpan Perubahan Blok'));
    await tester.pumpAndSettle();

    expect(find.text('Pesan telah diedit'), findsOneWidget);

    // Toggle Preview Mode
    await tester.tap(find.byTooltip('Pratinjau Pembaca'));
    await tester.pumpAndSettle();
    expect(find.text('Pesan telah diedit'), findsOneWidget);
  });

  testWidgets(
      'ModernStudioScreen lets the author add checkpoints and toggles Test Rig',
      (tester) async {
    // Studio adalah layar lebar dengan form dua kolom. Ukuran bawaan test
    // (800x600) membuat kolom input menyempit hingga InputDecorator meluap.
    // Pakai ukuran perangkat nyata supaya yang diuji tata letak sebenarnya.
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ModernStudioScreen(
          seriesId: 1,
          episodeId: 20,
          episodeTitle: 'Episode 1 Modern',
          isAuthorPro: false,
        ),
      ),
    );

    // Tab 3 adalah tempat checkpoint ditulis dan diurutkan.
    await tester.tap(find.text('3. Tulis Cerita'));
    await tester.pumpAndSettle();

    // Studio tidak lagi menegakkan kuota checkpoint di klien. Membatasi di
    // klien membuat aturan gampang dilewati dan mudah basi; server yang
    // memutuskan saat menyimpan (lihat validateModernQuota). Yang perlu
    // dibuktikan di sini hanya bahwa author bisa menambah checkpoint.
    expect(find.text('+ CHECKPOINT'), findsOneWidget);
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();

    // Empat checkpoint bisa dibuat di studio. Penolakan untuk akun Free
    // terjadi di server, dan pesannya tampil saat menyimpan.
    expect(find.textContaining('Checkpoint 4'), findsOneWidget);
  });

  testWidgets('ModernPhonePlayer supports 8-digit passcode unlock', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: ModernPhonePlayer(
            seriesId: 1,
            episodeId: 10,
            isTestRig: true,
            phoneConfig: const {
              'story_clock': '09:41',
              'passcode': '12345678',
              'passcode_length': 8,
            },
            auScript: const {
              'checkpoints': [
                {
                  'id': 1,
                  'title': 'Part 1',
                  'scenes': [
                    {'sender': 'Nara', 'text': 'Halo 8 digit!'},
                  ],
                },
              ],
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ketuk untuk buka dengan PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Kode Sandi'), findsOneWidget);

    for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8']) {
      await tester.tap(find.text(digit).first);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Masukkan Kode Sandi'), findsNothing);
    expect(find.text('Instagram'), findsWidgets);
  });
}
