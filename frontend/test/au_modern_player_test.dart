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
    expect(find.text('Ketuk untuk Memasukkan Passcode'), findsOneWidget);

    // 1. Tap lockscreen -> Passcode screen
    await tester.tap(find.text('Ketuk untuk Memasukkan Passcode'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan Passcode'), findsOneWidget);

    // 2. Enter wrong PIN '9999' -> shows clue error
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('9'));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Kode PIN salah'), findsOneWidget);

    // 3. Enter right PIN '0411' -> unlocks Homescreen
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();

    // Verify Photos is hidden by app_status while Instagram & Messages are visible
    expect(find.text('Photos'), findsNothing);
    expect(find.text('Instagram'), findsOneWidget);
    expect(find.text('Messages'), findsOneWidget);

    // 4. Open Instagram -> Like post -> return Home
    await tester.tap(find.text('Instagram'));
    await tester.pumpAndSettle();
    expect(find.text('Kopi terakhir malam ini'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.favorite_border_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Disukai oleh kamu'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    // 5. Open Messages -> select interactive choice -> triggers Incoming Call
    await tester.tap(find.text('Messages'));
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

    // Close call -> back to Messages -> advance to Ending Blackout
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Sambungan terputus di tengah hujan.'), findsOneWidget);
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
    expect(find.text('Edit Blok CHAT'), findsOneWidget);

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
      'ModernStudioScreen enforces Free Author 3-checkpoint limit and toggles Test Rig',
      (tester) async {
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

    // Navigate to Tab 4 (Adegan)
    await tester.tap(find.text('4. Adegan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Kuota Free: 1/3 Checkpoint'), findsOneWidget);

    // Add Checkpoint 2 and 3
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kuota Free: 3/3 Checkpoint'), findsOneWidget);

    // Attempting 4th checkpoint shows AuthorProPaywall gate
    await tester.tap(find.text('+ CHECKPOINT'));
    await tester.pumpAndSettle();
    expect(find.text('PAYWALL GATE • AUTHOR PRO'), findsOneWidget);
    await tester.tap(find.text('Nanti Saja'));
    await tester.pumpAndSettle();

    // Toggle Test Rig emulator
    await tester.tap(find.text('Uji Coba HP'));
    await tester.pumpAndSettle();
    expect(find.text('EMULATOR UJI COBA'), findsOneWidget);
  });
}
