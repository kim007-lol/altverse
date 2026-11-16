import 'package:au_reader/core/theme/app_theme.dart';
import 'package:au_reader/features/author/widgets/au_reorder.dart';
import 'package:au_reader/features/reader/widgets/modern_phone_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('moving an item up swaps correctly', () {
    expect(moveItem(['a', 'b', 'c'], 1, 0), ['b', 'a', 'c']);
  });

  test('moving an item down swaps correctly', () {
    expect(moveItem(['a', 'b', 'c'], 0, 2), ['b', 'c', 'a']);
  });

  test('moving to the same index changes nothing', () {
    expect(moveItem(['a', 'b', 'c'], 1, 1), ['a', 'b', 'c']);
  });

  test('out of range index is ignored safely', () {
    expect(moveItem(['a', 'b'], 5, 0), ['a', 'b']);
    expect(moveItem(['a', 'b'], 0, 9), ['a', 'b']);
  });

  testWidgets(
      'ClassicAuBlockList renders live nickname overrides, top notification banner, quotePost, threadReplies, and lockscreen',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ClassicAuBlockList(
              tokens: AppTheme.tokensOf(context),
              characters: const [
              {'id': 'c1', 'name': 'Ares', 'handle': 'ares_pratama'},
              {'id': 'c2', 'name': 'Laras', 'handle': 'larasati_'},
            ],
            blocks: const [
              {
                'type': 'chat',
                'sender': 'Ares',
                'text': 'Tunggu di lobi ya',
                'time': '21:10',
                'timeSeparatorBefore': 'Hari ini 21:00',
                'replyToSender': 'Laras',
                'replyToText': 'Kamu udah jalan?',
                'participantNameOverrides': {'Ares': 'Kak Ares'},
                'notificationBanner': {
                  'enabled': true,
                  'senderName': 'Laras',
                  'app': 'imessage',
                  'body': 'Aku udah turun nih',
                },
              },
              {
                'type': 'tweet',
                'sender': 'Ares',
                'text': 'Malam yang panjang #jakarta',
                'quotePost': {
                  'enabled': true,
                  'authorName': 'Laras',
                  'body': 'Hujan lagi malam ini',
                },
                'threadReplies': [
                  {
                    'authorName': 'Laras',
                    'handle': 'larasati_',
                    'text': 'Hati-hati di jalan!',
                  }
                ],
              },
              {
                'type': 'call',
                'category': 'lockscreen',
                'skin': 'ios_lockscreen',
                'sender': 'Laras',
                'time': '09:41',
                'text': '3 panggilan tak terjawab',
              },
            ],
          ),
        ),
      ),
    ),
  );

    expect(find.textContaining('Kak Ares'), findsOneWidget);
    expect(find.text('Hari ini 21:00'), findsOneWidget);
    expect(find.textContaining('Laras: Kamu udah jalan?'), findsOneWidget);
    expect(find.text('Aku udah turun nih'), findsOneWidget);
    expect(find.textContaining('Laras: Hujan lagi malam ini'), findsOneWidget);
    expect(find.textContaining('Hati-hati di jalan!'), findsOneWidget);
    expect(find.text('3 panggilan tak terjawab'), findsOneWidget);
  });
}
