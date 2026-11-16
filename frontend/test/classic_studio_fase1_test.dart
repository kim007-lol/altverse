import 'package:au_reader/features/author/studio/classic_chat_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleCast = [
    ClassicCastMember(
      charKey: 'c_haechan',
      displayName: 'Haechan',
      handle: 'fullsun',
      avatarColor: '#F59E0B',
      verifiedTier: 'blue',
    ),
    ClassicCastMember(
      charKey: 'c_mark',
      displayName: 'Mark',
      handle: 'onyourm__ark',
      avatarColor: '#10B981',
    ),
  ];

  test('Live Cast nickname override & grouped bubble tail calculation', () {
    final resolved = ClassicStudioLogic.resolveParticipant(
      sampleCast,
      'c_haechan',
      overrides: const {'c_haechan': 'Haikal (Kos)'},
    );
    expect(resolved.displayName, 'Haikal (Kos)');
    expect(resolved.handle, 'fullsun');

    final shapes = ClassicStudioLogic.computeGroupedBubbleShapes(const [
      ClassicChatMessage(id: '1', senderId: 'c_haechan', text: 'P', isMe: false),
      ClassicChatMessage(id: '2', senderId: 'c_haechan', text: 'Lagi di mana', isMe: false),
      ClassicChatMessage(id: '3', senderId: 'me', text: 'OTW pulang', isMe: true),
    ]);
    expect(shapes[0].showTail, isFalse);
    expect(shapes[1].showTail, isTrue);
    expect(shapes[2].showTail, isTrue);
  });

  test('Potong -> Slide Baru carries skin, theme, overrides, and context', () {
    final split = ClassicStudioLogic.splitMessagesToNewSlide(
      const {
        'client_uid': 'u1',
        'mode': 'chat',
        'skin': 'whatsapp',
        'theme': 'dark',
        'aspect_ratio': '4:5',
        'doc_json': {
          'contactId': 'c_haechan',
          'participantNameOverrides': {'c_haechan': 'Haikal'},
          'messages': [
            {'id': '1', 'senderId': 'c_haechan', 'text': 'Beat 1', 'isMe': false},
            {'id': '2', 'senderId': 'me', 'text': 'Beat 2', 'isMe': true},
            {'id': '3', 'senderId': 'c_haechan', 'text': 'Beat 3', 'isMe': false},
          ],
        },
      },
      2,
      carryLastContext: true,
    );

    final currMsgs = ((split.currentUpdated['doc_json'] as Map)['messages'] as List);
    final nextMsgs = ((split.nextSlide['doc_json'] as Map)['messages'] as List);
    expect(currMsgs.length, 2);
    expect(split.nextSlide['skin'], 'whatsapp');
    expect(split.nextSlide['theme'], 'dark');
    expect(nextMsgs.length, 2);
    expect((nextMsgs.first as Map)['text'], 'Beat 2');
  });

  test('Outline quick-paste parser creates multi-slide chat panels & 25-step undo works', () {
    final slides = ClassicStudioLogic.parseOutlineDialogueLines(
      'Haechan: Halo?\nKamu: Iya bentar\nMark: Buruan dong!\nHaechan: Tungguin',
      sampleCast,
      messagesPerSlide: 2,
    );
    expect(slides.length, 2);
    expect((((slides[0]['doc_json'] as Map)['messages']) as List).length, 2);

    var undo = ClassicUndoStack<int>(0, maxSteps: 25);
    for (var i = 1; i <= 28; i++) {
      undo = undo.push(i);
    }
    expect(undo.past.length <= 25, isTrue);
    expect(undo.present, 28);
    undo = undo.undo();
    expect(undo.present, 27);
    undo = undo.redo();
    expect(undo.present, 28);
  });

  testWidgets('ClassicChatSlideCanvas renders 540px iFake chat slide with nickname override and watermark', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClassicChatSlideCanvas(
              skin: 'imessage_glass',
              aspectRatio: '4:5',
              watermarkText: 'Altverse · Cerita Fiksi',
              cast: sampleCast,
              docJson: {
                'contactId': 'c_haechan',
                'participantNameOverrides': {'c_haechan': 'Haikal (Malam)'},
                'messages': [
                  {
                    'id': 'm1',
                    'senderId': 'c_haechan',
                    'text': 'Jangan lupa bawa payung.',
                    'time': '21:15',
                    'isMe': false,
                    'reaction': '❤️',
                  },
                  {
                    'id': 'm2',
                    'senderId': 'me',
                    'text': 'Udah kubawa kok.',
                    'time': '21:16',
                    'isMe': true,
                    'status': 'read',
                  },
                ],
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('Haikal (Malam)'), findsOneWidget);
    expect(find.text('Jangan lupa bawa payung.'), findsOneWidget);
    expect(find.text('Udah kubawa kok.'), findsOneWidget);
    expect(find.text('Altverse · Cerita Fiksi'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}

