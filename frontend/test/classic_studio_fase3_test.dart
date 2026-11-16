import 'package:au_reader/features/author/studio/classic_editorial_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c1',
      displayName: 'Jeno',
      handle: 'jnlee',
      roleTag: 'MOD',
      roleColor: '#38BDF8',
    ),
    ClassicCastMember(
      charKey: 'c2',
      displayName: 'Jaemin',
      handle: 'na_jaem',
      roleTag: 'VIP',
      roleColor: '#F472B6',
    ),
  ];

  group('Fase 3 Narration, Lockscreen, Call & Discord/Kakao', () {
    test('normalizes narration and call skins while blocking banned skins', () {
      expect(ClassicStudioLogic.normalizeNarrationSkin('notes_light'), 'light');
      expect(ClassicStudioLogic.normalizeNarrationSkin('novel_paper'), 'paper');
      expect(ClassicStudioLogic.normalizeNarrationSkin('photo_canvas'), 'creative_bg');
      expect(ClassicStudioLogic.normalizeNarrationSkin('ktp'), 'paper');

      expect(ClassicStudioLogic.normalizeCallSkin('group_call'), 'group_facetime');
      expect(ClassicStudioLogic.normalizeCallSkin('discord_call'), 'discord_call');
      expect(ClassicStudioLogic.normalizeCallSkin('bank_transfer'), 'ios_audio');
    });

    test('caps lockscreen notifications at 8 and supports reorder', () {
      var panel = ClassicStudioLogic.createStarterLockscreenPanel(sampleCast);
      var doc = {
        ...(panel['doc_json'] as Map).cast<String, dynamic>(),
        'notifications': <dynamic>[],
      };
      for (var i = 0; i < 11; i++) {
        doc = ClassicStudioLogic.upsertLockscreenNotification(doc, {
          'id': 'n_$i',
          'app': 'imessage',
          'senderId': i.isEven ? 'c1' : 'c2',
          'text': 'Pesan $i',
          'time': '${i}m',
        });
      }
      expect((doc['notifications'] as List).length, 8);
      final moved = ClassicStudioLogic.reorderLockscreenNotification(doc, 0, 2);
      expect(((moved['notifications'] as List)[2] as Map)['id'], 'n_0');
    });

    testWidgets('ClassicEditorialSlideCanvas renders narration (8 skins), lockscreen, and call cleanly',
        (tester) async {
      for (final narSkin in [
        'light',
        'dark',
        'sticky_yellow',
        'paper',
        'ruled_paper',
        'kraft_paper',
        'crumpled_paper',
        'creative_bg',
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: FittedBox(
                child: ClassicEditorialSlideCanvas(
                  mode: 'narration',
                  skin: narSkin,
                  cast: sampleCast,
                  docJson: const {
                    'sceneHeader': 'BAB 03 · STASIUN HUJAN',
                    'paragraphs': 'Dia menatap jam tangan sambil menunggu kereta terakhir.',
                    'fontStyle': 'serif',
                    'fontSize': 'lg',
                  },
                ),
              ),
            ),
          ),
        );
        expect(find.textContaining('kereta terakhir'), findsOneWidget);
      }

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicEditorialSlideCanvas(
                mode: 'lockscreen',
                skin: 'ios_lockscreen',
                cast: sampleCast,
                docJson: const {
                  'lockTime': '09:41',
                  'lockDate': 'Sabtu, 9 November',
                  'musicPlayer': {
                    'enabled': true,
                    'title': 'Midnight Rain',
                    'artist': 'Jeno OST',
                  },
                  'notifications': [
                    {
                      'id': 'n1',
                      'app': 'whatsapp',
                      'senderId': 'c1',
                      'text': 'Aku udah di lobi apartemen.',
                      'time': 'Baru saja',
                    },
                  ],
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('09:41'), findsOneWidget);
      expect(find.textContaining('lobi apartemen'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicEditorialSlideCanvas(
                mode: 'call',
                skin: 'group_facetime',
                cast: sampleCast,
                docJson: const {
                  'contactId': 'c1',
                  'participantKeys': ['c1', 'c2'],
                  'callStatus': 'Terhubung',
                  'callDuration': '04:12',
                },
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('04:12'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'chat',
                skin: 'discord',
                theme: 'dark',
                cast: sampleCast,
                docJson: const {
                  'channelName': '#diskusi-cerita',
                  'messages': [
                    {
                      'id': 'm1',
                      'senderId': 'c1',
                      'text': 'Semua kumpul di kanal malam ini.',
                      'time': '21:20',
                      'isMe': false,
                    },
                  ],
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('diskusi-cerita'), findsOneWidget);
      expect(find.text('MOD'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FittedBox(
              child: ClassicSlideCanvas(
                mode: 'chat',
                skin: 'kakao',
                cast: sampleCast,
                docJson: const {
                  'messages': [
                    {
                      'id': 'm2',
                      'senderId': 'c1',
                      'text': 'Udah sampai Seoul?',
                      'time': '21:25',
                      'isMe': true,
                      'status': 'sent',
                    },
                  ],
                },
              ),
            ),
          ),
        ),
      );
      expect(find.text('1'), findsOneWidget);
      expect(find.textContaining('Seoul'), findsOneWidget);
    });
  });
}
