import 'package:au_reader/features/author/studio/classic_chat_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'duplicate drops every server and render identity and deep-copies content',
    () {
      final original = <String, dynamic>{
        'id': 4,
        'panel_uid': 'server-1',
        'client_uid': 'local-1',
        'render_r2_key': 'classic/old.png',
        'rendered_doc_hash': 'old',
        'doc_json': {
          'messages': [
            {'text': 'Hai'},
          ],
        },
      };
      final copy = ClassicStudioLogic.duplicatePanel(original);
      expect(copy.containsKey('id'), isFalse);
      expect(copy.containsKey('panel_uid'), isFalse);
      expect(copy.containsKey('render_r2_key'), isFalse);
      expect(copy.containsKey('rendered_doc_hash'), isFalse);
      expect(copy['client_uid'], isNot('local-1'));
      ((copy['doc_json'] as Map)['messages'] as List).clear();
      expect(((original['doc_json'] as Map)['messages'] as List).length, 1);
    },
  );

  testWidgets(
    'dense family chat fits every message and counts actual group members',
    (tester) async {
      final doc = <String, dynamic>{
        'isGroup': true,
        'groupName': 'Keluarga Cemara',
        'contactId': 'bunda',
        'participantKeys': ['bunda', 'ayah'],
        'messages': [
          for (var i = 0; i < 18; i++)
            {
              'id': '$i',
              'senderId': ['bunda', 'ayah', 'dimas', 'kirana', 'rt'][i % 5],
              'text':
                  'Pesan keluarga ke $i dengan beberapa kata agar tinggi percakapan melebihi slide.',
              'isMe': false,
            },
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClassicChatSlideCanvas(
                skin: 'whatsapp',
                aspectRatio: '1:1',
                cast: const [],
                docJson: doc,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('5 anggota'), findsOneWidget);
      final first = tester.getRect(
        find.byKey(const ValueKey('classic_message_0')),
      );
      final last = tester.getRect(
        find.byKey(const ValueKey('classic_message_17')),
      );
      final canvas = tester.getRect(find.byType(ClassicChatSlideCanvas));
      expect(first.top, greaterThanOrEqualTo(canvas.top));
      expect(last.bottom, lessThanOrEqualTo(canvas.bottom));
      expect(last.bottom, greaterThan(first.bottom));
    },
  );
}
